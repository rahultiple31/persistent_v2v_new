# Phase 2: prod-us build on a branch

Branch: `Feature_Amit_Prod_Staging_Migration`, pushed to origin under the same name. It is based on `origin/main` (a6b7763) and contains two commits plus a merge:
1. our Phase 2 work;
2. a merge of `origin/feature_branch` (the Lambda PR, now abandoned), with fixes.

The branch goes to main as ONE PR. Nothing was deployed, and no Terraform or AWS command was run. `PROD_US_SCOPE.md` is the scope used; where it differs from `PROD_US_DISCOVERY.md` section H, the scope file wins.

> **Changed by the merge (section 8):** the 17 Lambdas are now **created by this branch** (`environments/prod-us/prod_lambda.tf`, stages L02c and L08v), not looked up as already existing.

## 1. What was built, in plain words

- **prod-us is blocked in `prod-pipelines.yml`.** That pipeline plans the whole root with no target, so it would have pulled the Connect instance into every state file.
- **The in-scope layers are added to `environments/prod-us`.** Each one is a module block, one per pipeline choice, and each choice has its own state file at `terraform-state/prod/us-east-1/<module>/terraform.tfstate`.
- **Layers link only through lookups.** A layer finds what an earlier layer made by name or alias (data sources and small read-only lookup scripts). It never references another layer's module, and in particular never references the module that *creates* the Connect instance.
- **Already-done items are looked up, never created.** That covers the security groups, the secrets and the existing roles. **The 17 Lambdas are no longer in this list:** since the merge, this branch creates them (stage L02c, and stage L08v for voicemail). Later layers still find them by name.
- **Decisions D1–D10 are flags that default to OFF**, in `prod_us_decisions.tf` and `prod-us.auto.tfvars`.
- **S3 Object Lock is not enabled anywhere** in the new code.
- **New pipeline: `pipelines/prod-us-deploy-all.yml`.** It deploys the layers in order. Each layer goes validate → plan → automatic create-only check → manual approval → apply.
- **Review follow-ups** (section 7):
  - plan mode now reports every stage;
  - validate runs before plan, without AWS;
  - voicemail is left to the Lambda PR (see `OVERLAP.md`);
  - the AI assistant is added as D11 / stage L04a;
  - the AWS session length is now a setting.

## 2. Files changed

### Pipelines
| File | Change |
|---|---|
| `prod-pipelines.yml` | prod-us is removed from the environment list and blocked by a guard step. prod-eu and prod-ap are unchanged. |
| `prod-us-pipelines.yml` | The S3 `prod-us.tfvars.json` download is now **optional**: with no file, it uses `prod-us.auto.tfvars`. The new layer choices are added to the module list. |
| `pipelines/prod-us-deploy-all.yml` | **New.** The full ordered run (see section 3). |
| `scripts/aws-oidc.sh` | Opt-in fixed session length: when `AWS_SESSION_DURATION_SECONDS` is set, it calls AssumeRoleWithWebIdentity once with `--duration-seconds`. Other pipelines don't set it, so they are unchanged. |

### environments/prod-us (root)
| File | Change |
|---|---|
| `providers.tf` | Adds the awscc, archive, external and time providers, plus default (unaliased) aws/awscc providers so a nested module can never use an unconfigured one. |
| `main.tf` | Passes the D5 flag to `connect_us_east_1`. With the flag off, the instance doesn't change. |
| `prod_us_decisions.tf` | **New.** Flags D1–D11, all false. |
| `prod_us_inputs.tf` | **New.** Prod inputs, with TODO notes. Includes `voicemail_stack_owner` (default `"lambda_pr"`, see `OVERLAP.md`). |
| `prod_us_layer04a_ai_domain.tf` | **New.** D11: the Q in Connect assistant. |
| `prod_us_lookups.tf` | **New.** Shared lookups: the instance by alias `btsgsd-prod-us-east-1`, the Lambdas by prod name, the Q in Connect assistant, the Lex aliases, data tables, views and flows. |
| `prod_us_layer02_foundation.tf` … `prod_us_layer13_monitoring.tf` | **New.** One file per layer. |
| `prod-us.auto.tfvars` | **New.** Prod values with TODO markers. No secrets. |
| `metadata/views/customer_information.json` | **New.** Copy of the dev Customer Information view layout. |
| `metadata/data-tables/customer_number.csv`, `top_level_blocker.csv` | **New.** Copied from dev. **They still hold the dev phone numbers.** |

### modules-prod: new modules
| Module | What it does |
|---|---|
| `dynamodb` | queueInfo table (prod copy of the dev module, with deletion protection on). |
| `cloudwatch_log_group` | Creates the listed log groups. |
| `s3_connect_reporting` | Reporting bucket with KMS, versioning, public-access block and a TLS-only policy. **No Object Lock.** |
| `voicemail_storage` | Voicemail buckets (**no Object Lock**), KMS keys, the Kinesis `voiceMail` stream and its instance association. The Lambda role and the VMX3 layer are looked up, and created only if a flag says so. **Off by default:** the Lambda PR creates the same resources. |
| `voicemail_events` | The 3 voicemail EventBridge rules and their Lambda permissions. The Lambdas and buckets are looked up. **Off by default** (same reason). |
| `voicemail_connect` | VMX3 flow module, the 2 task flows, the Voicemail Task View, and the timestamper/presigner Connect permissions. **Off by default** (same reason). |
| `ai_domain` | D11: the Q in Connect assistant `BTSGSD-PROD-US-ai-domain` (type AGENT, no knowledge base) and its WISDOM_ASSISTANT association. Prod copy of the dev `dev_ai_domain` CloudFormation stack. |
| `connect-data-table` | Terraform added (prod copy of the dev module, prod names in `config.json`). Used for PROMPT-DATATABLE and BTSGSD-CustomerNumber. |
| `connect_lambda_associations` | Lets Connect call an existing Lambda (used for conversionOfQueueMetrics). |
| `connect_lex_bot_association` | Adds the IT Support Lex alias to the instance's Lex list. |
| `lambda_endpoint_associations` | D8: the endpoint security group on the 5 VPC endpoints. |

The existing `modules-prod/voicemail` module is **not used**: it would create the 6 Lambdas again, and it enables Object Lock.

### modules-prod: edited modules
| Module | Change |
|---|---|
| `connect_ai_agent` | The knowledge base is optional. With no knowledge base (prod) the Retrieve tool is left out and only Complete and Escalate are kept. |
| `connect-resources` | These inputs are now optional: outbound caller ID, whisper flow, quick-connect flow and help-desk quick connects. New flags `create_quick_connects` (D6) and `create_latam_vm_routing_profiles` (D3). |
| `connect-us` | D5 flag `instance_settings_enabled` (Contact Lens, flow logs). Off means no change. |
| `monitoring` | The gateway stack is optional; with no gateway, the 3 gateway alarms are skipped. |
| `connect_views` | Optional `view_description` input. The default keeps today's value. |
| `btsgsd-Main-IB-Flow`, `aiagent_survey_flow` assets | Only the dev display labels are renamed (see `RENAME_MAP.md`). |

### Scripts and documents
| File | Change |
|---|---|
| `scripts/resolve-connect-ai-assistant.py` | **New.** Read-only. Finds the Q in Connect assistant through the instance's WISDOM_ASSISTANT integration, and optionally the newest SupportAgent version. |
| `scripts/resolve-connect-view.py` | **New.** Read-only. Finds a view ARN by name. |
| `RENAME_MAP.md` | **New.** Every renamed name, old → new. |
| `OVERLAP.md` | **New.** What the Lambda PR creates compared with what we create, and the action for each. |
| `PHASE2_CHANGES.md` | This file. |

## 3. What each pipeline stage deploys

How every stage runs:
- **Validate:** each module's job first runs `terraform init -backend=false` and `terraform validate`. This needs no AWS access, so code errors show up even when the plan can't run.
- **Plan:** one parallel job per module.
- **Create-only check:** automatic. A stage passes only if every change is a plain "create".
- **Layer results:** a job prints one row per module (validate result, plan result).
- **Approval:** ManualValidation.
- **Apply:** one parallel job per module that has changes.

Modules with no changes (for example, flags that are off) are skipped, and a stage with nothing to create needs no approval.

| Stage | Modules (= state files) | Creates |
|---|---|---|
| Guard | — | Checks the branch: plan from `main` or `Feature_Amit_Prod_Staging_Migration`; apply from `main` only. |
| L02a | `dynamodb`, `cloudwatch_log_group`, `s3_connect_reporting`, `voicemail_storage`, `lambda_endpoint_associations` (D8) | queueInfo table; 3 log groups; reporting bucket; endpoint SG association (D8 only). Voicemail storage is created only if `voicemail_stack_owner = "promotion"`. |
| L02c | the 11 non-voicemail Lambda modules from `prod_lambda.tf` (SNOW, silence_guard-prod, ServiceNow_Interaction, lex_yesno, UpdateSessionAttributes, conversion_of_queue_metrics, Nextthink_Handoff, lex_queueflow_callback, lambda-ctr-survey, lambda-connect-daily-ctr-export, lambda-connect-daily-ctr-consolidation), as parallel jobs | 11 Lambda functions, plus their log groups, the roles some modules create, policies, warm-up and daily schedules, and their Connect / AgentCore permissions. |
| L02b | `iam-ctr` | `BTSGSD-PROD-US-ctr-reporting-policy`, attached to the 2 CTR Lambda roles (created in L02c, so L02b now runs after L02c). |
| L04a | `ai_domain` (D11) | Q in Connect assistant `BTSGSD-PROD-US-ai-domain` and its association with the instance. |
| L04 | `btsgsd_support_agent` (D2) | SupportAgent and prompt, with no knowledge base. |
| L05b | `voicemail_events`, `queue_metrics_connect` | Connect permission for conversionOfQueueMetrics. The 3 voicemail rules are created only if `voicemail_stack_owner = "promotion"`. |
| L06 | `lex_yesno_bot`, `lex_customer_queue_flow_bot`, `lex_bot` | yesNo, customerQueueFlowBot and IT-Support_Agent bots. Alias policies use the **prod** instance ARN, and the first two are added to the instance. |
| L06b | `lex_it_support_connect` | Adds the IT Support bot to the instance's Lex list. |
| L07 | `connect_resources` | 5 queues, US-AGENT-RP, hours of operation, 15 agent statuses and the security profiles. Also MOH_30SEC (if its S3 URI is set), LATAM/VM routing profiles (D3), quick connects (D6) and users (D4). |
| L08 | `prompt_data_table`, `bts_gsd_customer_number_data_table`, `prod_connect_data_tables` | PROMPT-DATATABLE, BTSGSD-CustomerNumber, CustomerNumberDataTable, TopLevelBlockerMessage. |
| L08v | `voicemail` (`prod_lambda.tf`) | The 6 voicemail Lambdas, plus their role, the VMX3 layer, both buckets (Object Lock **off**), the KMS keys, the Kinesis stream and its instance association, the 3 EventBridge rules, the RecordingProcessor mapping, the VMX3 flow module, both task flows and the Voicemail Task View. It needs the VM queue (L07) and PROMPT-DATATABLE (L08). |
| L09 | `voicemail_connect` | Nothing by default: stage L08v's `voicemail` module creates these. With `voicemail_stack_owner = "promotion"`: VMX3_Main_VM_Module, VMX3_Basic_Task_Flow, VMX3_Guided_Task_Flow, Voicemail Task View. |
| L10a | `agentcore_gateway` (D1) | gateway-quick-start stack with its 3 targets. |
| L10b | `connect_Integrations`, `btsgsd_support_agent_tools_access` (D1) | Connect MCP integration; SupportAgent access to the MCP tools. |
| L11 | `connect_views`, `customer_information_view` | Customer Details and Customer Information views. |
| L12a | `abbvie_views`, `aiagent_survey_flow`, `customer_queue_flow`, `outbound_whisper_flow` (D7) | Views flow, SurveyFlow, CustomerQueueFlow, OutboundWhisperFlow. |
| L12b | `agent_to_agent_transfer_flow` | AgentToAgentTransferFlow. |
| L12c | `btsgsd-Main-IB-Flow` (needs D2) | Main-IB-Flow, last. |
| L13 | `monitoring` | SNS topic and alarms: 76 with every flag off, 89 with all on. |

**How to use it**
1. Create a pipeline in Azure DevOps from `pipelines/prod-us-deploy-all.yml`.
2. Add the secret variable `AWS_PROD_OIDC_ROLE_ARN`.
3. Run `runMode = plan` from the feature branch. Nothing changes in AWS.
   - **Every stage runs**, even after failures.
   - On a first run, every layer after L02a will report failed plans, because the resources it looks up don't exist yet. That is expected. Their **validate** results still show whether the code is correct.
   - Stages with failures finish as "succeeded with issues", with the per-module table in each "Layer results" job.
4. After review and merge, run `runMode = apply` from `main`. This mode is **strict**: any failed validate, plan, check or rejected approval stops the run.
5. **AWS session length:** the `awsSessionDurationSeconds` parameter, default 3600, allowed 900–43200. It is passed to AssumeRoleWithWebIdentity as `DurationSeconds`. **The OIDC role's MaxSessionDuration must be at least this value**, or every job fails at sign-in. Raise it for long Lex applies.

**OIDC note.** The pipeline gets AWS access through the role in `AWS_PROD_OIDC_ROLE_ARN`.
- **Branch:** Azure DevOps OIDC tokens normally don't include the branch in the subject, so a plan from the feature branch should **not** be blocked by the role's trust policy.
- **New pipeline:** if the trust policy's `sub` condition names one specific pipeline definition, this **new** pipeline will be refused until the trust policy is updated. Please check the role's trust policy (`sub` and `aud` conditions).

## 4. Deviations from the scope (please review)

1. **Voicemail Task View is created in layer 9, not layer 11.** The guided task flow contains the view ARN, so the view must exist first.
2. **Main-IB-Flow is wired to the in-scope `BTSGSD-PROD-US-MAIN-QUEUE` and `BTSGSD-PROD-US-CustomerQueueFlow`.** Dev uses an out-of-scope dev queue and the out-of-scope Transfer-To-Agent flow.
3. **Main-IB-Flow is skipped until D2 is on.** It needs the SupportAgent version ARN.
4. **AgentToAgentTransferFlow uses `BTSGSD-PROD-US-CustomerQueueFlow`.** Its dev customer-queue flow is out of scope.
5. **Warm-up rules are not built.** They are schedules created with the Lambdas (each Lambda module's `scheduler.tf`), so they should already exist.
6. **The Q in Connect assistant (the "AI domain") is not created.** It is not in scope, so it is looked up instead.
7. **The SupportAgent gets its MCP tools on a second pass.** The gateway (layer 10) comes after the agent (layer 4).
8. **The queueInfo table has deletion protection on.** Dev has it off.
9. **D10 is read as:** ON = the yesNo and customerQueueFlowBot bots (and their log groups) already exist, so they are not created.

## 5. Open TODOs

### Before the first apply (these would make a layer fail)
| # | TODO | Where |
|---|---|---|
| 1 | Set the secret pipeline variable `AWS_PROD_OIDC_ROLE_ARN`, and check the role trust policy (section 3). Also check the role's **MaxSessionDuration** is at least `awsSessionDurationSeconds` (3600). | Azure DevOps / IAM |
| 2 | Decide D11. Either an assistant already exists and is associated with the prod instance (leave D11 off), or turn D11 on so stage L04a creates one. Layer 6 (IT Support bot) and layer 4 (D2) look it up. | team |
| 2a | **Lambda PR coordination (`OVERLAP.md`):** turn off Object Lock on the PR's voicemail buckets; set `associate_*_stream = true`; look up the Connect instance instead of using `module.connect_us_east_1`; supply `prod_lambda` values; agree on which pipeline replaces `prod-us-pipelines.yml`; resolve the `providers.tf` conflict; apply in the order shown in `OVERLAP.md`. | Lambda PR owner |
| 3 | Replace the **dev phone numbers** with prod numbers. | `modules-prod/connect-data-table/assets/customer-number/data.csv`, `environments/prod-us/metadata/data-tables/*.csv`; also check the phone number in `modules-prod/btsgsd-Main-IB-Flow/assets/BTSGSD-Main-IB-Flow.json` |
| 4 | `moh_30sec_prompt_s3_uri`: S3 URI of the 30-second MOH .wav. CustomerQueueFlow can't be planned without it. | `prod-us.auto.tfvars` |
| 5 | `views_lambda_name` (`BTSGSD-PROD-US-views`): confirm it exists. It is not one of the 17 Lambdas, and the Views flow needs it. | `prod-us.auto.tfvars` |
| 6 | Voicemail role, layer, buckets, Kinesis stream, rules and flows: the Lambda PR now creates them (`voicemail_stack_owner = "lambda_pr"`). Only if that changes, set `"promotion"` and the `voicemail_create_*` inputs. | `prod-us.auto.tfvars` |
| 7 | Possible duplicate Lambda permissions: checked against the Lambda PR in `OVERLAP.md`, and none clash in code. Still check in prod (errors only show at apply) for anything added outside Terraform: the queue-metrics Connect permission (L05b) and the Lex-hook permissions (L06). | AWS console |
| 8 | Check the prod instance isn't already streaming CTRs or agent events to another Kinesis stream. Connect allows one stream per type. | AWS console |
| 9 | Confirm the reporting bucket can hold the PROMPT-DATATABLE CloudFormation template (it is over the 51 KB inline limit). | team |

### Values still to provide
| # | TODO | Where |
|---|---|---|
| 10 | `outbound_caller_id_number_id`: UUID of the claimed prod phone number for the queues' outbound caller ID. | `prod-us.auto.tfvars` |
| 11 | Quick connect details (D6): `quick_connect_usernames`. | `prod-us.auto.tfvars` |
| 12 | `monitoring_alert_email_addresses`: prod on-call emails (empty today). | `prod-us.auto.tfvars` |
| 13 | `queue_info_kms_key_alias`: dev uses `alias/IAI`; confirm it exists in prod (null today = AWS-owned key). | `prod-us.auto.tfvars` |
| 14 | `connect_instance_url` (D1). | `prod-us.auto.tfvars` |
| 15 | Prod VPC endpoint Name tags (D8; the module defaults are the dev names). | `modules-prod/lambda_endpoint_associations` |
| 16 | Kinesis → RecordingProcessor mapping: now created by the Lambda PR's voicemail module. Only relevant if `voicemail_stack_owner = "promotion"`. | — |

### Decisions (flags, all OFF)
D1 gateway and tools (needs D9) · D2 SupportAgent (also unlocks Main-IB-Flow) · D3 LATAM/VM routing profiles · D4 users · D5 instance settings · D6 quick connects · D7 OutboundWhisperFlow · D8 VPC endpoint SG · D9 SNOW/Nextthink live · D10 the "Done" Lex bots · D11 create the Q in Connect assistant (stage L04a).

### Second passes
These are **updates**, so the create-only check blocks them in deploy-all. Run them one module at a time with `prod-us-pipelines.yml`:
- `queue_outbound_whisper_flow_name`, once OutboundWhisperFlow exists (D7). Updates the queues.
- `agentcore_gateway_id_audience` after the first gateway apply, and `support_agent_gateway_tools_enabled` (D1). The second one updates the SupportAgent.
- D5 instance settings: the `connect_us_east_1` choice.
- D6 quick connects: they need AgentToAgentTransferFlow, which is created in layer 12.

### For other teams and later
- **Packager task flow:** resolved. The Lambda PR's voicemail module creates the task flow and points the Packager's `default_guided_task_flow` at it.
- **Lambda PR (`origin/feature_branch`):** it does deploy `modules-prod/voicemail` as a whole. Ours is now off by default, so nothing clashes. The Object Lock problem and the other asks are listed in `OVERLAP.md`. I did not edit the PR's code.
- **Not done:** "update the input schema of complete/escalate/retrieve" (D1). The new schemas are needed first.
- **May be needed:** AI agent permissions for the supervisor/manager security profiles.
- **Not in the AWS provider:** the D5 items Lex bot management, bot analytics, transcripts and AI agent traces. They need console steps or a script.
- **Alarm count:** 76–89 alarms, against 85 in the workbook. Confirm the list.
- **Long applies:** the AWS session length is now the `awsSessionDurationSeconds` parameter (default 3600). Raise it, together with the role's MaxSessionDuration, if long Lex builds run out of time.

## 6. Checks run
- **Terraform 1.10.5 is not installed on this machine** (nor the AWS CLI or Python), so `terraform fmt` and `terraform validate -backend=false` were **skipped** here. The pipeline now runs `init -backend=false` plus `validate` as the first step of every plan job.
- **Bracket balance:** all 43 changed `.tf` files from Phase 2 pass, and so do the 7 changed in the follow-up.
- **`scripts/aws-oidc.sh`:** `bash -n` syntax check passes. It has not been run against AWS.
- **Root references:** every `var.`, `local.`, `data.` and `module.` reference in `environments/prod-us` points at something declared. Every module block's arguments match the module's variables, and all required inputs are set.
- **Module references:** the same checks inside the new and edited modules.
- **JSON:** the new and edited JSON files parse.
- **Pipeline YAML:** checked for tabs, indentation and balanced `${{ }}` only. No YAML parser was available, so Azure DevOps will do the real check when the pipeline is created.
- **Python scripts:** not run (no Python here).

## 7. Review follow-ups (second round)
| # | Request | Done |
|---|---|---|
| 1 | Plan mode reports all stages | **Plan mode:** each stage runs whatever happened before it (only the branch guard or a cancel stops it). Failed validate or plan steps don't stop the job (`continueOnError`). A "Layer results" job lists every module's validate and plan result, and marks the layer "succeeded with issues". **Apply mode:** unchanged and strict; any failure stops the run. |
| 2 | Validate before plan | A separate first step, `init -backend=false` + `validate`, needs no AWS. The plan step now does only init with the backend, then plan. |
| 3 | Overlap with the 17 Lambdas | `OVERLAP.md`. The Lambda PR (`origin/feature_branch`) creates the whole voicemail stack with the same names as ours, so ours is **switched to lookups** (`voicemail_stack_owner = "lambda_pr"`). Nothing else clashes. Six problems need the PR owner (Object Lock, Kinesis association off, direct `module.connect_us_east_1` reference, required `prod_lambda` values, the deleted `prod-us-pipelines.yml`, the `providers.tf` conflict). |
| 4 | Q in Connect assistant | New module `modules-prod/ai_domain`, stage **L04a_AI_Domain** before L04, flag **D11 `d11_create_ai_assistant`** (default off). Also added as a choice in `prod-us-pipelines.yml`. |
| 5 | AWS session length | Parameter and variable `awsSessionDurationSeconds` (default 3600), passed as `AWS_SESSION_DURATION_SECONDS` to every plan and apply job. `aws-oidc.sh` then uses `--duration-seconds`. The role's MaxSessionDuration must allow the value. `prod-us-pipelines.yml` doesn't set it, so it keeps the old behaviour (about 1 hour). |
| 6 | Review package | `phase2.patch` (see the summary in chat). |

## 8. Lambda PR merged into this branch (third round)
`origin/feature_branch` is abandoned and merged here (`git merge`, no rebase), so everything goes to main as one PR.

**Conflicts, both resolved to our version:**
- `prod-us-pipelines.yml`: the PR deleted it; it is kept.
- `environments/prod-us/providers.tf`: the PR added the same providers; our version is kept, and nothing is defined twice.

**Also brought in by the PR, outside prod-us:**
- `proxy_backend/CICD/azure-cicd.yml` is deleted;
- `proxy_backend/src/prompts/builtinPrompts.js` is edited;
- `webapp/constants.js` and `webapp/utils/translationGuards.js` are edited.

**Fixes to the PR's code:**

| `OVERLAP.md` problem | Fix |
|---|---|
| 1 Object Lock | `modules-prod/voicemail/main.tf`: `object_lock_enabled = false`. |
| 2 Kinesis streaming off | `associate_ctr_stream` and `associate_agent_events_stream` now default to true, and are also set in `prod-us.auto.tfvars`. TODO: confirm prod isn't already streaming to another Kinesis stream. |
| 4 Direct module references | `prod_lambda.tf` now uses `local.prod_instance_arn`, the instance looked up by alias, instead of `module.connect_us_east_1`. The two `depends_on = [module.connect_us_east_1]` are removed. **Also fixed, same problem:** the Lambdas took their security group from `module.lambda_security_groups`, which creates the endpoint SG, so every Lambda plan would have tried to create that SG in its own state. It is now `data.aws_security_group.prod_lambda_core`, the core SG looked up by name. |
| 5 `prod_lambda` values | Now in `prod-us.auto.tfvars`: names and public ARNs only, with secrets referenced by name. Values that earlier layers create are looked up instead: the queueInfo table, the reporting bucket and KMS key, the VM queue, the Beep prompt, PROMPT-DATATABLE and the Q in Connect assistant. `lex.*_alias_arn` stays null. |
| 6 Pipelines | `prod-us-pipelines.yml` is kept; deploy-all gets the new stages (below). |

**Other changes in this round:**
- **Voicemail switch:** `voicemail_stack_owner = "lambda_pr"` is kept, so our three voicemail modules stay off. The PR's `voicemail` module is the one that creates the stack, in stage L08v.
- **New stages:** L02a → **L02c_Lambdas** (11 parallel jobs) → L02b → L04a … L08 → **L08v_Voicemail** → L09 … L13. All 12 modules were already choices in `prod-us-pipelines.yml`.
- **Lambda packaging:** the ZIPs are built by Terraform's `archive_file` during **plan**. Applying a saved plan doesn't rebuild them, and the apply job starts from a clean checkout. The plan job now saves `metadata/lambda/*.zip` in the plan artifact, and the apply job restores them; both print sha256 checksums. New `.gitignore`: the generated ZIP folder is never committed.
- **Code signing:** `prod_lambda.code_signing_config_arn` is a TODO (null). Until it's set, every VPC Lambda plan stops with a clear message. Nextthink isn't a VPC Lambda, so it would deploy unsigned; the three CTR modules require the ARN anyway.

**New TODOs:**
- the prod code-signing config ARN;
- the five execution role names in `prod_lambda.role_names` (`TODO-…` placeholders; a missing role fails that Lambda's plan);
- the prod Connect call-recordings bucket name;
- see `NAME_CHECK.md` for every looked-up name. **It found no name mismatches**, but these still block plans:
  - **Views Lambda:** `BTSGSD-PROD-US-views` is **not created by anything**. `modules-prod/views_lambda` exists, but no prod root calls it. Either it already exists in prod, or a `module "views_lambda"` block must be added. The `abbvie_views` flow (L12a) needs it.
  - **`MOH_30SEC` prompt:** `moh_30sec_prompt_s3_uri` is still null. This blocks CustomerQueueFlow, then AgentToAgentTransferFlow, then Main-IB-Flow.
  - **Warm-up role:** `BTSGSD-IVA-Lambda-Warmup-Scheduler-Role` must already exist. It is hard-coded in three `scheduler.tf` files.
  - **Choices with no module:** these `prod-us-pipelines.yml` choices have no module in prod-us: `views_lambda`, `connect_queue`, `external_vms`, `prod_foundation`, `s3_prod`, `ssm_prod`. They were there before this change.
- **Order decision with D11 on:** L02c needs the Q in Connect assistant (SNOW, ServiceNow_Interaction and UpdateSessionAttributes look it up), but L04a, which creates it, comes later. With D11 on, either move L04a before L02c (it needs only the instance), or create the assistant first.


## 9. Prod has no BTSGSD-* roles and no assistant (fourth round)
Plan results showed that account 142737100710 has **no BTSGSD-\* IAM roles** and **no Q in Connect assistant** on the instance.

**Lambda execution roles are now created, not looked up.** In SNOW, Nextthink_Handoff, lex-yesNo, lex-QueueFlow-Callback and conversionOfQueueMetrics, `data "aws_iam_role"` became `resource "aws_iam_role"`.

| Role | Created by |
|---|---|
| `BTSGSD-PROD-US-SNOW-role` | SNOW module |
| `BTSGSD-PROD-US-Nextthink_Handoff-role` | Nextthink_Handoff module |
| `BTSGSD-PROD-US-lex-yesNo-role` | lex-yesNo module |
| `BTSGSD-PROD-US-lex-QueueFlow-Callback-role` | lex-QueueFlow-Callback module |
| `BTSGSD-PROD-US-conversionOfQueueMetrics-role` | conversionOfQueueMetrics module |

- **Trust:** `lambda.amazonaws.com` only. In dev these roles are looked up too: they were made outside Terraform, so their trust policies are not in the repo. The trust is copied from the dev and prod modules that do create Lambda roles.
- **Permissions:** exactly what each module already attaches (logs, VPC access where the module had it, telemetry, DynamoDB or the secret). Nothing was added.

**Shared warm-up scheduler role.** New module `lambda_warmup_scheduler_role` (stage L02a) creates `BTSGSD-PROD-US-Lambda-Warmup-Scheduler-Role`.
- **Trust:** `scheduler.amazonaws.com`, as in the dev scheduler role. The role itself has no permissions.
- **Permissions:** each Lambda module attaches its own invoke-only inline policy, as before.
- **Lookups:** the five warm-up schedules now look up this name. It is hard-coded in SNOW, ServiceNow_Interaction and Nextthink `scheduler.tf`, and passed to silence_guard and UpdateSessionAttributes.
- **Removed:** `prod_lambda.role_names` (and its TODO placeholders) is gone from the input and from `prod-us.auto.tfvars`.

**Q in Connect assistant.**
- `d11_create_ai_assistant = true`.
- Stage **L04a now runs right after L02a, before L02c**. The order is Guard → L02a → L04a → L02c → L02b → L04 → … → L13.

**Not added: permissions the new SNOW role would need.** The repo doesn't grant them and dev doesn't show them:
- **VPC network access.** The prod SNOW Lambda runs in the VPC, but dev SNOW doesn't. Without it, creating the function fails at apply.
- **`secretsmanager:GetSecretValue` on `servicenow/prod`.** Dev's out-of-repo role must allow this. Without it, the Lambda fails at runtime.

These need a decision.

## 10. Code signing, secrets by name, SNOW access (fifth round)
**Code signing, the same as dev (option a).**
- **New module `lambda_code_signing` (stage L02a).** It creates:
  - the AWS Signer profile `BTSGSD_PROD_US` (underscores; hyphens are not allowed);
  - a Lambda code-signing config in **"Warn"** mode.
- **Source:** copied from the signing part of `modules-prod/v2v-foundation`. That module is not used as a whole, because it also creates the endpoint security group, which already exists.
- **How the Lambdas find it:** every Lambda (L02c, L08v) uses the config through `scripts/resolve-lambda-code-signing-config.py`. The script is read-only and finds the config that trusts the profile.
- **No signing step:** as in dev, the pipeline does not sign the ZIPs. "Warn" accepts unsigned code and logs a warning.

**Secrets referenced by name.**
- The Nextthink module no longer looks up its secret.
- It uses `arn:aws:secretsmanager:<region>:<account>:secret:<name>-??????`, so no plan or apply needs `Nextthink/Clientid/Secretkey` or `servicenow/prod` to exist yet.
- Its optional KMS condition now matches that pattern (StringLike).

**Role permissions, sized from each function's code.**
- **SNOW:** gets two permissions.
  - The AWS managed `AWSLambdaVPCAccessExecutionRole`, because it runs in the VPC.
  - `secretsmanager:GetSecretValue` on `servicenow/prod-??????` only, because its code reads that secret.
- **The other four:** nothing added.
  - **lex-yesNo and lex-QueueFlow-Callback** make no AWS calls, and already have VPC access and logs.
  - **Nextthink** isn't in the VPC and already reads its own secret.
  - **conversionOfQueueMetrics** uses GetItem and UpdateItem, which it already has on the queueInfo table. PutItem is not used, so it was not added.

## 11. Decisions A and B (branch `feauture-prod-v2`)
Branch created from `Feature_Amit_Prod_Staging_Migration` (3abd967). Amit's branch is unchanged.

**Decision A: the proxy backend is not needed in prod.** The web app and proxy files go back to their `origin/main` versions, so this PR doesn't touch them. The prod pipelines never deploy them.

| File | Change |
|---|---|
| `proxy_backend/CICD/azure-cicd.yml` | Restored (the Lambda merge had deleted it; it is the dev proxy image pipeline). |
| `proxy_backend/src/prompts/builtinPrompts.js` | Restored to `origin/main`. |
| `webapp/constants.js` | Restored to `origin/main`. |
| `webapp/utils/translationGuards.js` | Restored to `origin/main`. |

**Decision B: deploy the views, with the views Lambda created in prod.** The only blocker for the Views flow was the missing `BTSGSD-PROD-US-views` Lambda. The existing `modules-prod/views_lambda` (the code already in `src/`, unchanged) is now called from the prod-us root, so stages L11 (views) and L12a (Views flow) can deploy. Main-IB-Flow uses the Views flow as its default agent UI, so this also removes one of its blockers (it still waits for D2).

| File | Change |
|---|---|
| `environments/prod-us/prod_lambda.tf` | New `module "views_lambda"`: function `var.views_lambda_name`, prod instance looked up by alias, prod VPC subnets, the core security group looked up by name, the L02a warm-up scheduler role and code-signing config. Only the *additional* security groups are passed, because the module adds the core group itself. |
| `modules-prod/views_lambda/main.tf` | ZIP output moved from `metadata/<name>.zip` to `metadata/lambda/<name>.zip`. The pipeline only carries `metadata/lambda/` from plan to apply, so the old path would have failed at apply. No other root uses this module. |
| `pipelines/prod-us-deploy-all.yml` | `views_lambda` added to stage L02c (title updated). |
| `environments/prod-us/prod-us.auto.tfvars` | The "confirm this Lambda exists" TODO for `views_lambda_name` replaced with a note that L02c creates it. |

`prod-us-pipelines.yml` already had a `views_lambda` choice; it now has a module behind it.

**What the views Lambda creates (stage L02c, state `terraform-state/prod/us-east-1/views_lambda/terraform.tfstate`):** the function, its log group, the execution role `BTSGSD-PROD-US-views-role` with logs, VPC access and `connect:DescribeContact` on the prod instance, application signals telemetry, a warm-up schedule, and the Connect permission and instance association.

**Run-time note:** the function runs in the prod VPC and calls the Connect API. If the VPC has no route to Connect (NAT or interface endpoint), the deployment still succeeds but the Views flow can't update the contact state.

**Guard stage:** `pipelines/prod-us-deploy-all.yml` now also allows **plan** runs from `feauture-prod-v2`. Apply stays main-only: the Guard rejects apply from any other branch, and the stage conditions and the apply job's own branch check are unchanged.

**Not changed (on request, fix only if an error shows up):** approvals (`notifyUsers` empty, self-approval allowed) and an L08 hold flag for the dev phone numbers.

**Checks run here (no Terraform on this machine):** every argument of the new module block matches a module variable and every required variable is set; every referenced variable, local and data source is declared; brackets balance in both edited `.tf` files.

**Alarm email (L13):** `monitoring_alert_email_addresses = ["lokesh.kothapally@abbvie.com"]` in `prod-us.auto.tfvars`. AWS sends a subscription confirmation email that must be confirmed before alerts are delivered.

**Hold music (no custom file).** CustomerQueueFlow now plays Amazon Connect's built-in queue music instead of a custom `MOH_30SEC` prompt, so layer 12a no longer waits for a `.wav` file.
- `prod_us_inputs.tf`: new variable `customer_queue_hold_prompt_name`, default `"CustomerQueue.wav"` (a default prompt in every Connect instance).
- `prod_us_layer12_flows.tf`: `"MOH_30SEC" = var.customer_queue_hold_prompt_name` added to `customer_queue_dependency_names`, so the plan-time resolver maps the exported prompt to the built-in one.
- `prod-us.auto.tfvars`: `customer_queue_hold_prompt_name = "CustomerQueue.wav"`; `moh_30sec_prompt_s3_uri` stays null, so layer 7 creates no `MOH_30SEC` prompt.
- To use a custom track later: set `moh_30sec_prompt_s3_uri` (layer 7 then creates `MOH_30SEC`, a create) and set the prompt name to `"MOH_30SEC"`. Changing the flow is an update, so run `customer_queue_flow` through `prod-us-pipelines.yml`.
- The built-in track is longer than 30 seconds. The flow plays it with a MessageParticipant step, so callers hear the flow's next message less often than with a 30-second clip.

**D2 on.** `d2_support_agent_enabled = true` in `prod-us.auto.tfvars`. This enables:
- L04: `btsgsd_support_agent` creates `BTSGSD-PROD-US-SupportAgent` and its prompt from `metadata/prompts/btsgsd-SupportAgent-prompt.yaml`, on the assistant from L04a (D11), with no knowledge base and no gateway tools (D1 is off).
- L12c: `btsgsd-Main-IB-Flow`, with its D2-gated lookups (SupportAgent version, IT Support bot alias from L06, Views flow, queues, data tables, Lambdas).
- L13: the Main-IB-Flow alarm.
Prod phone numbers are not assigned to Main-IB-Flow by Terraform; that is a separate step in the Connect console once the flow exists.

## 12. Lambda network: security groups and VPC endpoints (branch `feauture-prod-v2`)

Prod had only the VPC: no Lambda security groups, no interface endpoints, no DynamoDB gateway endpoint. The L02c and L08v Lambda plans failed on the `BTSGSD-PROD-US-LAMBDA-core-sg` lookup. This section adds the network, the same way it was built in dev (`modules-dev-sso/lambda_core_security_group`, `modules-dev-sso/lambda_internet_security_group`, `v2v_modules/lambda_security_groups`), but the endpoints are created by Terraform (client rule) instead of by hand.

**New stage L01_Network** (first stage, after Guard; L02a now runs after it). Module `lambda_network`, state `terraform-state/prod/us-east-1/lambda_network/terraform.tfstate`. It needs only the VPC and subnets, so it can plan on the first run.

| Resource | Name | Rules / settings |
|---|---|---|
| Security group | `BTSGSD-PROD-US-LAMBDA-core-sg` | No inbound. Outbound tcp 443 to endpoint-sg, to the S3 prefix list (looked up by name) and to the DynamoDB prefix list (taken from the new gateway endpoint, so no hard-coded ID). |
| Security group | `BTSGSD-PROD-US-LAMBDA-endpoint-sg` | Inbound tcp 443 from core-sg (by SG ID). |
| Security group | `BTSGSD-PROD-US-LAMBDA-internet-sg` | No inbound. Outbound tcp 443 to 0.0.0.0/0. SNOW and Nextthink_Handoff only. |
| Interface endpoints | `BTSGSD-PROD-US-LAMBDA-endpoint-{secretsmanager,transcribe,connect,wisdom,lambda}` | Private DNS on, endpoint-a + endpoint-b, SG endpoint-sg. |
| Gateway endpoint | `BTSGSD-PROD-US-LAMBDA-endpoint-dynamodb` | On the route tables of the Lambda subnets (looked up from the subnets). |

Terraform removes the default allow-all egress rule from the groups it creates, so each group has only the rules above.

**Files**

| File | Change |
|---|---|
| `modules-prod/lambda_network/` (new) | The groups, rules and endpoints above. |
| `environments/prod-us/lambda_security_groups.tf` | `module "lambda_security_groups"` (endpoint SG only; it looked up a core SG that does not exist) replaced by `module "lambda_network"`. New variable `prod_us_endpoint_subnet_ids`. Outputs now come from `lambda_network`, plus the internet SG ID. |
| `environments/prod-us/terraform.tfvars` | Lambda subnets changed from app-a/b to **app-2-a/b** (`subnet-07189ad511aa202ef`, `subnet-0ced3918f88910781`, 10.225.198.128/25). app-a/b stay for V2V. Endpoint subnets endpoint-a/b (`subnet-0064501fa006b15e2`, `subnet-0b619676a2d650707`). |
| `environments/prod-us/prod_lambda_inputs.tf` | New lookup `data.aws_security_group.prod_lambda_internet`. |
| `environments/prod-us/prod_lambda.tf` | New `local.prod_lambda_vpc_internet` (core-sg + internet-sg). SNOW uses it instead of `prod_lambda_vpc`; Nextthink_Handoff now gets it too. |
| `modules-prod/lambda-nextthink-handoff/main.tf` | VPC support added as in the SNOW module: `lambda_vpc` variable, `dynamic "vpc_config"`, `AWSLambdaVPCAccessExecutionRole` attachment (count on `lambda_vpc`), and the role wait now also waits for that attachment. |
| `pipelines/prod-us-deploy-all.yml` | Stage `L01_Network` added; L02a `after: L01_Network`. |
| `environments/prod-us/prod_us_decisions.tf` | D8 description: not needed now (the endpoints are created with endpoint-sg); leave it false. Its module still reads the dev endpoint names. |
| `modules-prod/views_lambda/` | Comments only: the core SG comes from L01_Network. |

**Not changed**
- IAM: managed policy attachments (`AWSLambdaVPCAccessExecutionRole` etc.) stay. The team confirmed the pipeline role can now attach policies. If an apply fails with `iam:AttachRolePolicy` AccessDenied, they have to be converted to inline policies.
- `environments/prod-us-lambda-core` and the `prod_lambda_core_security_group` choice in `prod-pipelines.yml` (from main) also create `BTSGSD-PROD-US-LAMBDA-core-sg`. Do not run them: after L01_Network the name exists and that create fails.
- `modules-prod/lambda_security_groups` is no longer called by any root; left in place.

**Run-time notes**
- Which AWS services each Lambda calls (from the code): SNOW and Nextthink: Secrets Manager plus the internet. Views, CTR export, CTR survey: Connect. CTR consolidation: S3. Voicemail: S3, Transcribe, Connect, Lambda and Secrets Manager. The voicemail Packager can also call Bedrock and SES v2, but only with `do_genai_summary = "true"` or email delivery; the defaults are `"false"` and `guided_task` (`modules-prod/voicemail/variables.tf:101,105`), so no endpoint is added for them.
- Whether X-Ray or Application Signals need an `xray` endpoint: not verified.
- SNOW and Nextthink reach the internet through 0/0 -> TGW -> central firewall. A firewall request is still needed: source 10.225.198.128/25 (app-2-a/b), destination the prod ServiceNow instance and `abbvie-login.eu.nexthink.cloud`, `abbvie.api.eu.nexthink.cloud`, tcp 443.
- Only one private-DNS endpoint per service can exist in the VPC. V2V must reuse these endpoints (add its SG to endpoint-sg inbound), not create its own.
- Any new Lambda security group must be added to endpoint-sg inbound, or calls to the endpoints time out.
- The DynamoDB gateway endpoint adds a route to the app-2-a/b route tables (VPC team's tables). The pipeline role needs rights to create it there.

## 13. Connect instance storage: call recordings bucket (branch `feauture-prod-v2`)

Prod had no S3 bucket mapped to the Connect instance. The voicemail plan (L08v) failed on the placeholder `TODO-prod-connect-call-recordings-bucket`.

**New module `connect_recordings_storage`, stage L02a** (state `terraform-state/prod/us-east-1/connect_recordings_storage/terraform.tfstate`). The instance is found by its ID from `data.aws_connect_instance.prod` (alias `btsgsd-prod-us-east-1`).

| Resource | Name / setting |
|---|---|
| S3 bucket | `btsgsd-prod-us-connect-recordings-f7xmf89z` |
| KMS key + alias | `alias/btsgsd-prod-us-connect-recordings-f7xmf89z`, rotation every 365 days, 30-day deletion window. Key policy: account root (IAM control) and the instance's service-linked role (encrypt/decrypt). |
| Access-log bucket | `btsgsd-prod-us-connect-recordings-logs-f7xmf89z` (SSE-S3; S3 server access logging does not support SSE-KMS targets). Only `logging.s3.amazonaws.com` may write, only for the recordings bucket and this account. Logs expire after 365 days. |
| Instance storage configs | `CALL_RECORDINGS` -> `connect/btsgsd-prod-us-east-1/CallRecordings`, `CHAT_TRANSCRIPTS` -> `.../ChatTranscripts`, `SCHEDULED_REPORTS` -> `.../Reports` (console defaults), S3 with KMS encryption using the key above. |

Security settings on both buckets: Block Public Access (all four), ACLs disabled (`BucketOwnerEnforced`), versioning on, bucket policy denies non-TLS requests (recordings bucket also denies TLS < 1.2), `prevent_destroy`, `force_destroy = false`, no Object Lock. Recordings bucket: default SSE-KMS with S3 Bucket Key, old versions expire after 90 days, incomplete uploads are aborted after 7 days, server access logging on. Current recordings are NOT expired: set `recording_retention_days` once the retention period is agreed.

**Other changes**
- `environments/prod-us/prod_us_lookups.tf`: names `recordings_bucket`, `recordings_logs_bucket`.
- `environments/prod-us/prod_us_layer02_foundation.tf`: `module "connect_recordings_storage"`.
- `pipelines/prod-us-deploy-all.yml`: `connect_recordings_storage` added to L02a.
- `prod-us.auto.tfvars`: `prod_lambda.voicemail.connect_recordings_bucket = "btsgsd-prod-us-connect-recordings-f7xmf89z"` (was the TODO placeholder).
- `modules-prod/voicemail`: new optional variable `connect_recordings_kms_key_arn`; when set, the role gets `kms:Decrypt` on that key (RecordingProcessor reads the KMS-encrypted recordings). `prod_lambda.tf` passes it from `data.aws_kms_alias.prod_lambda_recordings` (`prod_lambda_inputs.tf`).

**Notes**
- Connect allows one storage config per type: if someone adds call recordings / chat transcripts / reports storage in the console first, this create fails.
- Bucket names are global. If either name is already taken in another account, the apply fails; change it in `local.names`.
- The pipeline role needs to associate storage with the instance (`connect:AssociateInstanceStorageConfig`, plus the S3/KMS/IAM permissions Connect checks, such as `kms:CreateGrant` and `iam:PutRolePolicy` on the Connect service-linked role). Exact list not verified.

## 14. L06 fix and Hindi removed (after the first apply run)

The first apply run (L01-L05b applied) stopped at the L06 plan: `lex_yesno_bot` and `lex_customer_queue_flow_bot` failed with `Error: no change found for terraform_data.french_locale`. `aws_lexv2models_bot_version.alias_text_logs` had `replace_triggered_by = [..., terraform_data.french_locale]`, and `french_locale` has count 0 when the bot has no `fr_CA` locale (none of the prod bots do). Terraform fails on a `replace_triggered_by` reference with no instances.

| File | Change |
|---|---|
| `modules-prod/lex_bot/fr_ca.tf` | New `terraform_data.french_locale_trigger` (always one instance), `input = try(terraform_data.french_locale[0].id, "no-fr_CA")`. |
| `modules-prod/lex_bot/alias.tf` | `replace_triggered_by` now uses `terraform_data.french_locale_trigger`. A French locale change still rebuilds the alias bot version; without `fr_CA` nothing is triggered. `depends_on` keeps `terraform_data.french_locale`. |
| `environments/prod-us/prod_us_layer06_lex.tf` | IT Support bot `locale_ids` = `["en_US", "pt_BR", "es_419"]` (Hindi `hi_IN` removed, per PR review). The module default in `lex_bot/variables.tf` still lists `hi_IN`; prod sets its own list. |

Each of the three L06 bots now creates one more resource (the trigger). L01-L05b are already applied and plan as no changes, so the next apply run continues at L06.

## 15. Drift override in deploy-all (`allowUpdateModules`)

After L01-L05b were applied, the SNOW Lambda was changed by hand in the console. The next run's create-only check failed (`update module.BTSGSD-PROD-US-SNOW[0].aws_lambda_function.snow`).

`pipelines/prod-us-deploy-all.yml` has a new queue-time parameter **`allowUpdateModules`** (default `none`): a comma-separated list of module names as in the layers list. For the listed modules, the create-only check also accepts **in-place updates**, so the run puts them back to the code. Deletes and replacements still fail the check, and modules not in the list are unchanged. Updated modules show as "ok: N to create, M to update" in Layer results, with a warning that lists each updated resource. The layer approval and apply steps are unchanged.

Use it only for a module whose plan shows exactly the drift you expect. Clear it (`none`) for normal runs.

## 16. Second round of decisions: D1, D3, D6 (phone quick connects), D7, D9; Lambda log retention 30 days

Apply run 5961214 (main) finished: 17 apply jobs, all "Apply complete", 0 changed / 0 destroyed. Every earlier layer planned "no changes".

**Flags turned on** (`prod-us.auto.tfvars`):

| Flag | Creates | Stage |
|---|---|---|
| D1 `d1_agentcore_gateway_enabled` | AgentCore gateway stack `BTSGSD-PROD-US-AgentCore-DefaultGateway` (role, gateway, 3 targets), Connect MCP integration stack, SupportAgent MCP access (`terraform_data`), gateway alarms (L13) | L10a, L10b, L13 |
| D3 `d3_latam_vm_routing_profiles_enabled` | Routing profiles `BTSGSD-PROD-LATAM-AGENT-RP`, `BTSGSD-PROD-VM-AGENT-RP` | L07 |
| D6 `d6_quick_connects_enabled` | 6 phone quick connects (below) | L07 |
| D7 `d7_outbound_whisper_flow_enabled` | Flow `BTSGSD-PROD-US-OutboundWhisperFlow` | L12a |
| D9 `d9_snow_nextthink_live` | SNOW and Nextthink_Handoff alarms (firewall now open) | L13 |

`connect_instance_url = "https://btsgsd-prod-us-east-1.my.connect.aws"` (D1 needs it; same `.my.connect.aws` format as dev).

**Quick connects (D6), rewritten.** The dev per-person USER quick connects (Mahendra Kumar, Smita Kulkarni, Govind Khandelwal) are removed, as asked in the PR review. They were never created (D6 was off), so there is nothing in state. They are replaced by PHONE_NUMBER quick connects from `quick_connect_phone_numbers` (name => E.164 number), attached to `BTSGSD-PROD-US-MAIN-QUEUE` and `BTSGSD-PROD-LATAM-MAIN-QUEUE`:

| Name | Number |
|---|---|
| BTSGSD-PROD-US-Field Help Desk | +18003446776 |
| BTSGSD-PROD-US-Global Service Desk | +18002524415 |
| BTSGSD-PROD-US-ICC | +18479372500 |
| BTSGSD-PROD-US-West Service Desk US Primary | +18335022422 |
| BTSGSD-PROD-US-West Service Desk US Secondary | +18004826868 |
| BTSGSD-PROD-US-West Service Desk International | +16105943400 |

Files: `modules-prod/connect-resources/quick_connects.tf` (rewritten), `queues.tf` (both main queues use `local.main_queue_quick_connect_ids`), `variables.tf` (`phone_quick_connects` with E.164 validation; flow ID and the three username variables removed), `outputs.tf`; root `prod_us_layer07_connect_config.tf` (flow lookup and usernames removed), `prod_us_inputs.tf` (`quick_connect_phone_numbers` replaces `quick_connect_flow_name` and `quick_connect_usernames`), `prod_us_decisions.tf` (D6 description).

**Lambda log groups: 30-day retention** in every Lambda module (was 14 or 90; `silence_guard-prod` had no retention): lex-QueueFlow-Callback, lex-yesNo, conversionOfQueueMetrics, UpdateSessionAttributes, ctr-consolidation, Nextthink_Handoff, ServiceNow_Interaction, silence_guard (literal 30); SNOW, ctr-export, ctr-survey, views, voicemail (`log_retention_days` default 30). Logs older than 30 days are deleted by CloudWatch once applied.

**Updates in this run.** These modules change existing resources, so run deploy-all with `allowUpdateModules`:
- Log retention: `BTSGSD-PROD-US-SNOW`, `silence_guard-prod`, `BTSGSD-PROD-US-ServiceNow_Interaction`, `lex_yesno`, `BTSGSD-PROD-US-UpdateSessionAttributes`, `conversion_of_queue_metrics`, `BTSGSD-PROD-US-Nextthink_Handoff`, `lex_queueflow_callback`, `lambda-ctr-survey`, `lambda-connect-daily-ctr-export`, `lambda-connect-daily-ctr-consolidation`, `views_lambda`, `voicemail`.
- Quick connects on the queues: `connect_resources` (US-MAIN and LATAM-MAIN `quick_connect_ids`).

**Still second passes:** D1 `agentcore_gateway_id_audience` (gateway ID from the first gateway apply; updates `agentcore_gateway`) and `support_agent_gateway_tools_enabled = true` (updates `btsgsd_support_agent`). D7 `queue_outbound_whisper_flow_name` (updates `connect_resources`; layer 7 runs before the flow exists).

## 17. Fixes from plan run 5962231

**L04 gateway lookup.** With D1 on, `btsgsd_support_agent` failed to plan with `no matching CloudFormation Stack found`. `module.support_agent_tools` (count 0) referenced the shared `data.aws_cloudformation_stack.gateway`, and Terraform still read it for the target. L04 runs before L10a creates the stack, so in apply mode this stopped every later stage, L10a included. L04 now has its own lookup, `data.aws_cloudformation_stack.gateway_for_agent_tools`, read only when `support_agent_gateway_tools_enabled` is also true (the second pass, after the gateway exists). L10b and L13 still use the shared lookup. They fail in plan mode until the gateway exists, but in apply mode they run after L10a.

**Lex perpetual diffs.** Every intent in `lex_yesno_bot` and `lex_customer_queue_flow_bot` (en_US, pt_BR, es_419) planned an update to remove `initial_response_setting` and `fulfillment_code_hook.post_fulfillment_status_specification`. Lex fills these in with defaults and the code does not set them. All six `aws_lexv2models_intent` resources in `modules-prod/lex_bot` now have `ignore_changes` on those two blocks. The `awscc_lex_resource_policy` diff was only the order of the actions; `alias.tf` now lists them sorted, as AWS returns them.

**Customer number data table.** The curly apostrophes in `metadata/data-tables/customer_number.csv` were deployed as `?` (the live value is "Sorry, I didn?t get that. Let?s try again."). They are now plain `'`. This is an update to `prod_connect_data_tables` that puts the right text in the live table.

**Updates in the next run.** Add `prod_connect_data_tables` to `allowUpdateModules`, together with the section 16 list. The Lex bots should plan with no changes; leave them out.

**`allowUpdateModules = all`.** deploy-all now also accepts `all` (any case) to allow in-place updates for every module. Deletes and replacements are still blocked, each update is still flagged as a warning, and the default is still `none`.

**`layersToRun`.** deploy-all has a new queue-time parameter, `layersToRun`. It is `all` (the default) or a comma-separated list of stage names, for example `L10a_AI_Gateway,L10b_AI_Tools`. Layers that are not listed stay in the stage chain but run a single agentless no-op job (no plan, approval or apply), so the listed layers still run in order and apply mode still stops at the first failure. The Guard stage fails on an unknown name. Layers you skip must already be applied.

## 18. Fixes from apply run 5962766 (D1 MCP tool access)

Run 5962766 applied L10a (gateway `btsgsd-prod-us-gateway-quick-start-g08mduk4l6`), L10b `connect_Integrations`, L07 quick connects and routing profiles, the data table text and the 30-day log retention. `btsgsd_support_agent_tools_access` failed: Connect's `UpdateSecurityProfile` rejected the gateway namespace or tool as "not valid". Re-running the failed job then hit "Saved plan is stale", which is expected because the first attempt had changed the state. L11, L12 and L13 were skipped (strict apply).

- **Gateway audience (D1 second pass).** `agentcore_gateway_id_audience = "btsgsd-prod-us-gateway-quick-start-g08mduk4l6"` in `prod-us.auto.tfvars`. The gateway now also accepts tokens for its own ID, and the gateway role trust `aws:SourceArn` is narrowed from the name wildcard to this gateway. This is an in-place update of `agentcore_gateway`.
- **L10c.** `btsgsd_support_agent_tools_access` moved to its own stage, `L10c_AI_Tool_Access`, after L10b. In one stage it applied in parallel with `connect_Integrations`, which registers the gateway with Connect. L11 now follows L10c.
- **Re-running scripts.** For allow-listed modules, the create-only check now also allows replacing a `terraform_data` resource (re-running its script; no module has a destroy-time provisioner). This is needed because the failed grant left `terraform_data.admin_mcp_access` tainted. Every other delete or replacement still fails. Re-runs are shown as warnings and in the result ("N script re-run").

**Next (D1 last pass), after L10c succeeds:** `support_agent_gateway_tools_enabled = true` (update of L04 `btsgsd_support_agent`). It publishes a new agent version, so L10c re-runs the grant for that version.

## 19. AI agent tools, routing profiles, outbound caller ID, log levels, hold music, updated Lambda code and prompt

1. **Gateway tools on the SupportAgent (D1 last pass).** `support_agent_gateway_tools_enabled = true`. The agent-facing tool names are now `userlookup`, `interaction` and `nexthink`, the exact names the updated prompt calls ("Registered tools only: ... Exact names only"). L04 updates the agent and publishes a new agent version, L10c re-runs the Admin grant for that version, and L12c points Main-IB-Flow at it.
2. **Routing profiles.** `BTSGSD-PROD-US-AGENT-RP` now has US-MAIN-QUEUE and US-OUT-QUEUE (voice). It keeps its US-VM-QUEUE task queue and the US-MAIN manual assignment. `BTSGSD-PROD-LATAM-AGENT-RP` now has LATAM-MAIN-QUEUE and LATAM-OUT-QUEUE (voice).
3. **Quick connects** on US-MAIN and LATAM-MAIN were already applied in run 5962766; no change.
4. **OUT queues.** The outbound whisper flow `BTSGSD-PROD-US-OutboundWhisperFlow` and outbound caller ID +12124170272 are set on US-OUT-QUEUE and LATAM-OUT-QUEUE only; the main and VM queues get no outbound config. The number is resolved to its Connect UUID at plan time (`outbound_caller_id_phone_number`, `scripts/resolve-connect-phone-number.py`, the same script dev uses). The plan fails if the number is not claimed by the prod instance.
5. **Log level INFO** for lex-yesNo, lex-QueueFlow-Callback and conversionOfQueueMetrics (was DEBUG).
6. **Hold music.** Layer 7 creates the `MOH_30SEC` prompt from `s3://btsgsd-prod-us-connect-recordings-logs-f7xmf89z/connect-Prompts/MOH_30SEC.wav`, and CustomerQueueFlow plays it instead of `CustomerQueue.wav`. That is the access-logs bucket, whose lifecycle rule expires every object after 365 days.
7. **Updated code from dev** (the user's "Updated Lambda functions" folder):
   - SNOW: LOG_LEVEL handling, ServiceNow error-body warning log, UPI mismatch check. The dev defaults `abbvienowstage` and `servicenow/stage-dev` are kept as the prod `abbvienow` and `servicenow/prod`.
   - ServiceNow_Interaction: LOG_LEVEL handling. The dev default `abbvienowdev` is kept as `abbvienow`.
   - silence_guard: v14, with intent lists split per tool and aligned to the updated prompt.
   - Views (`BTSGSD-PROD-US-views`): ring-matching logic with retries and a time budget. Its role now also allows `connect:GetCurrentUserData`.
   - UpdateSessionAttributes: refactor; same behaviour for Connect events.
   - Nextthink_Handoff: the dev code is identical to the repo; no change.
   - Warmup wrappers: the dev copies differ only in formatting; the repo wrappers are kept.
   - SupportAgent: the prompt (only the "Registered tools only" line changed) and the Complete and Escalate tool instructions and input schemas, taken from the dev agent export. The export's guardrail `btsgsd-prod-us-guardrails` (prompt attacks: Medium) is not created by this code.

**Pipeline.** For allow-listed modules, the create-only check now also allows replacing `awscc_wisdom_ai_prompt_version` and `awscc_wisdom_ai_agent_version`, which publishes a new version. The old version is deleted after the new one is created.

**Fix from plan run 5964256 (AI versions).** The plan updated the prompt and the agent but published no new versions. The provider keeps `modified_time_seconds` at its old value during plan, so the version resources saw no change. The agent would have kept prompt version 1, and Main-IB-Flow agent version 1 (no gateway tools). `awscc_wisdom_ai_prompt_version.support` and `awscc_wisdom_ai_agent_version.support` now use `replace_triggered_by` on their prompt or agent and no longer send `modified_time_seconds`, so one apply publishes both new versions. `customer_queue_flow` failing on the missing `MOH_30SEC` prompt is expected in a plan-only run, because L07 creates it.

## 20. French (fr_CA) on the three Lex bots; updated Views flow, Customer Information view and Main-IB-Flow

1. **French on the Lex bots (layer 6).** `fr_CA` is added to `locale_ids` of yesNo, customerQueueFlowBot and IT-Support_Agent, as in dev (`environments/dev-sso-env/main.tf`). No module changes were needed:
   - yesNo and customerQueueFlowBot: `terraform_data.french_locale` (`fr_ca.tf`, `configure_french_locale.py`) adds the French intents (repeat, yes/no/DTMF or virtualQueue/voicemail, the same utterances as dev) and builds the locale. The alias snapshot `aws_lexv2models_bot_version.alias_text_logs` is republished with fr_CA, and the alias is updated to it with fr_CA enabled. `yesno_version_1` and the customer queue version are not touched.
   - IT-Support_Agent: `configure_it_support.py` already handles fr_CA (AmazonQinConnect intent with the Q in Connect response message, fallback intent), then builds and publishes the alias with every locale.
2. **Pipeline.** For allow-listed modules, the create-only check now also allows replacing `aws_lexv2models_bot_version.alias_text_logs` (create before destroy: the alias moves to the new version, then the old version is deleted). Other Lex versions still fail the check.
3. **Views flow** (`modules-prod/abbvie_views/assets/abbvie_views.json`) from the dev export `AbbVie_Views`. The dev Lambda and view ARNs are replaced with the module placeholders, and the console names with the prod names. New in the flow: it keeps the agent's `viewerId` between polls and passes it to the views Lambda, and stops on the Lambda's `other_agent` state. It passes `Dialed_Number` (was `DialedNumber`) to Customer Information.
4. **Customer Information view** (`environments/prod-us/metadata/views/customer_information.json`): `$.DialedNumber` is now `$.Dialed_Number`, matching the dev view schema and the Views flow. Customer Details already matched the dev schema (the same 12 fields). Amazon Connect builds a view's input schema from its template, so the schema files are not stored separately.
5. **Main-IB-Flow** (`modules-prod/btsgsd-Main-IB-Flow`) from the prod console export, with the manual prod changes: Intent check before the survey, preferred-language attributes, prompts read through flow attributes from the PROMPT-DATATABLE, the agent-connected flag and Field Help Desk number +18003446776.
   - The console re-save changed most action identifiers, which the module used to patch the resource IDs. The asset now carries `${...}` placeholders for every account-specific ID (queues, flows, Lambdas, data tables, assistant, agent version, IT Support alias), and `main.tf` fills them with `templatefile`. A new export only needs its IDs swapped for the same placeholders.
   - The precondition now checks that every account and Connect instance ID in the rendered flow is the target instance's.
   - The export's IT Support Lex step pointed at the **dev** bot (`btsgsd-IT-Support_Agent-dev`, account 518902362956). It is now the prod IT Support alias.
   - The export used the SupportAgent `$LATEST`. The module keeps a published version (the variable requires a numbered version), so the apply moves the flow to the latest published version.

## 21. Reporting Lambdas aligned with dev; queueInfo customer managed key; reporting bucket Bucket Key and folders

1. **queueInfo KMS key (layer 2a).** With `queue_info_kms_key_alias = null` the `dynamodb` module now creates a customer managed key (`alias/btsgsd-prod-us-queueinfo`, rotation on) and encrypts the table with it. It was the AWS-owned key. Changing the key is an in-place table update. Setting an existing alias uses that key instead. conversionOfQueueMetrics, the only Lambda using the table, may now use KMS keys in the account through DynamoDB only (`kms:ViaService` condition).
2. **Reporting bucket (layer 2a).** S3 Bucket Key is enabled for the default KMS encryption (new objects only). The folder objects `connect/`, `consolidated/` and `daily/` are created. The `data-tables/` object is kept: it is the prompt data table's CloudFormation template (about 58 KB, over CloudFormation's 51,200-byte inline limit), which layer 8 uploads there.
3. **BTSGSD-PROD-US-CTR-Survey.** `S3_KMS_KEY_ARN` removed (the code never reads it). The role loses the inline `BTSGSD-PROD-US-ctr-survey-lambda-access` and `AWSXRayDaemonWriteAccess`, and gets `AWSLambdaTracerAccessExecutionRole-BTSGSD-PROD-US-CTR-Survey` (`xray:PutTraceSegments`, `xray:PutTelemetryRecords`), as on the dev role.
4. **BTSGSD-PROD-US-connect-daily-ctr-export.** `AWS_LAMBDA_EXEC_WRAPPER` removed, so the ADOT layer no longer instruments the function (no Application Signals data from it). The role loses the inline `BTSGSD-PROD-US-daily-ctr-export-lambda-access` and `AWSXRayDaemonWriteAccess`.
   - Both roles keep everything the code needs: logs through `AWSLambdaVPCAccessExecutionRole`, and Connect, S3 and the reporting KMS key through `BTSGSD-PROD-US-ctr-reporting-policy` (module `iam-ctr`, stage L02b).
5. **BTSGSD-PROD-US-connect-daily-ctr-consolidation.** Its inline policy gains the two dev log statements: `logs:CreateLogGroup` on `arn:aws:logs:us-east-1:<account>:*`, and `logs:CreateLogStream` and `logs:PutLogEvents` on `arn:aws:logs:*:*:log-group:/aws/application-signals/data:*`.
6. **Pipeline.** For allow-listed modules, the create-only check now also allows deleting `aws_iam_role_policy` and `aws_iam_role_policy_attachment` (removing an inline policy or detaching a policy). They are listed as a warning in the plan.

## 22. Customer Details and Customer Information views: dev templates

Both view templates (`environments/prod-us/metadata/views/`) are now the dev templates (`aws connect describe-view ... --query View.Content.Template`, dev views 389249f1 and 1af1e3df). They hold no account-specific values, so they are used unchanged. Amazon Connect builds each view's input schema from its template, so prod now gets the dev schema. Differences from the earlier prod templates:
- Customer Details opens the ServiceNow ScreenPopURL automatically (hidden link, `AutoOpen: true`). It was a visible "Open ServiceNow" link with `AutoOpen: false`.
- Both views use the dev layout: a "Customer Information" section with the 10 caller fields, and a "Call Summary" box. They have no Close button. The views keep the `Close` action (module `connect_views`); the Views flow does not branch on it.

## 23. Reporting bucket sub-folders, CloudWatch dashboard, PROMPT-DATATABLE from dev, LOG_LEVEL INFO

1. **Reporting bucket folders (layer 2a).** Also `connect/daily-interactions/`, `daily/acd/` and `daily/survey/`, each with `EMEA/`, `JAPAC/` and `NORAM/` (15 folder objects in all).
2. **Dashboard `BTSGSD-PROD-US-Dashboard` (layer 13)** from the dev dashboard JSON (103 widgets). The template is `modules-prod/monitoring/assets/dashboard.json.tftpl`.
   - The prod Connect instance and AgentCore gateway are filled in at plan time.
   - Flow and queue graphs use the prod names. Lines for out-of-scope dev flows and queues are dropped (btsgsd-VoicemailFlow, the HR, placeholder and Fieldforce flows, "BTSGSD-DEV SSO-US-MAIN-QUEUE" and the dev primary queue), the same ones layer 13 does not alarm on.
   - The 72 Lambda graphs show the prod alarms (`ALARM-<priority>-Lambda-<label>-<metric>-prod`), and the titles use the prod function names. A precondition fails the plan if the dashboard names an alarm the module does not create.
   - `BTSGSD-PROD-US-views` is added to the Lambda alarms (label `BTSGSD-Abbvie-views-prod`): 4 new alarms, as in dev.
3. **BTSGSD-PROD-US-PROMPT-DATATABLE (layer 8)** from the dev export `BTSGSD-Survey-DataTable_20261209_171751.csv`: same 49 columns, now 6 languages (en-US, es-ES, es-MX, fr_CA, pt-BR, pt-PT). en-US, es-MX and pt-BR also have updated text.
   - The export's empty row is dropped.
   - Record logical IDs now drop `_` as well as `-` (`fr_CA` gives `RecordfrCA`; the existing IDs are unchanged).
   - Two more SSML break forms are normalised to `<break time="0.2s"/>`: `‘0.2s’`, and `'0,2 s'` (decimal comma, not a valid SSML time).
   - The template object is replaced (its key is its hash), so the pipeline's create-only check now allows replacing `aws_s3_object.template`.
4. **LOG_LEVEL = INFO** on views, silence_guard, ServiceNow_Interaction, SNOW and Nextthink_Handoff. UpdateSessionAttributes already had it. The code default was already INFO, so behaviour does not change.

## 24. Report schedules fixed, 30-day retention, CustomerNumberDataTable, alert DL

1. **CTR report schedules (layer 2c).** The survey, export and consolidation Lambdas failed every scheduled run with `Invalid isoformat string: '<aws.scheduler.scheduled-time>'`, so no CSV was written.
   - Cause: `jsonencode` escapes `<` and `>` as `\u003c` and `\u003e`. EventBridge Scheduler only replaces the literal `<aws.scheduler.scheduled-time>`, so the placeholder reached the Lambda unchanged.
   - Fix: the schedule inputs undo the escaping. This is an in-place update of the 3 schedules.
2. **Lex log groups (layer 2a).** `/aws/lex/BTSGSD-PROD-US-yesNo` and `/aws/lex/BTSGSD-PROD-US-customerQueueFlowBot` keep logs for 30 days (they had no retention).
3. **Recordings storage (layer 2a).**
   - `btsgsd-prod-us-connect-recordings-f7xmf89z`: old (noncurrent) versions expire after 30 days instead of 90. Current recordings are kept.
   - `btsgsd-prod-us-connect-recordings-logs-f7xmf89z`: objects under `access-logs/` expire after 30 days instead of 365. Other files (`connect-Prompts/`) no longer expire. Old versions still expire after 30 days.
   - The logs bucket stays SSE-S3: S3 server access log delivery does not support default SSE-KMS on the target bucket.
4. **BTSGSD-PROD-US-CustomerNumberDataTable (layer 8)** from `BTSGSD-PROD-US-CustomerNumberDataTable.csv`: 21 numbers and 12 columns.
   - New columns `fieldforce_helpdeskdesk`, `medcom_contact` and `veeva_contact`; `error_message` and `welcome_prompt` are removed.
   - The 2 previous numbers (+18335162999, +18447706127) are no longer in the table.
   - The leading `'` is now also stripped from the new phone columns.
5. **Main-IB-Flow (layer 12c).**
   - `Load lang config` reads BTSGSD-PROD-US-CustomerNumberDataTable, the table the prod flow uses. Terraform had mapped it to BTS-GSD-CustomerNumber.
   - The query no longer asks for `error_message` and `welcome_prompt`.
6. **Alarm topic BTSGSD-PROD-US-alerts (layer 13).** `GSDAWSConnectopsteam@abbvie.com` is subscribed. The DL has to confirm the AWS subscription email.
7. **Instance settings (layer 7, `modules-prod/connect-resources/instance_attributes.tf`).** "Enable Enhanced Monitoring for Chat" (`ENHANCED_CHAT_MONITORING`) and "Enable Multi-Party Chats" (`MULTI_PARTY_CHAT_CONFERENCE`) are switched on with `aws connect update-instance-attribute`, because `aws_connect_instance` has no argument for them. Removing them from the file does not switch them off.
   - Lex Bot Management, Bot Analytics/Transcripts/AI Agent Traces and Automated Interaction Logs have no API attribute (AWS CLI 2.43.4 model), so they are set in the console.
8. **CustomerNumberDataTable stack replaced (layer 8).** The first apply failed: two CloudFormation-owned columns had been renamed in the console (`error_message` to `medcom_contact`, `welcome_prompt` to `veeva_contact`), so creating those names returned 409. A console delete of the stack then failed (the SSO role lacks `connect:DeleteDataTableAttribute`) and left it `DELETE_FAILED`, which CloudFormation can only delete.
   - The stack is now named `BTSGSD-PROD-US-CustomerNumberDataTable-v2`; the data table keeps its name. The rename makes Terraform delete the old stack (with the pipeline role) and then create the new one, so the table gets a new ID.
   - Main-IB-Flow looks the table up through the new stack name; layer 12c must run after layer 8 to pick up the new ID.
   - The create-only check allows replacing this one stack (`module.prod_connect_data_tables["customer_number"]`).
   - Fix to that rule: the first version compared `module_address` with `module.prod_connect_data_tables` and `index` with `customer_number`, which never matches. In the plan JSON the for_each key is part of `module_address` (`module.prod_connect_data_tables["customer_number"]`), and `index` is the stack's own index (none). The rule now matches a `module_address` that starts with `module.prod_connect_data_tables[` and contains `customer_number`, so the `blocker` stack is still blocked.

## 25. Spanish (Spain) and Portuguese (Portugal) on the Lex bots, reporting bucket retention, AI agent logs

1. **Lex `es_ES` and `pt_PT` (layer 6)** on all 3 bots, from the team's request (`lexbot.zip`, whose Terraform targets the dev account and was not used as is).
   - **yesNo and customerQueueFlowBot:**
     - The French script path (`fr_ca.tf`, `configure_french_locale.py`) now handles any locale in `terraform_data.script_locale` (fr_CA, es_ES, pt_PT).
     - Each new locale gets the en_US intents with the sheet's utterances: repeat/yes/no/dtmf, or repeat/virtualQueue/voicemail.
     - Dialog and fulfillment code hooks are on, as are the FallbackIntent hooks. Each locale is built, then the alias version is republished with all 6 locales.
     - A `moved` block keeps the existing French resource, so fr_CA is not re-run.
   - **IT-Support_Agent:** `configure_it_support.py` gives es_ES and pt_PT the fr_CA treatment:
     - the Q in Connect intent returns the Q response;
     - voicemail, virtualQueue and repeat are removed;
     - a new version is published and the alias updated.
     The script stops before changing anything if Q in Connect is not available for a locale.
   - **Alias conversation logs** stay off: the bots are child-directed (COPPA), and the module only sets text logs when they are not.
2. **Reporting bucket retention (layer 2a).** Old (noncurrent) versions of `btsgsd-prod-us-connect-reporting-bucket` expire after 30 days; incomplete uploads are aborted after 7 days; current files are kept.
3. **AI agent logs (layer 4).** CloudWatch Logs delivery from the Q in Connect assistant (log type `EVENT_LOGS`) to `/aws/connect/BTSGSD-PROD-US-ai-agent-logs` (`modules-prod/connect_ai_agent/log_delivery.tf`). Before this the group existed but stayed empty.
4. **Recordings logs bucket** stays SSE-S3 (decision of 2026-12-10). S3 server access log delivery does not support default SSE-KMS on the target bucket.
5. **To deploy.** Stages `L02a_Foundation`, `L04_AI_Agent` and `L06_Lex`, with `allowUpdateModules=all` (the Lex aliases are updated).
   - Expected L06 plan, yesNo and customerQueueFlowBot (each):
     - es_ES and pt_PT locales and `terraform_data.script_locale` are created;
     - `terraform_data.french_locale[0]` moves to `terraform_data.script_locale["fr_CA"]` with no change;
     - `french_locale_trigger` is updated, `alias_text_logs` is replaced, and the alias is updated.
     - **Stop** if `script_locale["fr_CA"]` is replaced: the `moved` block did not match, and fr_CA would be configured again.
   - Expected L06 plan, IT-Support_Agent: 2 locales created, and `terraform_data.it_support_configuration` replaced (the script runs again for all 6 locales).
   - Expected L04 and L02a plans: creates only (3 log delivery resources; 1 bucket lifecycle rule).
   - Not verified:
     - log type `EVENT_LOGS` for the assistant;
     - the pipeline role permissions listed in `log_delivery.tf`;
     - whether `AMAZON.QInConnectIntent` is available for es_ES and pt_PT in us-east-1. If it isn't, the IT Support script fails the L06 apply before it changes that bot.
   - No row in `customer_number.csv` uses `es-ES` or `pt-PT` yet, so a caller only reaches these locales if a flow sets them.

## 26. Console changes of 2026-12-10 copied into Terraform (flows, data tables, whisper, silence_guard, Lex logs)

Source: the team's prod console exports (`Updateflows&lambda.zip`).

1. **CustomerQueueFlow (layer 12a).** `modules-prod/customer_queue_flow/assets/BTSGSD_Abbvie_CustomerQueueFlow.json` is now the prod export (it was a dev export).
   - Flow change: the two Lex steps pass `Global_r_2` from `LanguageCheck.Global_r_2`; it was wrongly `Global_r_1`. Everything else is the same flow with prod IDs.
   - Placeholders: `__QUEUE_METRICS_LAMBDA_ARN__` and `__SURVEY_DATA_TABLE_ID__` are filled by the module. `__LATAM_OUT_QUEUE__` and `__US_OUT_QUEUE__` are mapped to the OUT queues by name (`customer_queue_dependency_names`, whose keys are now the prod names in the export).
   - The prompt, flow module and Lex aliases keep the exported prod IDs; the plan-time resolver looks them up again by name, as before.
   - The module's leftover-ID check now rejects any other account or Connect instance. It used to reject every instance and bot ID found in the export, which would fail on a prod export.
2. **Main-IB-Flow (layer 12c).** The asset is the new prod export. Its 23 account-specific values use the same 15 placeholders as before, so `main.tf` is unchanged. Changes made in the console:
   - "Load lang config" also queries `fieldforce_helpdesk`, `medcom_contact` and `veeva_contact`. `fieldforce_helpdesk` is saved as a contact attribute.
   - The FieldForce transfer dials `$.DataTables.fieldforce_helpdesk` (was the fixed number +18003446776).
   - The prompt-table query adds `Medcom_Transfer` and `Veeva_transfer`; the Medcom and Veeva transfer messages now play them (they were fixed Spanish texts).
   - The language check also accepts `pt-PT` and `es-ES`.
   - A failed data-table lookup (language, prompts, blocker) now plays "Global Error Message" and disconnects. It used to continue in English, with recording on.
   - The re-created actions (Lex input, assistant session, set voice) have the same settings.
3. **BTSGSD-PROD-US-PROMPT-DATATABLE (layer 8)** from `BTSGSD-PROD-US-PROMPT-DATATABLE_20261210_170400.csv`.
   - Columns `Medcom_Transfer` and `Veeva_transfer` added (51 columns). They have the same Spanish text in all 6 rows.
   - The French row key is `fr-CA` (was `fr_CA`); its record ID stays `RecordfrCA`.
   - Every other cell matches the earlier CSV once the module's SSML clean-up is applied.
   - `config.json` `expected_columns` = 51; the prompt precondition expects `fr-CA`.
4. **BTSGSD-PROD-US-CustomerNumberDataTable (layer 8).** Column `fieldforce_helpdeskdesk` is renamed `fieldforce_helpdesk`, the console name that Main-IB-Flow reads. All 21 rows match the console export.
5. **Default agent whisper (layer 7, `modules-prod/connect-resources/default_flows.tf`).** This default flow can't be created or deleted, so it isn't an `aws_connect_contact_flow`.
   - A `terraform_data` sets its content from `assets/default_agent_whisper.json` with `aws connect update-contact-flow-content`, as `instance_attributes.tf` does.
   - The content is the console version: it plays nothing to the agent.
   - The flow is found by name, and the plan checks that it is an AGENT_WHISPER flow.
6. **BTSGSD-PROD-US-silence_guard (layer 2c).** Code from the console.
   - The only code change fixes a syntax error from `eb4a78a` (two lines fused: `intent != LATAM_INTENTissues.append(...)`). With it, the deployed function could not load.
   - The rest is whitespace.
7. **Lex conversation logs (layers 2a, 6).**
   - **yesNo and customerQueueFlowBot**, alias BTSGSD-PROD-US-PROD:
     - New module variable `alias_text_logs_enabled`, set to true in prod.
     - The alias text logs go to `/aws/lex/BTSGSD-PROD-US-yesNo` and `/aws/lex/BTSGSD-PROD-US-customerQueueFlowBot` (30-day retention, section 24), with the alias name as the log prefix.
     - The bot role gets `logs:CreateLogStream` and `logs:PutLogEvents` on its group.
     - Before this, the module turned logs off for child-directed bots, which section 25 recorded.
   - **IT-Support_Agent**, alias btsgsd-alias-prod-sso:
     - New log group `/aws/lex/BTSGSD-PROD-US-IT-Support_Agent`, created in L02a with 30-day retention.
     - New optional input `it_support_configuration.text_log_group_arn`; the bot role gets write access to the group.
     - `configure_it_support.py` sends `conversationLogSettings` with `update-bot-alias`. Before this, every run of the script removed the alias's logs, because UpdateBotAlias replaces the whole alias configuration.
8. **To deploy.** Stages `L02a_Foundation`, `L02c_Lambdas`, `L06_Lex`, `L07_Connect_Config`, `L08_Data_Tables`, `L12a_Flows`, `L12c_Main_IB_Flow`, with `allowUpdateModules=all`. The flows, Lambda, aliases and tables are updated in place. The script resources are replaced (the IT Support script runs again).
   - **Before L08:** both data tables were changed in the console, so CloudFormation's view of them is out of date. See item 9.
   - **Before L02a:** `/aws/lex/BTSGSD-PROD-US-IT-Support_Agent` must not exist yet, or its create fails.
   - Not verified: whether the Lex API accepts text logs on child-directed aliases. The console accepted it on the two aliases.
9. **L08: console changes on CloudFormation-owned tables.**
   - **Why it fails.** CloudFormation only knows the table as its last template left it. It doesn't see console edits. When the repo adds a column or row that already exists in the console, the create returns 409 "already exists" (section 24.8). A key changed in the console (`fr_CA` to `fr-CA`) may fail the same way, depending on how CloudFormation updates a record's key (not verified).
   - **The rule.** Just before the L08 apply, put the console changes back the way the stack last left them. CloudFormation then applies the repo version, which contains the console changes. The Terraform code stays the same.
   - **Check script: `scripts/check-data-table-drift.js`** (new, read-only). Run it in AWS CloudShell in the prod account: `node check-data-table-drift.js [pipeline role ARN]`.
     - For both tables it compares the stack's current template, the live table and the repo CSV. It prints each console change that would fail the apply ("FIX"), with the console step and, for a column rename, the CLI command.
     - For the old CustomerNumber stack it prints why the delete failed. With the role ARN, it also asks the IAM policy simulator whether the role may delete the table. The ARN is not printed.
     - Run it before the plan, again just before approving the apply, and once more after the FIX steps: the last run should print no FIX.
     - Its column and key lists are copies of the two repo CSVs; update them when a CSV changes.
     - Tested only locally, with fake AWS responses for the cases below.
   - **PROMPT-DATATABLE (stack `BTSGSD-PROD-US-SurveyDataTable`).** Apply it on its own first: `prod-us-pipelines.yml`, module `prompt_data_table`, from main. A failure then can't leave the CustomerNumber replacement half done.
     - Run the check script; it should print the three FIX steps below.
     - After the plan is reviewed, and just before approving the apply, in the Connect admin website:
       - rename `Medcom_Transfer` to `Medcom_Transfer_old` and `Veeva_transfer` to `Veeva_transfer_old`;
       - change the French row's key back to `fr_CA`, if the stack's template still has `fr_CA`.
     - The apply then creates both columns with their CSV values and sets the key to `fr-CA`.
     - Until the apply finishes, Medcom and Veeva callers hear an empty message, and French callers get Main-IB's error path. Do it in a quiet period.
     - Delete the two `_old` columns later; this needs `connect:DeleteDataTableAttribute`, which the APPDEV role lacks.
   - **CustomerNumberDataTable.**
     - **The `-v2` stack doesn't exist** (most likely, because the live column is the console's original `fieldforce_helpdesk`): the planned replacement (section 24.8) deletes the old DELETE_FAILED stack and creates `-v2` from the CSV, so nothing needs putting back. The pipeline role must be able to delete the old stack's resources (`connect:DeleteDataTableAttribute`, `connect:DeleteDataTable`, `connect:BatchDeleteDataTableValue`); check this first. If it can't, either Cloud Engineering grants these, or they delete the old stack themselves at the start of the quiet period. After that, the plan shows a plain create of `-v2`. From the delete until L12c is applied, Main-IB can't read the table and disconnects callers, so run L08 and L12c together and approve L12c straight away.
     - **The `-v2` stack exists:** just before the apply, rename the console column `fieldforce_helpdesk` to `fieldforce_helpdesk_old` (the check script prints this). Renaming it back to `fieldforce_helpdeskdesk` works too. The update then creates `fieldforce_helpdesk` from the CSV and deletes the stack's old column. If `fieldforce_helpdesk_old` is still there afterwards, delete it later. The table ID doesn't change. Until the apply finishes, the FieldForce transfer number is missing.

## 27. Data table records updated one at a time; FieldForce transfer number

- **Why:** apply run 5981886 (2026-12-10) failed in L08. Both stacks (`BTSGSD-PROD-US-SurveyDataTable`, `BTSGSD-PROD-US-CustomerNumberDataTable-v2`) updated all their records at once, each writing a value for a new column (`Medcom_Transfer`/`Veeva_transfer`, `fieldforce_helpdesk`). Connect failed them with `Concurrency conflict while updating Attribute`; the rollback then failed with `lock version not found for attribute`. Both stacks were recovered with `continue-update-rollback --resources-to-skip <the failed records>`, and the three columns the failed update left behind were deleted in the console.
- **Change:** `modules-prod/connect-data-table/main.tf` and `modules-prod/v2v-connect-data-table/main.tf` give every `AWS::Connect::DataTableRecord` a `DependsOn` on the record before it (the first on the table), so CloudFormation updates them one at a time. `DependsOn` alone does not update a resource. Not tested before the apply.
- **Main IB flow:** the FieldForce transfer used `$.DataTables.fieldforce_helpdesk`, which is empty; it now uses `$.Attributes.fieldforce_helpdesk` (set from `LangConfig`), like the HR and Medcom transfers.
- **Later:** move the data tables from CloudFormation to the `awscc` provider (`awscc_connect_data_table`, `_attribute`, `_record`), keeping the tables (`DeletionPolicy: Retain`, then import).

## 28. Create-only check: allow deleting a deposed prompt template object

- **Why:** the plan of `prompt_data_table` (after section 27) failed the create-only check with `delete module.prompt_data_table.aws_s3_object.template[0]`. The template object is replaced create-before-destroy (its key is the template's hash). Apply run 5981886 created the new object, then the stack update failed before the old object was deleted, so the old object stayed in state as a *deposed* object. The next plan deletes it as a plain `delete` of the same address, which the check did not allow. Deleting it does not affect the stack: CloudFormation keeps its own copy of the template.
- **Change:** `pipelines/prod-us-deploy-all.yml`. For modules in `allowUpdateModules`, the check now also allows a `delete` of a **deposed** object of the replaceable types (the old half of an allowed replacement that a failed apply left behind). It is shown as a warning (`deposed object(s) ... will be DELETED`). Offender lines now name the deposed object. Replacements and IAM deletes now require a current (not deposed) object; nothing else changes. Not tested (no jq on this machine); the next pipeline plan is the test.
- **Check before approving:** in the Plan job log, the line should read `# module.prompt_data_table.aws_s3_object.template[0] (deposed object ...) will be destroyed`. If it says the current object will be destroyed (no "deposed"), stop: that is a different problem.

## 29. Why the section 28 fix did not apply: it was never committed

- **Why:** after section 28, the `prompt_data_table` plan in deploy-all still failed the create-only check with `delete module.prompt_data_table.aws_s3_object.template[0]`, without the `(deposed object ...)` text that section 28 adds to offender lines. The section 28 change was only in a local working copy: `pipelines/prod-us-deploy-all.yml` on `feauture-prod-v2` (42ca965) and on `main` (30a2f65) had no deposed-object logic. The run used that YAML, and its old check printed exactly that line.
- **Change:** none to the logic. The section 28 change in `pipelines/prod-us-deploy-all.yml` is committed as written. Review of the committed logic:
  - It reads the top-level `resource_changes[].deposed` key (not `.change.deposed`), which is where `terraform show -json` puts a deposed object's key. A missing key is `null` in jq, so current objects have `.deposed == null`.
  - `allowUpdateModules` drops spaces, splits on commas, and compares each entry exactly with the module name (`prompt_data_table`, not `module.prompt_data_table`); `all` matches in any case.
  - The jq filters are spliced into one single-quoted program; they contain no single quotes. The script runs with `set -euo pipefail`, so a jq error stops the job instead of matching nothing.
- **Tests run:** the check's filters ported one to one to node (no jq on this machine), with fake plan JSONs for `module.prompt_data_table`:

  | Case | Committed before (42ca965 / main) | Section 28 |
  |---|---|---|
  | Deposed `aws_s3_object.template[0]` delete, module in `allowUpdateModules` (also with `all`, and `foo, prompt_data_table`) | FAIL | PASS, with the deposed warning |
  | Same, module not listed (`none`) | FAIL | FAIL |
  | Current (not deposed) `template[0]` delete | FAIL | FAIL |
  | Delete of an `aws_s3_bucket`; deposed delete of an `aws_cloudformation_stack` or an `aws_s3_bucket` | FAIL | FAIL |
  | Create-before-destroy replacement of `template[0]` | PASS | PASS |
  | That replacement plus a deposed `template[0]` delete | FAIL | PASS |

  This tests the logic, not jq itself; the next pipeline plan is the first run with real jq.
- **Before the next apply:** merge `feauture-prod-v2` into `main` through a PR. Apply only runs from `main`.
- **What to check in the next plan log (Plan prompt_data_table):**
  - a warning `prompt_data_table: 1 deposed object(s) left by an earlier failed replacement will be DELETED (allowUpdateModules override).`, followed by `  - module.prompt_data_table.aws_s3_object.template[0] (deposed object <key>)`;
  - in the plan text, `# module.prompt_data_table.aws_s3_object.template[0] (deposed object <key>) will be destroyed`.
  - If the check still fails and its line has no `(deposed object ...)`, the run used an old YAML: check the branch and commit of the run. If the line does show `(deposed object ...)`, the object is not one of the listed types: stop and look at it.
  - The "Layer results" summary does not count the deposed delete (it can show `ok: 0 to create`); the warning above is the line to check.

## 30. CustomerNumberDataTable recreated as a -v3 stack

- **Why:** run 5982748 (2026-12-10). PROMPT-DATATABLE and BTS-GSD-CustomerNumber applied (section 27 works: the prompt rows got their new columns one at a time). The CustomerNumber `-v2` update failed on its first row with `The DataTableAttribute IDs provided in the request are not valid` and rolled back; the "Rerun failed jobs" attempt then failed with `Saved plan is stale`. The live table no longer matches its stack: at 17:33 UTC all 21 row keys were changed to start with `'` (`'+18001485151`), and the stack's column `fieldforce_helpdeskdesk` (renamed `fieldforce_helpdesk_old` in the console) was deleted.
- **Change:** `stack_name` and `local.names.customer_number_stack` are now `BTSGSD-PROD-US-CustomerNumberDataTable-v3`. Terraform deletes the `-v2` stack and its table, then creates the table again from `metadata/data-tables/customer_number.csv` (same name, new ID). The pipeline already allows replacing this stack (section 24). `scripts/check-data-table-drift.js` now checks `-v3`, with `-v2` as the old stack.
- **Run:** a new run (not a rerun) with `L08_Data_Tables,L12a_Flows,L12c_Main_IB_Flow,L13_Monitoring`. Main-IB-Flow has no working language table from the L08 apply until the L12c apply.

## 31. SNOW role: exact ServiceNow secret ARN

- **Change:** `modules-prod/lambda-snow-btsgsd-prod/main.tf`. The inline policy `BTSGSD-PROD-US-snow-secret-read` (role `BTSGSD-PROD-US-SNOW-role`, Lambda `BTSGSD-PROD-US-SNOW`) now allows `secretsmanager:GetSecretValue` on `arn:aws:secretsmanager:us-east-1:142737100710:secret:servicenow/prod-kWSj0p` only. It was `servicenow/prod-??????`, which already matched this secret, so the function's access does not change.
- **Deploy:** stage `L02c_Lambdas` with `allowUpdateModules=BTSGSD-PROD-US-SNOW`. Expected plan: one in-place update, `module.BTSGSD-PROD-US-SNOW[0].aws_iam_role_policy.secret` (`Resource` changes to the ARN above). Stop if anything else changes.
- **Note:** if the secret is deleted and created again, its suffix changes and this ARN must be updated.

## 32. SupportAgent: new prompt, guardrail, Self Service default; Main-IB-Flow from the console

Source: the team's files `BTSGSD-PROD-US-SupportAgent-prompt.txt` and `BTSGSD-PROD-US-Main-IB-Flow.json` (2026-12-14), and console screenshots of `BTSGSD-PROD-US-Guardrails` and the assistant's "Default AI Agent Configurations".

1. **Prompt (layer 4).** `environments/prod-us/metadata/prompts/btsgsd-SupportAgent-prompt.yaml` is the new file, unchanged, with the existing `name`/`type`/`description` header kept (the module reads `description`). About 25 rule lines changed: Veeva/Medcom direct dispatch ("connect me to Medcom helpdesk"), supported locales listed as codes, unverified Veeva/Medcom outside LATAM. The file now holds the `<toolConfigurationList>` block itself, so the module does not add it again. System prompt about 74,800 characters (limit 100,000).
2. **Guardrail (layer 4), `modules-prod/connect_ai_agent/guardrails.tf` (new).** Optional `guardrail` input: `awscc_wisdom_ai_guardrail` and `awscc_wisdom_ai_guardrail_version` (a new version is published when the guardrail changes, like the prompt version). The agent's `orchestration_ai_guardrail_id` is that version; without the input it is still copied from the source agent.
   - prod-us sets `BTSGSD-PROD-US-Guardrails` as in the console: content filters for prompts and responses HATE LOW, INSULTS LOW, SEXUAL MEDIUM, VIOLENCE MEDIUM, MISCONDUCT LOW; prompt attacks MEDIUM; no denied topics; profanity filter on.
   - Terraform **creates** the guardrail with the same name (no import, on request). The console guardrail (`5bade78d-...`) must be deleted in the console before the apply, or the create fails on the name. The new guardrail gets a new ID.
   - Blocked input/output messages: not shown in the console screenshots, so the texts of the earlier V2V guardrail code (commit 0cc33fe) are used: "I can help with AbbVie Service Desk requests. Please rephrase your request." and "I cannot provide that response. Please rephrase your support request." Custom words: one placeholder, `btsgsdblockplaceholder` (see below).
   - **Apply of 2026-12-14 (12:07:51 UTC) failed** with `GeneralServiceException` from Cloud Control. CloudTrail showed the real error: `CreateAIGuardrail` by `Azure_ADO_OIDC_Role` returned `BadRequestException`, and the request held `"wordsConfig": []`. With only the profanity filter set, the provider sends an empty custom-words list, and the API needs at least one entry (`GuardrailWordsConfig`, minimum 1). The console omits the field. Not a permissions problem, and not a name clash (the console guardrail was deleted at 11:44:57 UTC).
   - **Fix (team decision):** keep the profanity filter and add one made-up custom blocked word, `btsgsdblockplaceholder`, that no caller will say. New module input `guardrail.words`; a validation fails the plan if `managed_word_lists` is set without words. The placeholder shows under "Custom words and phrases" in the console.
3. **Self Service default (layer 4), `default_ai_agent.tf` and `set_default_ai_agent.py` (new).** No provider resource exists for the assistant's default AI agent (`UpdateAssistantAIAgent`). A `terraform_data` runs the script: it reads the assistant and, unless `orchestratorUseCase = Connect.SelfService` already points at the SupportAgent with `$LATEST`, calls `update-assistant-ai-agent --ai-agent-type ORCHESTRATION --orchestrator-use-case Connect.SelfService --configuration aiAgentId=<agent id>:$LATEST`, then checks the result. The use-case name comes from the CLI model (AWS CLI 2.43.6, "for example Connect.SelfService").
4. **Main-IB-Flow (layer 12c).** The asset is the new console export with the same 15 placeholders (converted by script: each placeholder's value was read where the old asset has it, then every occurrence replaced). Console changes: the assistant, voice and Lex steps were re-created (new identifiers, same settings); a second PROMPT-DATATABLE lookup (`Language IVR Preffered`, query `LangCheck`) picks the transfer and survey messages in the caller's preferred language; plus text and attribute changes in the messages, the language config and the FieldForce transfer. No account or instance ID is left outside the placeholders.
   - The export uses SupportAgent `$LATEST`; the module still sets the newest published version (unchanged design, section 20).
5. **Pipeline.** The create-only check also allows replacing `awscc_wisdom_ai_guardrail_version` for modules in `allowUpdateModules` (a new guardrail version on later changes).

**Deploy:** deploy-all from `main`, `layersToRun = L04_AI_Agent,L10c_AI_Tool_Access,L12c_Main_IB_Flow`, `allowUpdateModules = btsgsd_support_agent,btsgsd_support_agent_tools_access,btsgsd-Main-IB-Flow`.
- Expected L04 plan (`btsgsd_support_agent`): guardrail and guardrail version created; prompt updated; prompt version and agent version replaced; agent updated (new prompt version and guardrail); `terraform_data.default_ai_agent` created. **Stop** if anything else is replaced or deleted.
- **Before approving L04:** delete `BTSGSD-PROD-US-Guardrails` in the console (its versions first if the console asks). If the SupportAgent uses it now, callers have no guardrail until the L04 apply; do it in a quiet period and approve straight away.
- L10c re-runs the Admin MCP grant for the new agent version; L12c updates Main-IB-Flow to the new asset and agent version.

**Not verified:** whether the console lets you delete a guardrail that an agent version uses; whether the filter list order causes a diff on the next plan; the script was not run (no Python on this machine).

## 33. SupportAgent prompt: second update

Source: the team's file `BTSGSD-PROD-US-SupportAgent-prompt 1.txt` (2026-12-14).

- **Change:** `environments/prod-us/metadata/prompts/btsgsd-SupportAgent-prompt.yaml` is the new file, unchanged, with the existing `name`/`type`/`description` header kept (same method as section 32). Checked: the body matches the file exactly, all `system` lines are indented by 2 spaces, no tabs, and the system prompt is about 76,700 characters (limit 100,000). 28 lines differ from section 32.
- **What changed in the prompt:** `<thinking>` is now up to 3 sentences or 60 words; a broken or damaged work or registered phone goes to TechSpot, with a new M115 question about the registered mobile phone; Norwegian (nb-NO) and Russian (ru-RU) were removed from the supported languages and the yes/no words, and a new M114 line says which languages are supported; M069 mentions the registered phone; changes to the per-turn steps, the "no usable answer after 3 asks" rule, the handoff reason, the unverified Manufacturing/M&A dispatch and the TechSpot journey text.
- **No code change.** The Main-IB-Flow language table still decides the call language before the agent; if it can still pick Norwegian or Russian, the agent now answers with M114.

**Deploy:** deploy-all from `main`, `layersToRun = L04_AI_Agent,L10c_AI_Tool_Access,L12c_Main_IB_Flow`, `allowUpdateModules = btsgsd_support_agent,btsgsd_support_agent_tools_access,btsgsd-Main-IB-Flow`. Start a new run, do not rerun failed jobs.
- Expected L04 plan: prompt updated in place; prompt version and agent version replaced; agent updated. If section 32 is not applied yet, the guardrail, its version and `terraform_data.default_ai_agent` are also created in this run.
- L10c re-runs the Admin MCP grant for the new agent version; L12c points Main-IB-Flow at the new agent version.

## 34. IT-Support_Agent: speech model and end-of-turn settings for all 6 locales

Source: console screenshot of `BTSGSD-PROD-US-IT-Support_Agent` (Speech model "Amazon Connect agentic voice", End of turn threshold 0.7, Timeout 1500 ms, Build language), and `describe-bot-locale` raw API output for en_US and pt_BR (2026-12-15): `speechRecognitionSettings = {speechModelPreference: "Advanced", endOfTurnSettings: {confidenceThreshold: 0.7, silenceTimeoutInMilliseconds: 1500}}`. These values were already set in the console; Terraform now holds them.

- **Why a script, not a resource:** `aws_lexv2models_bot_locale` has no speech settings, and the AWS CLI model (2.43.7) has no `endOfTurnSettings`, so the CLI can neither send nor keep them. Before this change, any run of `configure_it_support.py` updated en_US through the CLI and could reset the console end-of-turn settings.
- **`modules-prod/lex_bot/variables.tf`:** new optional `it_support_configuration.speech_recognition` (`speech_model_preference`, `end_of_turn_confidence_threshold`, `silence_timeout_ms`), with a validation (Standard/Neural/Advanced, 0.5-0.9, whole number 500-10000). Null leaves the console settings as they are.
- **`environments/prod-us/prod_us_layer06_lex.tf`:** sets `Advanced`, `0.7`, `1500` for the IT Support bot.
- **`modules-prod/lex_bot/configure_it_support.py`:** locale speech settings now go through the Lex API directly (`GET`/`PUT /bots/{id}/botversions/DRAFT/botlocales/{locale}/`, Signature Version 4 with Python's standard library, signed with the credentials from `aws configure export-credentials`; AWS CLI 2.9 or later). For every locale it reads the full locale settings, applies `speech_recognition` (and, on en_US, the existing high noise tolerance and speaker diarization), sends all other settings back as read, and skips the update when everything is already set. Then it builds each locale and publishes a bot version to the alias, as before. New read-only check: `python3 configure_it_support.py --show <bot-id> [locale ...]`.
- **`modules-prod/lex_bot/tests/test_it_support_configuration.py`:** the tests mock the new Lex API calls; 2 new tests (all locales updated with other settings kept; no update when already set).
- **Not verified:** the script and tests were not run (no Python on this machine). Check the signing with `--show` in CloudShell before the apply.

**Deploy:**
1. Optional, read-only: upload `modules-prod/lex_bot/configure_it_support.py` to CloudShell and run `python3 configure_it_support.py --show A5WU7OLXMM`. It should print the 6 locales with `Advanced`, 0.7 and 1500.
2. deploy-all from `main`, `layersToRun = L06_Lex`, `allowUpdateModules = lex_bot`, a new run (not a rerun).
3. Expected plan: only `module.lex_bot.terraform_data.it_support_configuration[0]` replaced. The apply runs the script for all 6 locales: the intents are updated as before, the speech settings are set where they differ, each locale is built, and a new bot version goes to the alias `btsgsd-alias-prod-sso`. The alias ID does not change, so Main-IB-Flow needs no change.

## 35. Lex bots and aliases: keep the AmazonConnectEnabled tag

- **Problem (2026-12-16):** after the L06 apply with `allowUpdateModules = lex_bot,lex_yesno_bot,lex_customer_queue_flow_bot`, the Connect console (Flows > Conversational AI) shows "You can't access this page. The Conversational AI bot does not have the required tag set." (403) for the bots.
- **Cause (CloudTrail):** on 2026-12-10 and 2026-12-11 the tag `AmazonConnectEnabled = True` was added in the console to the 3 bots (`0FIQGJNUN9`, `C1LCYTKCSP`, `A5WU7OLXMM`) and to their aliases. The code did not set it, so the plans showed in-place updates, and run 6025470 (2026-12-16 06:01 UTC) removed it from the 3 bots (`UntagResource`, key `AmazonConnectEnabled` only; the default tags stayed). The alias tags were not removed. The approval advice ("tags are fine to approve") was wrong.
- **Change:** `modules-prod/lex_bot/main.tf`: `aws_lexv2models_bot.this` sets `tags = { AmazonConnectEnabled = "True" }` (all 3 bots; the provider's default tags are added as before). `modules-prod/lex_bot/alias.tf`: `awscc_lex_bot_alias.this` sets `bot_alias_tags` with the same tag (yesNo and customerQueueFlowBot aliases; the IT Support alias gets it from `configure_it_support.py`, unchanged).
- **Deploy:** deploy-all from `main`, `layersToRun = L06_Lex`, `allowUpdateModules = lex_bot,lex_yesno_bot,lex_customer_queue_flow_bot`, a new run. Expected plan: in-place updates only, each adding `AmazonConnectEnabled = "True"` to the bot tags (and to `bot_alias_tags` of the two aliases); nothing removed. Reject the layer if any tag is removed or anything is replaced. `lex_bot` may again show `terraform_data.it_support_configuration[0]` only if its inputs changed.
- **Not verified:** whether `bot_alias_tags` updates in place with the awscc version the pipeline downloads (the aliases already have the tag, so no alias change is expected).

## 36. SupportAgent prompt: third update (registered-phone changes removed)

Source: the team's file `BTSGSD-PROD-US-SupportAgent-prompt.txt` (2026-12-16).

- **Change:** `environments/prod-us/metadata/prompts/btsgsd-SupportAgent-prompt.yaml` is the new file, unchanged, with the existing `name`/`type`/`description` header kept (same method as sections 32 and 33). Checked: the body matches the file exactly, all `system` lines are indented by 2 spaces, no tabs, system prompt about 76,000 characters (limit 100,000).
- **What changed in the prompt (from section 33):** the "registered phone" changes are removed. A broken or not-working work, company or corporate phone is Mobility again (Step 11G), not TechSpot. "Not at my computer right now" is a direct TechSpot live agent again (Step 9 (b)); the (b1) exception and its M115 question are gone. M069 and the eligibility rule mention only the AbbVie computer again. No other change (M114, the language list and the rest of section 33 stay).
- **No code change.**

**Deploy:** deploy-all from `main`, `layersToRun = L04_AI_Agent,L10c_AI_Tool_Access,L12c_Main_IB_Flow`, `allowUpdateModules = btsgsd_support_agent,btsgsd_support_agent_tools_access,btsgsd-Main-IB-Flow`, a new run. Expected L04 plan: prompt updated in place; prompt version and agent version replaced; agent updated. L10c grants the tools to the new agent version; L12c points Main-IB-Flow at it.

## 37. VMX3_Basic_Task_Flow from the console (disconnect flow hook)

Source: the team's export `BTSGSD-PROD-US-VMX3_Basic_Task_Flow.json` (2026-12-17).

- **What changed in the flow:** one new step after the CustomerQueue hook: `UpdateContactEventHooks` sets the **CustomerRemaining** hook to `Sample disconnect flow`, then continues to "Set the target queue" as before. Everything else is the same (layout positions and the console metadata fields only).
- **`modules-prod/voicemail/assets/VMX3_Basic_Task_Flow.json`:** the export, with its flow ARNs replaced by placeholders (checked: valid JSON, no account or instance ID left): `__CUSTOMER_QUEUE_FLOW_ARN__` (Default customer queue, 2x), `__GUIDED_TASK_FLOW_ARN__` and `__GUIDED_TASK_FLOW_NAME__` (BTSGSD-PROD-US-VMX3_Guided_Task_Flow), and the new `__CUSTOMER_REMAINING_FLOW_ARN__` (2x).
- **`modules-prod/voicemail/connect.tf` and `variables.tf`:** new lookup `data.aws_connect_contact_flow.customer_remaining` by name, new input `customer_remaining_flow_name` (default `Sample disconnect flow`), and the new placeholder filled in. The existing precondition still fails the plan on any unfilled placeholder.
- **`modules-prod/voicemail_connect/main.tf`:** the same lookup, input and fill, because it reads the same asset (off in prod: `voicemail_stack_owner = "lambda_pr"`).

**Deploy:** deploy-all from `main`, `layersToRun = L08v_Voicemail`, `allowUpdateModules = voicemail`, a new run. Expected plan: one in-place update, `module.voicemail[0].aws_connect_contact_flow.task` (content only). Reject if anything else changes, especially a tag removed.
