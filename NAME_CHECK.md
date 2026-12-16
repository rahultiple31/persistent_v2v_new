# prod-us name check

> **Update (fourth round):** prod has no BTSGSD-* roles, so the five execution roles and the warm-up scheduler role are now **created** (see `PHASE2_CHANGES.md` section 9). The "TODO-prod-..." role placeholders and `BTSGSD-IVA-Lambda-Warmup-Scheduler-Role` listed below no longer apply.

This file checks the names used in `environments/prod-us`.

In this root module, one module never refers to another module directly. When
one layer needs something from another layer, it finds it by **name**, using a
Terraform `data` source or a resolver script under `scripts/`. A lookup only
works when its name matches the created name exactly. Case, spaces, `-` and `_`
all count.

How each name was worked out: locals, variable defaults, `terraform.tfvars` and
`prod-us.auto.tfvars` were evaluated by hand. The prefix is `BTSGSD-PROD-US`,
except in `connect-resources`, where `name_prefix = "BTSGSD-PROD"`
(`prod_us_layer07_connect_config.tf:38`).

Paths starting with `prod_*` or `prod-us.*` are in `environments/prod-us/`.
Paths starting with a module folder name are in `modules-prod/`.

Meaning of the "Match?" column:

- **OK**: the looked-up name is identical to a name our code creates.
- **MUST EXIST**: our code does not create it, so it has to be in prod already.
  This includes things Connect creates for every instance, such as default
  prompts and default flows.
- **TODO**: the value is a placeholder or null, so the lookup fails until
  someone sets the real value.
- **MISMATCH**: the two strings differ.

---

## Mismatches and problems (summary)

**No exact-string mismatches were found.** Every name that one layer looks up
and another layer creates is identical, character for character.

These problems will still stop a plan:

1. **The views Lambda is not created by anything in prod-us.** The lookup
   `data.aws_lambda_function.views` (`prod_us_lookups.tf:132-135`) uses
   `"BTSGSD-PROD-US-views"` (`prod-us.auto.tfvars:92`, default
   `prod_us_inputs.tf:166`). `abbvie_views` needs it
   (`prod_us_layer12_flows.tf:42`), and that module has no flag. So it must
   already exist in prod. See the "Views Lambda" section below.
2. **Five Lambda execution roles are `TODO-...` placeholders**
   (`prod-us.auto.tfvars:116-121`). The lookup fails with "role not found":
   - `TODO-prod-SNOW-execution-role`
   - `TODO-prod-Nextthink_Handoff-execution-role`
   - `TODO-prod-conversionOfQueueMetrics-execution-role`
   - `TODO-prod-lex-yesNo-execution-role`
   - `TODO-prod-lex-QueueFlow-Callback-execution-role`
3. **The voicemail call-recordings bucket is a placeholder:**
   `TODO-prod-connect-call-recordings-bucket` (`prod-us.auto.tfvars:141`). It
   is looked up by `data.aws_s3_bucket.prod_lambda_recordings`
   (`prod_lambda_inputs.tf:134-137`), so the `voicemail` plan fails until it is
   set.
4. **The prompt `MOH_30SEC` is not created yet.** `connect-resources` creates it
   only when `moh_30sec_prompt_s3_uri` is set (`connect-resources/prompts.tf:11-16`),
   and that value is `null` (`prod-us.auto.tfvars:69`). The `customer_queue_flow`
   resolver looks up the prompt by its exported name `MOH_30SEC`. So
   CustomerQueueFlow cannot be planned yet. AgentToAgentTransferFlow looks up
   CustomerQueueFlow, and Main-IB-Flow (D2) needs it too, so both are blocked
   as well.
5. **The pipeline choice `views_lambda` has no matching module.** The choice is
   listed at `prod-us-pipelines.yml:50`, and the pipeline runs
   `-target=module.$TARGET_MODULE` (`prod-us-pipelines.yml:159`). There is no
   `module "views_lambda"` in `environments/prod-us`, so this choice targets
   nothing. These other choices also have no module in prod-us: `connect_queue`,
   `external_vms`, `prod_foundation`, `s3_prod` and `ssm_prod`.
   (`lambda_core_security_group` and `prod_lambda_core_security_group` are
   special cases that the pipeline handles itself.)

These are for information only and do not break anything today:

- `prod_lambda.code_signing_config_arn = null` (`prod-us.auto.tfvars:108`).
  The precondition at `prod_lambda_inputs.tf:87-91` stops every VPC Lambda plan
  until it is set. This is a value, not a name, but it blocks the same plans.
- Three modules hard-code the warm-up role name `BTSGSD-IVA-Lambda-Warmup-Scheduler-Role`
  instead of reading `prod_lambda.role_names.warmup`:
  `lambda-snow-btsgsd-prod/scheduler.tf:2`,
  `lambda-servicenow-interaction/scheduler.tf:2` and
  `lambda-nextthink-handoff/scheduler.tf:2`. Today the strings are the same.
  If the tfvars value changes, these three modules will not follow it.
- `btsgsd-Main-IB-Flow` has wrong defaults: `latam_queue_name = "BTSGSD-PROD-SSO-LATAM-MAIN-QUEUE"`
  and `phone_lookup_function_name = "SNOW_Abbvie"` (`btsgsd-Main-IB-Flow/variables.tf:13,18`).
  The root module overrides both with the correct names
  (`prod_us_layer12_flows.tf:118-119`), so this is OK.
- `local.names.customer_number_stack` (`prod_us_lookups.tf:59`) is defined but
  never used. Layer 8 writes the same string inline
  (`prod_us_layer08_data_tables.tf:48`).
- The AgentToAgentTransferFlow export still shows the dev label
  `ABBVIE-US-SD-Transfer-To-Agent-CustomerQueueFlow` as a console
  `displayName`. Only the ARN is replaced
  (`agent_to_agent_transfer_flow/main.tf:8`). This is a label only, not a
  lookup.

---

## Views Lambda

**Question:** does anything in the combined code (our promotion layers plus the
Lambda PR modules in `prod_lambda.tf`) create the Lambda that the Views flow
looks up?

**Answer: no.**

- Our code looks up `BTSGSD-PROD-US-views`:
  - Lookup: `data.aws_lambda_function.views` at `prod_us_lookups.tf:132-135`
  - Value: `var.views_lambda_name`, set in `prod-us.auto.tfvars:92`, default in
    `prod_us_inputs.tf:163-167`
  - Used by: `abbvie_views` at `prod_us_layer12_flows.tf:42`
  - The flow's console label is also `BTSGSD-PROD-US-views`
    (`abbvie_views/assets/abbvie_views.json:110`).
- `prod_lambda.tf` creates 17 Lambdas: 11 from separate modules, plus 6 from
  `module "voicemail"`. None of them is a views Lambda.
- A module `modules-prod/views_lambda` exists. If it were called with
  `function_name = "BTSGSD-PROD-US-views"`, it would create:
  - the function, named from `var.function_name` (`views_lambda/main.tf:122`),
    with the example `BTSGSD-PROD-US-views` in `views_lambda/variables.tf:2`
  - the role `${function_name}-role`, which would be `BTSGSD-PROD-US-views-role`
    (`views_lambda/main.tf:43`)
  - a warm-up schedule, which needs an existing scheduler role (`views_lambda/scheduler.tf:2-3`)

  **But no root module calls it.** `environments/prod-us/main.tf` and the other
  root `.tf` files have no `module "views_lambda"`. No other environment calls
  `modules-prod/views_lambda` either.
- Only dev creates a views Lambda: `environments/v2v-dev/main.tf:839-856`, with
  `function_name = "${local.name_prefix}-views"` and source
  `v2v_modules/views_lambda`.
- The pipeline choice `views_lambda` (`prod-us-pipelines.yml:50`) becomes
  `-target=module.views_lambda` (`prod-us-pipelines.yml:159`). That module does
  not exist in prod-us, so the choice targets nothing.
  `pipelines/prod-us-deploy-all.yml` has no views_lambda stage.

**What this means:** `BTSGSD-PROD-US-views` must already exist in prod
(MUST EXIST/TODO, as the comment at `prod-us.auto.tfvars:91` says). The other
option is to add a `module "views_lambda"` block to prod-us that uses
`modules-prod/views_lambda`.

---

## 1. Lambda functions

### 1a. Names our code looks up

All 17 names are defined in `local.prod_lambda_names` (`prod_us_lookups.tf:25-43`).

| Name | Looked up by (file:line) | Created by (file:line, module) | Match? |
|---|---|---|---|
| `BTSGSD-PROD-US-SNOW` | `prod_us_lookups.tf:126-130` (gateway_target, D1); `prod_us_layer12_flows.tf:119` -> `btsgsd-Main-IB-Flow/main.tf:10-12` (D2); `prod_us_layer13_monitoring.tf:31` (D9) | `prod_lambda.tf:102` -> `lambda-snow-btsgsd-prod/main.tf:66` (module `BTSGSD-PROD-US-SNOW`) | OK |
| `BTSGSD-PROD-US-silence_guard` | `prod_us_lookups.tf:110-113` (used at `prod_us_layer12_flows.tf:134`, D2); `prod_us_layer13_monitoring.tf:19` | `silence_guard-prod/main.tf:21,104` (module `silence_guard-prod`) | OK |
| `BTSGSD-PROD-US-ServiceNow_Interaction` | `prod_us_lookups.tf:126-130` (D1); `prod_us_layer13_monitoring.tf:18` | `lambda-servicenow-interaction/main.tf:60,147` (module `BTSGSD-PROD-US-ServiceNow_Interaction`) | OK |
| `BTSGSD-PROD-US-lex-yesNo` | `prod_us_lookups.tf:95-98` (used at `prod_us_layer06_lex.tf:27`); `prod_us_layer13_monitoring.tf:17` | `prod_lambda_inputs.tf:72` + `prod_lambda.tf:169` -> `BTSGSD-lex-yesNo-prod/main.tf:51` (module `lex_yesno`) | OK |
| `BTSGSD-PROD-US-UpdateSessionAttributes` | `prod_us_lookups.tf:105-108` (used at `prod_us_layer12_flows.tf:133`, D2); `prod_us_layer13_monitoring.tf:20` | `prod_lambda.tf:193` -> `UpdateSessionAttributes-prod/main.tf:23,140` (module `BTSGSD-PROD-US-UpdateSessionAttributes`) | OK |
| `BTSGSD-PROD-US-conversionOfQueueMetrics` | `prod_us_lookups.tf:115-118` (used at `prod_us_layer12_flows.tf:72,135`); `prod_us_layer05b_after_lambdas.tf:35` -> `connect_lambda_associations/main.tf:28-31`; `prod_us_layer13_monitoring.tf:14` | `prod_lambda_inputs.tf:74` + `prod_lambda.tf:213` -> `conversionOfQueueMetrics-prod/main.tf:62` (module `conversion_of_queue_metrics`) | OK |
| `BTSGSD-PROD-US-Nextthink_Handoff` | `prod_us_lookups.tf:126-130` (D1); `prod_us_layer13_monitoring.tf:30` (D9) | `lambda-nextthink-handoff/main.tf:49,161` (module `BTSGSD-PROD-US-Nextthink_Handoff`) | OK |
| `BTSGSD-PROD-US-lex-QueueFlow-Callback` | `prod_us_lookups.tf:100-103` (used at `prod_us_layer06_lex.tf:56`); `prod_us_layer13_monitoring.tf:16` | `prod_lambda_inputs.tf:73` + `prod_lambda.tf:261` -> `BTSGSD-lex-QueueFlow-Callback-prod/main.tf:51` (module `lex_queueflow_callback`) | OK |
| `BTSGSD-PROD-US-CTR-Survey` | `prod_us_layer13_monitoring.tf:15` | `prod_lambda.tf:284` -> `lambda-ctr-survey/main.tf:25` (module `lambda-ctr-survey`) | OK |
| `BTSGSD-PROD-US-connect-daily-ctr-export` | `prod_us_layer13_monitoring.tf:13` | `prod_lambda.tf:312` -> `lambda-connect-daily-ctr-export/main.tf:27` (module `lambda-connect-daily-ctr-export`) | OK |
| `BTSGSD-PROD-US-connect-daily-ctr-consolidation` | `prod_us_layer13_monitoring.tf:12` | `lambda-connect-daily-ctr-consolidation/main.tf:2,100` (module `lambda-connect-daily-ctr-consolidation`) | OK |
| `BTSGSD-PROD-US-voicemail-VoicemailTimestamper` | `prod_us_lookups.tf:120-123` (used at `prod_us_layer12_flows.tf:56`); `prod_us_layer13_monitoring.tf:26`; `voicemail_connect/main.tf:79` (count 0) | `voicemail/main.tf:12` (prefix `BTSGSD-PROD-US-voicemail`) + `voicemail/lambda.tf:7-16,127` (module `voicemail`) | OK |
| `BTSGSD-PROD-US-voicemail-RecordingProcessor` | `prod_us_layer13_monitoring.tf:23`; `voicemail_events/main.tf:18-20,64-67` (count 0) | same as above | OK |
| `BTSGSD-PROD-US-voicemail-Transcriber` | `prod_us_layer13_monitoring.tf:25`; `voicemail_events` (count 0) | same as above | OK |
| `BTSGSD-PROD-US-voicemail-TranscribeErrorHandler` | `prod_us_layer13_monitoring.tf:24`; `voicemail_events` (count 0) | same as above | OK |
| `BTSGSD-PROD-US-voicemail-Packager` | `prod_us_layer13_monitoring.tf:22`; `voicemail_events` (count 0) | same as above | OK |
| `BTSGSD-PROD-US-voicemail-GuidedTaskPresigner` | `prod_us_layer13_monitoring.tf:21`; `voicemail_connect/main.tf:83` (count 0) | same as above | OK |
| `BTSGSD-PROD-US-views` | `prod_us_lookups.tf:132-135` (`var.views_lambda_name`, `prod-us.auto.tfvars:92`) | Nothing in prod-us. `modules-prod/views_lambda` exists but is not called. | **MUST EXIST / TODO** |

The Lambda modules create 17 functions (11 single-function modules plus 6 from
`voicemail`). Every one of them is in `local.prod_lambda_names`, and no other
Lambda name is looked up apart from the views Lambda. Monitoring watches 15 of
them all the time, plus SNOW and Nextthink_Handoff when D9 is on
(`prod_us_layer13_monitoring.tf:29-32`).

---

## 2. IAM roles

### 2a. Roles our code looks up (`data "aws_iam_role"` or attachments to an existing role)

| Name | Looked up by (file:line) | Created by | Match? |
|---|---|---|---|
| `TODO-prod-SNOW-execution-role` | `prod-us.auto.tfvars:116` -> `prod_lambda.tf:106` -> `lambda-snow-btsgsd-prod/main.tf:30-31` | must already exist | **TODO** (placeholder) |
| `TODO-prod-Nextthink_Handoff-execution-role` | `prod-us.auto.tfvars:117` -> `prod_lambda.tf:243` -> `lambda-nextthink-handoff/main.tf:89-90` | must already exist | **TODO** (placeholder) |
| `TODO-prod-conversionOfQueueMetrics-execution-role` | `prod-us.auto.tfvars:119` -> `prod_lambda.tf:214` -> `conversionOfQueueMetrics-prod/main.tf:2-3` | must already exist | **TODO** (placeholder) |
| `TODO-prod-lex-yesNo-execution-role` | `prod-us.auto.tfvars:120` -> `prod_lambda.tf:170` -> `BTSGSD-lex-yesNo-prod/main.tf:3-4` | must already exist | **TODO** (placeholder) |
| `TODO-prod-lex-QueueFlow-Callback-execution-role` | `prod-us.auto.tfvars:121` -> `prod_lambda.tf:262` -> `BTSGSD-lex-QueueFlow-Callback-prod/main.tf:3-4` | must already exist | **TODO** (placeholder) |
| `BTSGSD-IVA-Lambda-Warmup-Scheduler-Role` | `prod-us.auto.tfvars:118` -> `prod_lambda.tf:131,199` -> `silence_guard-prod/scheduler.tf:1-2`, `UpdateSessionAttributes-prod/scheduler.tf:2-3`. Hard-coded in `lambda-snow-btsgsd-prod/scheduler.tf:2`, `lambda-servicenow-interaction/scheduler.tf:2`, `lambda-nextthink-handoff/scheduler.tf:2` | must already exist | **MUST EXIST** |
| `BTSGSD-PROD-US-CTR-Survey-lambda-role` | `iam-ctr/variables.tf:11` (module default, used by `prod_us_layer02_foundation.tf:93-103`) | `lambda-ctr-survey/iam.tf:2-7` (`${function_name}-lambda-role`) | OK |
| `BTSGSD-PROD-US-connect-daily-ctr-export-lambda-role` | `iam-ctr/variables.tf:12` | `lambda-connect-daily-ctr-export/iam.tf:2-7` | OK |
| `BTSGSD-PROD-US-voicemail-lambdaRole` | `voicemail_storage/main.tf:39,303-306` (count 0 because `voicemail_stack_owner = "lambda_pr"`) | `voicemail/iam.tf:7,22` (`${prefix}-lambdaRole`, prefix `BTSGSD-PROD-US-voicemail`) | OK |

The pipeline applies `iam-ctr` (stage L02b) after the CTR Lambdas (stage L02c)
(`pipelines/prod-us-deploy-all.yml:82-101`), so the two CTR roles exist by then.

### 2b. Roles the Lambda modules create (nothing looks these up)

| Name | Created by (file:line) |
|---|---|
| `BTSGSD-PROD-US-silence_guard-role` | `silence_guard-prod/main.tf:36` |
| `BTSGSD-PROD-US-ServiceNow_Interaction-role` | `lambda-servicenow-interaction/main.tf:96` |
| `BTSGSD-PROD-US-UpdateSessionAttributes-role` | `UpdateSessionAttributes-prod/main.tf:51` |
| `BTSGSD-PROD-US-CTR-Survey-scheduler-role` | `lambda-ctr-survey/iam.tf:7` |
| `BTSGSD-PROD-US-connect-daily-ctr-export-scheduler-role` | `lambda-connect-daily-ctr-export/iam.tf:7` |
| `BTSGSD-PROD-US-connect-daily-ctr-consolidation-lambda-role` | `lambda-connect-daily-ctr-consolidation/main.tf:24` |
| `BTSGSD-PROD-US-connect-daily-ctr-consolidation-scheduler-role` | `lambda-connect-daily-ctr-consolidation/main.tf:148` |
| `BTSGSD-PROD-US-voicemail-lambdaRole` | `voicemail/iam.tf:22` |
| `BTSGSD-PROD-US-yesNo-lex-role`, `BTSGSD-PROD-US-customerQueueFlowBot-lex-role`, `BTSGSD-PROD-US-IT-Support_Agent-lex-role` | `lex_bot/main.tf:15` (`${bot_name}-lex-role`), layer 6 |
| `BTSGSD-PROD-US-agentcore-default-gateway-role` (D1) | `prod_us_lookups.tf:69` -> `prod_us_layer10_ai_tools.tf:23` -> `agentcore_gateway/main.tf:70` |

---

## 3. Lambda layers

| Name / ARN | Looked up by (file:line) | Created by | Match? |
|---|---|---|---|
| `arn:aws:lambda:us-east-1:615299751070:layer:AWSOpenTelemetryDistroPython:32` | Used by full ARN, not by name: `prod-us.auto.tfvars:111` -> every Lambda module (`lambda-application-signals/main.tf:22`, `voicemail/lambda.tf:25,39,47,57,67`) | AWS-published layer | **MUST EXIST** (AWS owns it) |
| `BTSGSD-PROD-US-VMX3-Python-Layer` | `voicemail_storage/main.tf:40,455-458` (count 0; and only when `voicemail_create_vmx3_layer = false`) | `voicemail/lambda.tf:94` (module `voicemail`, from the zip in `prod-us.auto.tfvars:143`) | OK |

No other layer is looked up. The lex modules get `layer_arn = otel_layer_arn`
(`prod_lambda.tf:175,267`).

---

## 4. Connect queues

`connect-resources` builds its names from `name_prefix = "BTSGSD-PROD"`
(`prod_us_layer07_connect_config.tf:38`, `connect-resources/main.tf:6-10`).

| Name | Looked up by (file:line) | Created by (file:line) | Match? |
|---|---|---|---|
| `BTSGSD-PROD-US-MAIN-QUEUE` | `prod_us_lookups.tf:55,245-250` (D2); `prod_us_layer13_monitoring.tf:51` | `connect-resources/main.tf:8`, `queues.tf:78` | OK |
| `BTSGSD-PROD-US-OUT-QUEUE` | `prod_us_layer12_flows.tf:20` (CustomerQueueFlow callback override, resolver); `prod_us_layer13_monitoring.tf:52` | `connect-resources/main.tf:9`, `queues.tf:97` | OK |
| `BTSGSD-PROD-US-VM-QUEUE` | `prod_lambda_inputs.tf:117-122` (voicemail); `prod_us_layer09_voicemail.tf:24` (count 0); `prod_us_layer13_monitoring.tf:53` | `connect-resources/main.tf:10`, `queues.tf:115` | OK |
| `BTSGSD-PROD-LATAM-MAIN-QUEUE` | `prod_us_lookups.tf:56` -> `prod_us_layer12_flows.tf:118` -> `btsgsd-Main-IB-Flow/main.tf:5-8` (D2); `prod_us_layer13_monitoring.tf:49` | `connect-resources/main.tf:6`, `queues.tf:37` | OK |
| `BTSGSD-PROD-LATAM-OUT-QUEUE` | `prod_us_layer12_flows.tf:19` (callback override, resolver); `prod_us_layer13_monitoring.tf:50` | `connect-resources/main.tf:7`, `queues.tf:60` | OK |

Other Connect names `connect-resources` looks up are Connect defaults
(MUST EXIST): the routing profile `Basic Routing Profile`
(`routing_profiles.tf:114-117`) and the security profiles `Admin`, `Agent`,
`CallCenterManager` and `QualityAnalyst` (`security_profiles.tf:43-61`). It
creates the routing profile `BTSGSD-PROD-US-AGENT-RP` (`main.tf:11`,
`routing_profiles.tf:2-4`). With D3 on, it also creates `BTSGSD-PROD-LATAM-AGENT-RP`
and `BTSGSD-PROD-VM-AGENT-RP` (`main.tf:12-13`).

---

## 5. Contact flows and flow modules

| Name | Looked up by (file:line) | Created by (file:line) | Match? |
|---|---|---|---|
| `BTSGSD-PROD-US-CustomerQueueFlow` | `prod-us.auto.tfvars:94` -> `prod_us_lookups.tf:274-278` (agent_transfer_queue, always on); `prod_us_lookups.tf:64,252-257` (D2) | `customer_queue_flow/main.tf:14` | OK, but it cannot be planned until `MOH_30SEC` exists (see Prompts) |
| `BTSGSD-PROD-US-SurveyFlow` | `prod_us_lookups.tf:65,259-264` (D2); `prod_us_layer13_monitoring.tf:39` | `aiagent_survey_flow/main.tf:26` | OK |
| `BTSGSD-PROD-US-Views` | `prod_us_lookups.tf:66,266-271` (D2); `prod_us_layer13_monitoring.tf:40` | `abbvie_views/main.tf:12` | OK, but it needs the views Lambda (MUST EXIST) |
| `BTSGSD-PROD-US-AgentToAgentTransferFlow` | `prod-us.auto.tfvars:72` -> `prod_us_layer07_connect_config.tf:13-18` (D6) | `agent_to_agent_transfer_flow/main.tf:5` | OK |
| `BTSGSD-PROD-US-OutboundWhisperFlow` | Not looked up today: `queue_outbound_whisper_flow_name = null` (`prod-us.auto.tfvars:65`). When it is set, `prod_us_layer07_connect_config.tf:21-26` looks it up. | `outbound_whisper_flow/main.tf:5` (D7) | Not used yet. When you set it, use exactly this string. |
| `BTSGSD-PROD-US-Main-IB-Flow` | `prod_us_layer13_monitoring.tf:43` (D2) | `btsgsd-Main-IB-Flow/main.tf:167` (D2) | OK |
| `Default customer queue` | `voicemail/variables.tf:52` -> `voicemail/connect.tf:53-56`; `voicemail_connect/main.tf:101-104,251` (count 0) | Connect creates it with every instance | **MUST EXIST** (Connect default) |
| Flow module `BTSGSD-PROD-US-VMX3_Main_VM_Module` | `prod_us_lookups.tf:61,224-228` (used by SurveyFlow); `prod_us_layer12_flows.tf:12-13` (CustomerQueueFlow resolver override for `VMX3_Main_VM_Module_btsgsd-prod-us-east-1`) | `voicemail/connect.tf:15,148-150` (module `voicemail`) | OK |
| `BTSGSD-PROD-US-VMX3_Basic_Task_Flow`, `BTSGSD-PROD-US-VMX3_Guided_Task_Flow` | Not looked up | `voicemail/connect.tf:13-14,111-138` | (created only) |

How the CustomerQueueFlow resolver works
(`connect_flow_resource/scripts/resolve_customer_queue_dependencies.py`):

- It reads each name from the export (`customer_queue_flow/assets/BTSGSD_Abbvie_CustomerQueueFlow.json`).
- It replaces the name through `customer_queue_dependency_names`
  (`prod_us_layer12_flows.tf:11-21`). If there is no replacement, it keeps the
  exported name.
- It then needs an exact match in prod.

| Name in the export | Name looked up in prod | Created by | Match? |
|---|---|---|---|
| `VMX3_Main_VM_Module_btsgsd-prod-us-east-1` (flow module) | `BTSGSD-PROD-US-VMX3_Main_VM_Module` | `voicemail/connect.tf:15` | OK |
| `BTSGSD-Survey-DataTable` (data table) | `BTSGSD-PROD-US-PROMPT-DATATABLE` | `connect-data-table/assets/prompt/config.json:2` | OK |
| `MOH_30SEC` (prompt, no replacement) | `MOH_30SEC` | `connect-resources/prompts.tf:15`, only when the S3 URI is set | **TODO** (S3 URI is null) |
| Lex bot `BTSGSD-SSO-US-customerQueueFlowBot`, alias `BTSGSD-SSO-US-PROD` | `BTSGSD-PROD-US-customerQueueFlowBot` / `BTSGSD-PROD-US-PROD` | `lex_bot/main.tf:42`, `lex_bot/alias.tf:56` (via `prod_us_layer06_lex.tf:43,55`) | OK |
| Lex bot `BTSGSD-SSO-US-yesNo`, alias `BTSGSD-SSO-US-PROD` | `BTSGSD-PROD-US-yesNo` / `BTSGSD-PROD-US-PROD` | same, via `prod_us_layer06_lex.tf:14,26` | OK |
| Two dev queue ARNs in `callbackOutboundQueue` | `BTSGSD-PROD-LATAM-OUT-QUEUE`, `BTSGSD-PROD-US-OUT-QUEUE` | `connect-resources` (see Queues) | OK (both ARNs in the export match the map keys exactly) |

---

## 6. Prompts

| Name | Looked up by | Created by | Match? |
|---|---|---|---|
| `MOH_30SEC` | CustomerQueueFlow resolver (see above) | `connect-resources/prompts.tf:11-16`, only when `moh_30sec_prompt_s3_uri` is set (`prod-us.auto.tfvars:69` = null) | **TODO** |
| `Beep.wav` | `prod_lambda_inputs.tf:124-129` (voicemail); `connect-resources/variables.tf:255` + `prompts.tf:2-7` | Connect default prompt | **MUST EXIST** (Connect default) |
| `Music_Pop_ThisAndThatIsLife_Inst.wav`, `Music_Rock_EverywhereTheSunShines_Inst.wav`, `Music_Jazz_MyTimetoFly_Inst.wav`, `Music_Pop_ThrowYourselfInFrontOfIt_Inst.wav`, `CustomerQueue.wav`, `CustomerHold.wav` | `connect-resources/variables.tf:256-261` + `prompts.tf:2-7` | Connect default prompts | **MUST EXIST** (Connect default) |

---

## 7. Views

| Name | Looked up by | Created by | Match? |
|---|---|---|---|
| `BTSGSD-PROD-US-Customer Details` (contains a space) | `prod_us_lookups.tf:62,231-242` (resolver `scripts/resolve-connect-view.py`, exact match) | `prod_us_layer11_views.tf:10` -> `connect_views/main.tf:2` | OK |
| `BTSGSD-PROD-US-Customer Information` (contains a space) | `prod_us_lookups.tf:63,231-242` | `prod_us_layer11_views.tf:24` -> `connect_views/main.tf:2` | OK |
| `BTSGSD-PROD-US-Voicemail Task View` | Not looked up (the guided flow uses the resource directly) | `voicemail/connect.tf:16,92-94` | (created only) |

---

## 8. Data-table stacks (CloudFormation)

| Name | Looked up by | Created by | Match? |
|---|---|---|---|
| Stack `BTSGSD-PROD-US-SurveyDataTable` | `prod_us_lookups.tf:57,205-208`; `prod_lambda_inputs.tf:139-143` (voicemail) | `connect-data-table/assets/prompt/config.json:3`, `connect-data-table/main.tf:168` | OK |
| Stack `BTSGSD-PROD-US-BTS-GSD-CustomerNumber` | `prod_us_lookups.tf:58,211-215` (D2) | `connect-data-table/assets/customer-number/config.json:3` | OK |
| Stack `BTSGSD-PROD-US-TopLevelBlockerMessage` | `prod_us_lookups.tf:60,217-221` (D2) | `prod_us_layer08_data_tables.tf:56,71` -> `v2v-connect-data-table/main.tf:148` | OK |
| Stack `BTSGSD-PROD-US-CustomerNumberDataTable` | Not looked up (`local.names.customer_number_stack` is unused) | `prod_us_layer08_data_tables.tf:48,71` | (created only) |

All these stacks have a `DataTableArn` output, which the lookups read.

---

## 9. Other names checked (quick)

| Name | Looked up by | Created by | Match? |
|---|---|---|---|
| Connect instance alias `btsgsd-prod-us-east-1` | `prod_us_lookups.tf:16,88-91`; `lambda-ctr-survey/data.tf:2`; `lambda-connect-daily-ctr-export/data.tf:2`; monitoring | `connect-us/main.tf:2,19`, with `contact_center_alias = "btsgsd"` from `terraform.tfvars:5` | OK |
| DynamoDB `BTSGSD-PROD-US-queueInfo` | `prod_lambda_inputs.tf:46,105-109` | `prod_us_layer02_foundation.tf:20` | OK |
| S3 `btsgsd-prod-us-connect-reporting-bucket` and KMS `alias/btsgsd-prod-us-connect-reporting-bucket` | `prod_us_lookups.tf:194-202`; `prod_lambda_inputs.tf:51,111-115` | `prod_us_layer02_foundation.tf:52` -> `s3_connect_reporting/main.tf:30,64` | OK |
| Security group `BTSGSD-PROD-US-LAMBDA-core-sg` | `prod_lambda_inputs.tf:79-82`; `lambda_security_groups/main.tf:24-26` | The pipeline-only choice `lambda_core_security_group` (`prod-us-pipelines.yml:164-242`, name at line 223), not a prod-us module block | **MUST EXIST** (create it with that choice first) |
| S3 `TODO-prod-connect-call-recordings-bucket` | `prod-us.auto.tfvars:141` -> `prod_lambda_inputs.tf:134-137` | must already exist | **TODO** (placeholder) |
| Lex `BTSGSD-PROD-US-IT-Support_Agent`, alias `btsgsd-alias-prod-sso` | `prod_us_lookups.tf:182-191` (D2); `prod_us_layer06_lex.tf:103-104` -> `connect_lex_bot_association/main.tf:36-44` | `prod_us_layer06_lex.tf:81,89` -> `lex_bot` (`configure_it_support.py` creates the alias) | OK |
| AI agent `BTSGSD-PROD-US-SupportAgent` | `prod_us_lookups.tf:161-169` (D2); `prod_us_layer10_ai_tools.tf:48-56` (D1+D2) | `prod_us_layer04_ai_agent.tf:32` -> `connect_ai_agent/main.tf:199` (D2) | OK |
| Gateway stack `BTSGSD-PROD-US-AgentCore-DefaultGateway` | `prod_us_lookups.tf:281-285` (D1); monitoring | `prod_us_layer10_ai_tools.tf:21` -> `agentcore_gateway/main.tf:245` (D1) | OK |
| Gateway tool names (`...-snow-userlookup___UserLookUp___UserLookUp`, `...-nexthink-handoff___handoff`, `...-snow-interaction___Interaction__Interaction`) | `prod_us_layer04_ai_agent.tf:17-19`; `prod_us_layer10_ai_tools.tf:71-73` | `agentcore_gateway/main.tf:27,174,262,299,344,373` | OK (the target name, then `___`, then the tool name) |
