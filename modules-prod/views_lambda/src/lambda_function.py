import boto3, time, os, json, random, logging
from datetime import datetime, timezone
from botocore.config import Config
from botocore.exceptions import ClientError, BotoCoreError

# Log level comes from the LOG_LEVEL environment variable (default INFO).
# A missing, lower-case or invalid value never breaks the function.
logger = logging.getLogger()
_log_level = os.environ.get("LOG_LEVEL", "INFO").strip().upper()
if _log_level not in ("CRITICAL", "ERROR", "WARNING", "INFO", "DEBUG"):
    _log_level = "INFO"
logger.setLevel(_log_level)

# Built-in retries off: we retry ourselves inside a time budget (see call())
connect = boto3.client("connect", config=Config(
    retries={"mode": "standard", "total_max_attempts": 1},
    connect_timeout=2, read_timeout=3))

INSTANCE_ID = os.environ["CONNECT_INSTANCE_ID"]
POLL_SLEEP = float(os.environ.get("POLL_SLEEP", "4"))            # seconds per loop
LOOKUP_WINDOW = float(os.environ.get("LOOKUP_WINDOW_SEC", "10")) # time to find out whose copy this is
MATCH_SEC = float(os.environ.get("MATCH_SEC", "3"))              # a copy's ring starts within this many seconds of the copy
TIME_BUDGET = float(os.environ.get("TIME_BUDGET_SEC", "6"))      # stay under the flow's 8 s Lambda timeout
MAX_TRIES = int(os.environ.get("MAX_TRIES", "4"))

RINGING_STATES = ["INCOMING", "PENDING", "CONNECTING"]
ANSWERED_STATES = ["CONNECTED", "CONNECTED_ONHOLD"]
RETRY_CODES = {"ThrottlingException", "TooManyRequestsException",
               "InternalServiceException", "ServiceUnavailableException", "Network"}


def call(fn, deadline, stats, **kwargs):
    """Call a Connect API. On throttling / temporary errors, retry with backoff + jitter until the deadline."""
    attempt = 0
    while True:
        try:
            return fn(**kwargs)
        except (ClientError, BotoCoreError) as e:
            code = e.response["Error"]["Code"] if isinstance(e, ClientError) else "Network"
            attempt += 1
            delay = min(2.0, 0.25 * (2 ** attempt)) * random.uniform(0.5, 1.0)  # ~0.4s, ~0.8s, ~1.5s
            if code not in RETRY_CODES or attempt >= MAX_TRIES or time.monotonic() + delay > deadline:
                raise
            stats["retries"] += 1
            time.sleep(delay)


def find_my_agent(contact_id, queue_id, copy_start, deadline, stats):
    """Agent whose ring of this call started together with this copy. Returns (agent_id, diff_seconds)."""
    kwargs = {
        "InstanceId": INSTANCE_ID,
        "Filters": {"Queues": [queue_id], "ContactFilter": {"ContactStates": RINGING_STATES}},
        "MaxResults": 100,
    }
    while True:
        resp = call(connect.get_current_user_data, deadline, stats, **kwargs)
        for u in resp.get("UserDataList", []):
            for ct in u.get("Contacts", []):
                if ct.get("ContactId") == contact_id and ct.get("AgentContactState") in RINGING_STATES:
                    diff = abs((ct["StateStartTimestamp"] - copy_start).total_seconds())
                    # Ring started at a different time than this copy -> it belongs to another copy
                    return (u["User"]["Id"] if diff <= MATCH_SEC else ""), round(diff, 1)
        if not resp.get("NextToken"):
            return "", None
        kwargs["NextToken"] = resp["NextToken"]


def my_ring_status(agent_id, contact_id, deadline, stats):
    """'ringing' / 'answered' / 'over' (missed, rejected or gone) for this call on this agent."""
    resp = call(connect.get_current_user_data, deadline, stats,
                InstanceId=INSTANCE_ID, Filters={"Agents": [agent_id]}, MaxResults=10)
    for u in resp.get("UserDataList", []):
        for ct in u.get("Contacts", []):
            if ct.get("ContactId") == contact_id:
                st = ct.get("AgentContactState")
                if st in RINGING_STATES:
                    return "ringing"
                if st in ANSWERED_STATES:
                    return "answered"
                return "over"
    return "over"


def lambda_handler(event, context):
    started = time.monotonic()
    deadline = started + TIME_BUDGET
    stats = {"retries": 0}

    details = event.get("Details", {})
    params = details.get("Parameters", {})
    flow_contact_id = details.get("ContactData", {}).get("ContactId", "")
    contact_id = params.get("contactId") or flow_contact_id

    # Agent saved by the flow from the previous loop ($.FlowAttributes.viewerId)
    viewer_id = (params.get("viewerId") or "").strip()
    if viewer_id.startswith("$.") or viewer_id == "unknown":
        viewer_id = ""
    viewer_source = "flow" if viewer_id else ""

    state = "connecting"
    connected_agent_id = ""
    age = ring_diff = my_ring = None
    try:
        c = call(connect.describe_contact, deadline, stats,
                 InstanceId=INSTANCE_ID, ContactId=contact_id)["Contact"]
        agent_info = c.get("AgentInfo") or {}
        connected_agent_id = agent_info.get("Id", "")
        connected_at = agent_info.get("ConnectedToAgentTimestamp")
        queue_id = (c.get("QueueInfo") or {}).get("Id", "")

        if c.get("DisconnectTimestamp"):
            state = "ended"
        else:
            # 1) Which agent is this copy for? Only decided in the first seconds after the copy started.
            if not viewer_id:
                copy_start = call(connect.describe_contact, deadline, stats,
                                  InstanceId=INSTANCE_ID, ContactId=flow_contact_id)["Contact"]["InitiationTimestamp"]
                age = (datetime.now(timezone.utc) - copy_start).total_seconds()
                if age <= LOOKUP_WINDOW:
                    if connected_at:
                        # Answered before we could look: ours only if answered right after this copy started
                        if (connected_at - copy_start).total_seconds() <= MATCH_SEC:
                            viewer_id, viewer_source = connected_agent_id, "fastAnswer"
                    elif queue_id:
                        viewer_id, ring_diff = find_my_agent(contact_id, queue_id, copy_start, deadline, stats)
                        viewer_source = "lookup" if viewer_id else ""

            # 2) Decide
            if connected_at:
                # Show ONLY to the agent who answered
                state = "connected" if viewer_id and viewer_id == connected_agent_id else "other_agent"
            elif viewer_id and viewer_source == "flow":
                # Stop this copy as soon as its agent missed / rejected the call
                my_ring = my_ring_status(viewer_id, contact_id, deadline, stats)
                if my_ring == "over":
                    state = "other_agent"
            elif not viewer_id and age is not None and age > LOOKUP_WINDOW:
                state = "other_agent"  # never found whose copy this is -> stop, don't show
    except Exception as e:
        # Throttled past the time budget etc. -> stays "connecting", the next loop tries again
        logger.warning(json.dumps({"contactId": contact_id, "error": str(e)}))

    elapsed = time.monotonic() - started
    logger.info(json.dumps({
        "contactId": contact_id,
        "flowContactId": flow_contact_id,
        "state": state,
        "viewerId": viewer_id,
        "viewerSource": viewer_source,
        "copyAgeSec": age,
        "ringDiffSec": ring_diff,
        "myRing": my_ring,
        "connectedAgentId": connected_agent_id,
        "retries": stats["retries"],
        "elapsedMs": int(elapsed * 1000)
    }))

    if state == "connecting":
        time.sleep(max(0.0, POLL_SLEEP - elapsed))  # keep each loop ~4 s even when retries used time
    return {"state": state, "viewerId": viewer_id or "unknown"}
