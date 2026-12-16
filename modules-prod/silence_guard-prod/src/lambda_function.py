"""silence_guard v14 - advisory guard for the Complete / Escalate hand-back.
v14 changes (aligned to Aria prompt v7, Complete.txt, Escalate.txt and the current flow):
 * Intent lists split per tool and matched exactly to the prompt Section 16 list:
   COMPLETE_INTENTS / ESCALATE_INTENTS (labels used by both tools appear in both).
 * Adds the prompt's dynamic Intent families (v13 logged them intent_unknown):
   Complete : "TECHSPOT Handoff - Received - <Category> - <Item>"
              "TECHSPOT Handoff - No Response - <Category> - <Item>"
   Escalate : "TECHSPOT -- Live Agent - <Category> - <Item>"
              "TECHSPOT - Security - <Lost Laptop|Phishing|Account Compromised|Unexpected MFA>"
              "Live Agent - Outage - <Item>"
   Category = Applications | Device Health | Other IT | External Access | VDI | Network.
 * Adds "Out of Scope - Emergency Request" (Complete only).
 * "close_only_intent_on_escalate" is now generalised to "intent_wrong_tool" (Complete-only
   label on Escalate, or Escalate-only label on Complete).
 * Families are matched on the whitespace-collapsed raw intent, so "--" and "Wi-Fi" are kept.
 * Retired labels the prompt no longer emits are kept in LEGACY_INTENTS: still accepted,
   reported as "intent_legacy" (advisory) instead of intent_unknown.
 * "System - Bot Unavailable" stays valid for the flow-set outage path (Escalate).
Unchanged from v13:
 * NEVER blocks by default - always returns GuardAllowed="true" and reports problems in
   GuardReason / CloudWatch. STRICT_MODE=true (env var) restores blocking for test only.
 * Fails open on any internal error.
 * Same input parameters; output is a flat string map (flow uses STRING_MAP):
   {"GuardAllowed": "true"|"false", "GuardReason": "...", "NormalizedIntent": "..."}
 * Routing consistency checks (FieldForce / HR / LATAM Veeva-Medcom). The flow bypasses
   this Lambda for FieldForce and LATAM Veeva/Medcom escalates.
"""
import logging
import os
import re

log = logging.getLogger()

# Log level comes from the LOG_LEVEL environment variable (default INFO).
# A missing, lower-case or invalid value never breaks the function.
_log_level = os.environ.get("LOG_LEVEL", "INFO").strip().upper()
if _log_level not in ("CRITICAL", "ERROR", "WARNING", "INFO", "DEBUG"):
    _log_level = "INFO"
log.setLevel(_log_level)

STRICT_MODE = os.environ.get("STRICT_MODE", "false").strip().lower() == "true"

PW = "Password Reset - "
HR = ["HR - Payroll", "HR - Benefits", "HR - Verification", "HR - Lifecycle",
      "HR - LMS/ComplianceWire", "HR - Equipment Return"]

COMPLETE_INTENTS = {
    PW + "Pre Hire", PW + "New Hire", PW + "Existing User",
    *HR,
    "Other - Catalogue Request",
    "Out of Scope - Medical Request", "Out of Scope - Emergency Request",
    "Out of Scope - Unverified/WrongNumber Misroute", "Out of Scope - Unrelated Request",
    "Unverified - Verification Failed",
}

ESCALATE_INTENTS = {
    PW + "New Hire", PW + "Existing User", PW + "Manager Code", PW + "Vendor System",
    PW + "MFA/PingID", PW + "PingID Re-enable",
    *HR, "HR - Unverified",
    "Live Agent - Identity Sync", "Live Agent - Mobility", "Live Agent - Manufacturing",
    "Live Agent - M&A", "Live Agent - Caller Request",
    "Field Force - Direct Routing",
    "Other - Case Status", "Other - Duplicate", "Other - Catalogue Request",
    "Unverified - Manufacturing", "Unverified - M&A", "Unverified - Lookup Error",
    "Veeva - LATAM Helpdesk", "Medcom - LATAM Helpdesk",
    "Veeva - Live Agent", "Medcom - Live Agent",
    "System - Bot Unavailable",  # set by the flow itself (bot outage path)
}

# Older labels no longer emitted by the prompt - accepted, flagged "intent_legacy".
LEGACY_INTENTS = {
    "Techspot - Device Health", "Techspot - Applications", "Techspot - ComplianceWire",
    "Techspot - External Access", "Techspot - Other IT", "Techspot - VDI", "Techspot - Network",
    "Techspot - Teams Handoff", "TECHSPOT - Live Agent", "Live Agent - Hardware",
    "Record Conflict - Live Agent", "Patient/Customer - Misroute", "Unverified - Misroute",
    "Out of Scope - Verified No Response", "Out of Scope - Field Force Not Eligible",
}

_CAT = r"(Applications|Device Health|Other IT|External Access|VDI|Network)"
_ITEM = r"(?!.* - )[^\r\n|]+"
FAMILIES = [  # (compiled pattern, tool)
    (re.compile(r"^TECHSPOT Handoff - (Received|No Response) - " + _CAT + " - " + _ITEM + "$"), "Complete"),
    (re.compile(r"^TECHSPOT -- Live Agent - " + _CAT + " - " + _ITEM + "$"), "Escalate"),
    (re.compile(r"^TECHSPOT - Security - (Lost Laptop|Phishing|Account Compromised|Unexpected MFA)$"), "Escalate"),
    (re.compile(r"^Live Agent - Outage - " + _ITEM + "$"), "Escalate"),
]

ROUTING_VALUES = {"", "HR", "FieldForce", "Veeva", "Medcom"}
LATAM_INTENT = {"Veeva": "Veeva - LATAM Helpdesk", "Medcom": "Medcom - LATAM Helpdesk"}
FILLERS = {"placeholder", "pending", "unknown", "n/a", "na", "test", "null", "none", "tbd"}

_DASHES = re.compile(r"\s*[-\u2010-\u2015]\s*")
_SPACES = re.compile(r"\s+")


def _clean(value):
    return _SPACES.sub(" ", str(value or "")).strip()


def _norm(value):
    return _DASHES.sub(" - ", _clean(value))


def _lookup(labels):
    return {_norm(i).casefold(): i for i in labels}


_COMPLETE = _lookup(COMPLETE_INTENTS)
_ESCALATE = _lookup(ESCALATE_INTENTS)
_LEGACY = _lookup(LEGACY_INTENTS)


def _classify(intent_raw):
    """Return (canonical_intent, tools_allowed:set, legacy:bool) or (None, set(), False)."""
    raw = _clean(intent_raw)
    for pattern, tool in FAMILIES:
        if pattern.match(raw):
            return raw, {tool}, False
    key = _norm(raw).casefold()
    tools = set()
    canonical = None
    if key in _COMPLETE:
        canonical, _ = _COMPLETE[key], tools.add("Complete")
    if key in _ESCALATE:
        canonical, _ = _ESCALATE[key], tools.add("Escalate")
    if canonical:
        return canonical, tools, False
    if key in _LEGACY:
        return _LEGACY[key], {"Complete", "Escalate"}, True
    return None, set(), False


def _check(p):
    expected = _norm(p.get("ExpectedTool"))
    tool = _norm(p.get("Tool"))
    intent_raw = _clean(p.get("Intent"))
    summary = _clean(p.get("CallSummary"))
    routing = _clean(p.get("RoutingIntent"))
    region = _clean(p.get("region")).upper()
    verified = _clean(p.get("VerificationStatus")) == "Authenticated"
    issues = []

    if expected not in ("Complete", "Escalate"):
        return issues, intent_raw

    if tool.casefold() != expected.casefold():
        issues.append("tool_mismatch")

    intent, tools, legacy = _classify(intent_raw) if intent_raw else (None, set(), False)
    if not intent_raw:
        issues.append("intent_missing")
    elif intent is None:
        issues.append("intent_unknown")
    else:
        if legacy:
            issues.append("intent_legacy")
        if expected not in tools:
            issues.append("intent_wrong_tool")

    if len(summary) < 20 or summary.casefold() in FILLERS:
        issues.append("summary_short")
    if verified and _clean(p.get("VerifiedVia")) not in ("Phone", "UPI"):
        issues.append("verified_without_method")
    if expected == "Complete" and routing:
        issues.append("routing_intent_on_complete")
    if routing not in ROUTING_VALUES:
        issues.append("routing_value_unknown")

    # Routing consistency (advisory only)
    if routing in ("Veeva", "Medcom"):
        if region != "LATAM":
            issues.append("veeva_medcom_outside_latam")
        if intent and intent != LATAM_INTENT[routing]:
            issues.append("routing_intent_label_mismatch")
    if routing == "FieldForce":
        if not verified:
            issues.append("fieldforce_unverified")
        if intent and intent != "Field Force - Direct Routing":
            issues.append("routing_intent_label_mismatch")
    if routing == "HR" and intent and not intent.startswith("HR - "):
        issues.append("routing_intent_label_mismatch")

    return issues, intent or intent_raw


def lambda_handler(event, context):
    try:
        params = (event.get("Details") or {}).get("Parameters") or {}
        issues, intent = _check(params)
        allowed = not (STRICT_MODE and [i for i in issues if i != "intent_legacy"])
        log.info("guard contact=%s expected=%s tool=%s intent=%r routing=%s region=%s allowed=%s issues=%s",
                 params.get("ContactId"), params.get("ExpectedTool"), params.get("Tool"),
                 params.get("Intent"), params.get("RoutingIntent"), params.get("region"),
                 allowed, issues)
        return {"GuardAllowed": "true" if allowed else "false",
                "GuardReason": ",".join(issues) or "ok",
                "NormalizedIntent": intent or ""}
    except Exception as exc:  # never let a guard bug cut a call
        log.exception("guard error, failing open")
        return {"GuardAllowed": "true", "GuardReason": "guard_error:" + type(exc).__name__,
                "NormalizedIntent": ""}
