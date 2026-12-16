# prod-us scope: what to migrate from v2v-dev

Source: team workbook `Book.xlsx` (Sheet1, 121 rows), reviewed 2026-12-07.
Rule: a component is in scope when **DEV Verification Status = Verified**, minus the exclusions in section 1.
This file is the approved scope. Where it differs from section H of `PROD_US_DISCOVERY.md`, this file wins.

---

## 1. Already done or excluded (do NOT build)

| Item | Why |
|---|---|
| Security groups `LAMBDA-core-sg`, `LAMBDA-endpoint-sg` | Already in prod-us |
| ~~All 17 Verified Lambda functions~~ | **Changed (Phase 2 merge):** the Lambda PR (`origin/feature_branch`) is abandoned and merged into `Feature_Amit_Prod_Staging_Migration`. The 17 Lambdas (section 5) are now **created by this branch**: `environments/prod-us/prod_lambda.tf`, pipeline stages L02c (11 functions) and L08v (the 6 voicemail functions plus their buckets, Kinesis stream, rules and VMX3 flows). Later layers still find them by their exact prod names. |
| Secrets `servicenow/prod`, `Nextthink/Clientid/Secretkey` and existing Lambda IAM roles | Already configured in prod; look up by name only. The roles the Lambda modules look up are listed in `NAME_CHECK.md`; some Lambda modules create their own roles. |
| Lambdas in account 925529666915 | Excluded from the pipeline |
| Prod phone numbers | Team adds them later. Leave a TODO variable. |
| `prod-us.tfvars.json` in S3 | Not used. Put prod values in a checked-in `prod-us.auto.tfvars` (no secrets). |
| Knowledge base | There is none in prod. Build the AI agent without a knowledge base. |
| Bedrock | Accessed through the AgentCore gateway only |
| Secret `BTSGSD-V2V-US-Datalake/dev` | Marked Verified, but its action says "delete, not needed" |

**Not in scope (Not Verified / Not Required in the workbook):** ai-survey-agent and ai-survey-prompt, AgentCore DefaultGateway stack, Connect-SNOW-MCP-Integration stack, HR_Transfer / Veeva_Transfer / Survey-DataTable, the old flows (VoicemailFlow — the one that calls account 925529666915 — stdgsd_Fieldforce_Flow, btsgsd_HR, HR, placeholder-inbound-flow, Transfer-To-Agent-CustomerQueueFlow, transfer-to-agent-customer-queue-flow, outbound-whisper-flow, agent-to-agent-transfer-flow), lambda-test, the ai-agent and intent-kb buckets, servicenow/stage and servicenow/details, the VMX3 presigner IAM user, the voicemail secret, LATAM-VM-BLENDED-RP, and Users.

---

## 2. Naming rule

Apply this to **AWS resource names, tags and display names only**:

| From | To |
|---|---|
| `BTSGSD-V2V-US-*` | `BTSGSD-PROD-US-*` |
| `BTSGSD-V2V-LATAM-*` | `BTSGSD-PROD-LATAM-*` |
| `btsgsd-v2v-us-*` (S3, lower case) | `btsgsd-prod-us-*` |
| `/aws/lex/BTSGSD-V2V-US-*`, `/aws/connect/BTSGSD-V2V-US-*` | `/aws/lex/BTSGSD-PROD-US-*`, `/aws/connect/BTSGSD-PROD-US-*` |
| `dev` used as an environment marker (e.g. `-dev`, `DEV-SSO`, `btsgsd-dev-us-east-1`) | `prod` |

Do **not** rename any of these:
- Terraform module or resource addresses, variable names, file or folder paths
- model IDs such as `amazon.nova-2-sonic-v1:0`
- words that only contain the letters, such as "device" or "devops"
- names of resources that already exist in prod (the 17 Lambdas, the security groups): use them exactly as they are in `modules-prod/` and the open PR

Record every renamed name in `RENAME_MAP.md` (old name → new name).

---

## 3. In scope, by deployment layer

Layer numbers follow section C of `PROD_US_DISCOVERY.md`. Names are shown as they are in dev; the naming rule above applies.

**Layer 2: Foundation**
- DynamoDB `BTSGSD-V2V-US-queueInfo`
- CloudWatch log groups: `/aws/lex/BTSGSD-V2V-US-yesNo`, `/aws/lex/BTSGSD-V2V-US-customerQueueFlowBot`, `/aws/connect/BTSGSD-V2V-US-ai-agent-logs`
- S3: `btsgsd-v2v-us-connect-reporting-bucket`, `btsgsd-v2v-us-voicemail-recording`, `btsgsd-v2v-us-voicemail-transcript`. **Do not enable S3 Object Lock**: it can never be switched off, and the dev buckets don't use it.
- IAM policy `BTSGSD-V2V-US-ctr-reporting-policy`
- Kinesis data stream `BTSGSD-V2V-US-voiceMail`, associated with the Connect instance
- Lambda layer `BTSGSD-V2V-US-VMX3-Python-Layer` and IAM role `BTSGSD-V2V-US-voicemail-lambdaRole`. These may already exist with the Lambdas; look them up first and create them only if they're missing.

**Layer 4: AI domain**
- AI agent `BTSGSD-V2V-US-SupportAgent` and AI prompt `BTSGSD-V2V-US-SupportAgent-prompt` (see decision D2)

**Layer 5b: After the Lambdas (EventBridge)**
- Voicemail rules: `voicemail-PackagerRule`, `voicemail-TranscriberRule`, `voicemail-TranscribeErrorHandler`
- Warm-up rules: `Nextthink_Handoff-warmup`, `ServiceNow_Interaction-warmup`, `silence_guard-warmup`, `SNOW-warmup`, `UpdateSessionAttributes-warmup`. These may already exist with the Lambdas; check first.

**Layer 6: Lex bots**
- `BTSGSD-V2V-US-yesNo`, `BTSGSD-V2V-US-customerQueueFlowBot`, `BTSGSD-V2V-US-IT-Support_Agent`
- Alias resource policies must use the **prod** Connect instance ARN, and each bot must be added to the instance's flow (Lex) section. Both problems were found in dev.

**Layer 7: Connect configuration**
- Queues: `BTSGSD-V2V-US-MAIN-QUEUE`, `BTSGSD-V2V-US-OUT-QUEUE`, `BTSGSD-V2V-US-VM-QUEUE`, `BTSGSD-V2V-LATAM-MAIN-QUEUE`, `BTSGSD-V2V-LATAM-OUT-QUEUE`
- Routing profile: `BTSGSD-V2V-US-AGENT-RP` (see decision D3)
- Agent statuses and security profiles. AI agent permissions for supervisors and managers may need adding.
- Quick connects, using prod values (see decision D6)
- Prompts: covered by the prompt data table

**Layer 8: Data tables**
- `PROMPT-DATATABLE` (built from dev-sso `BTSGSD-Survey-DataTable`), `BTSGSD-CustomerNumber`, `TopLevelBlockerMessage`, `CustomerNumberDataTable`

**Layer 9: Voicemail (VMX3)**
- Contact flow module `VMX3_Main_VM_Module`
- Contact flows `VMX3_Basic_Task_Flow`, `VMX3_Guided_Task_Flow`

**Layer 10: AI agent tools** (see decision D1)
- AgentCore gateway `gateway-quick-start`
- AgentCore targets: `nexthink-handoff`, `snow-interaction`, `snow-userlookup`
- MCP tools: `UserLookUp`, `handoff`, `Interaction`. Update the input schema of the default tools (complete, escalate, retrieve).

**Layer 11: Views**
- `Customer Details`, `Customer Information`, `Voicemail Task View`

**Layer 12: Contact flows**
- `BTSGSD-V2V-US-Views` (a flow), `SurveyFlow`, `CustomerQueueFlow` (with the 30-second MOH), `AgentToAgentTransferFlow`, `OutboundWhisperFlow` (see decision D7)
- `Main-IB-Flow` goes last.

**Layer 13: Monitoring**
- CloudWatch alarms (85)

---

## 4. Decisions needed

Wire each of these up **behind an enable flag that defaults to OFF** until the team decides.

| # | Item | Conflict in the workbook |
|---|---|---|
| D1 | AgentCore gateway `gateway-quick-start` and its targets and tools | Status is Verified, but the row says "Decision required – Live agent or Nexthink". The two related stacks (DefaultGateway, SNOW-MCP-Integration) are Not Verified, so the AI agent's tools may not work without them. |
| D2 | SupportAgent and its prompt | Verified, but "still development and bug fixing". Migrate the current version and update later? |
| D3 | Routing profiles | Only `US-AGENT-RP` is Verified, but a note says prod should have `LATAM-AGENT-RP`, `US-AGENT-RP` and `VM-AGENT-RP` |
| D4 | Users | Marked Not Required, but a note says "update prod users in your code" |
| D5 | Connect instance settings (Contact Lens, data streaming, Lex bot management, bot analytics, transcripts, AI agent traces, flow logs) | No status. Note: "should be deployed via pipeline, need to create code – Rahul". Lex management and data streaming are needed by the bots and the voicemail stream. |
| D6 | Quick connects | Need the prod quick connect details |
| D7 | OutboundWhisperFlow | "Updated flow not deployed in V2V instance". Which version goes to prod? |
| D8 | VPC endpoint association (endpoint SG on 5 interface endpoints) | Verified, but "need to check – Rahul" |
| D9 | `BTSGSD-V2V-US-SNOW`, `BTSGSD-V2V-US-Nextthink_Handoff` | The last rows of the sheet say "vpc dependency – Block". Are they really live in prod? |
| D10 | Rows where the second "Done / In-Progress" column says Done (SNOW, silence_guard, yesNo bot, customerQueueFlowBot) | Does that mean these are already in prod? If so, skip the two Lex bots. |

---

## 5. The 17 Verified Lambdas (created by this branch since the Phase 2 merge; see section 1)

SNOW, silence_guard, ServiceNow_Interaction, lex-yesNo, UpdateSessionAttributes, conversionOfQueueMetrics, Nextthink_Handoff, lex-QueueFlow-Callback, CTR-Survey, connect-daily-ctr-export, connect-daily-ctr-consolidation, voicemail-VoicemailTimestamper, voicemail-RecordingProcessor, voicemail-Transcriber, voicemail-TranscribeErrorHandler, voicemail-Packager, voicemail-GuidedTaskPresigner.
