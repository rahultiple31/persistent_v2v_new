# V2V pipeline choices

Run `v2v-azure-pipeline.yml` from `main`. Select `targetEnvironment=v2v-dev` for
the existing V2V choices below. Select the resource's module in
`targetModule` and use `terraformAction=plan` to review the changes. Select
the same module with `terraformAction=apply` to run a new Plan stage followed
by Apply of that run's saved plan. The earlier plan-only artifact is not reused.

The pipeline choices map to the existing Terraform roots: `v2v-dev` uses
`environments/v2v`, and `v2v-resources-dev` uses `environments/v2v-resources`.
The internal environment values remain `v2v` and `v2v-resources`, respectively,
so backend state keys, module sources, and AWS resource names are preserved.

The retired resources have these destruction-only `targetModule` choices
under `targetEnvironment=v2v-dev`:

| Choice | Resources | Existing state |
| --- | --- | --- |
| `destroy_datalake_secret` | Only `BTSGSD-V2V-US-Datalake/dev` (`module.datalake_secret[0].aws_secretsmanager_secret.this`), with a 30-day recovery window | `terraform-state/v2v/us-east-1/secrets_manager/terraform.tfstate` |
| `destroy_survey_ai` | `BTSGSD-V2V-US-AI-Survey-Agent`, `BTSGSD-V2V-US-AI-Survey-Prompt`, and their module-owned versions/helpers | `terraform-state/v2v/us-east-1/connect/terraform.tfstate` |
| `destroy_survey_lex` | `BTSGSD-V2V-US-AIAgent-Survey` and its module-owned locales/IAM resources | `terraform-state/v2v/us-east-1/lex_bot/terraform.tfstate` |
| `destroy_vmx3_main_vm_module` | Unused flow module `VMX3_MAIN_VM_MODULE_BTSGSD-DEV-US-EAST-1`, its `AllowConnectVMX3-<instance>` permission on `voicemail-v2v-VoicemailTimestamper`, and that Lambda's instance association | `terraform-state/v2v/us-east-1/connect/terraform.tfstate` |
| `destroy_primary_routing_profile` | `BTSGSD-V2V-US-primary-routing-profile` and `BTSGSD-V2V-US-primary-queue` (`module.connect_us_east_1[0]`), removed from the connect module; the disabled SAML admin user now looks up `BTSGSD-V2V-US-AGENT-RP` | `terraform-state/v2v/us-east-1/connect/terraform.tfstate` |
| `destroy_support_agent_stack` | The retired `BTSGSD-V2V-US-SupportAgent` CloudFormation stack (old agent `BTSGSD-V2V-US-SupportAgent` and prompt `BTSGSD-V2V-US-SupportAgent-prompt`) and its template object (`module.btsgsd_support_agent[0]`); also drops the `terraform_data.dev_ai_admin_security_profiles[0]` marker, which the `btsgsd_support_agent` apply reruns. Run once, before the first awscc `btsgsd_support_agent` apply, so the names are free | `terraform-state/v2v/us-east-1/connect/terraform.tfstate` |

Run each choice with `terraformAction=plan` to review its destruction plan.
Use the same choice with `terraformAction=apply` to create and apply a new
destruction plan. The choices use `-destroy` with explicit module or resource
targets. Plan and Apply reject any managed changes except deletions inside those
exact retired module instances or of those exact resources. An empty plan means no matching resources remain in
the selected state; verify state ownership if the resources still exist in AWS.
The lowercase survey agent and prompt are retired through
`environments/v2v-dev/remove_survey_ai.tf` using the `connect` choice.
Update survey contact-flow routing before using a deleted agent or bot.

Select `targetEnvironment=v2v-resources-dev` to deploy
`environments/v2v-resources`, whose module sources are in `v2v-resource-modules`.
Its `targetModule` choices are `cloudwatch`, `ssm`, `ecr`, `iam`, `networking`,
`alb`, `waf`, `ecs`, and `dns`. Select `all` for the complete root configuration.
Individual choices target `module.<name>` and include its Terraform dependencies.
Use `terraformAction=plan` first, then select `apply` after reviewing the changes.

All `v2v-resources-dev` choices retain the existing shared backend key
`terraform-state/V2V-poc/terraform.tfstate` and explicitly load
`terraform.dev.tfvars`. They do not use V2V's `enabled_modules` variable or Lambda
packaging. The environment is recorded with the saved plan and checked before
Apply. Choices belonging to the other environment are rejected.

Individual choices target a resource or `module.<name>[0]` in its existing owning
state. Terraform includes dependencies needed by that target, which can
include other resources. It does not plan unrelated modules just because
they share the same state. Existing feature flags still apply: a disabled
module can produce an empty plan.

The `connect`, `v2v`, and `code-signing` choices deploy complete groups.
For S3 default KMS encryption, select the bucket name as `targetModule`:

| Bucket choice | Target | Existing state group |
| --- | --- | --- |
| `btsgsd-v2v-us-connect-reporting-bucket` | `module.s3_connect_reporting[0]` | `s3_connect_reporting` |
| `btsgsd-v2v-us-atsgsd-dev-us-east-1-ai-agent` | `module.dev_ai_template_encryption[0]` | `connect` |
| `btsgsd-v2v-us-intent-kb` | `module.s3_intent_kb[0]` | `btsgsd-intent-kb` |

Use `targetEnvironment=v2v-dev`. Run each choice with `terraformAction=plan`,
then use the same choice with `terraformAction=apply` after reviewing the plan.
The AI-agent choice targets the encryption module and its bucket dependency;
the reporting and intent-KB choices target their bucket modules, including
encryption. Existing choices and backend keys are retained. The AI-agent choice
also includes the shared Connect migration targets, which can add dependencies
to its plan.

In Dev SSO, select `lambda_core_security_group` to create
`BTSGSD-DEV-US-LAMBDA-core-sg` with three HTTPS egress rules. Its interface
endpoint destination is the existing group `sg-0211fa089e7f1a5de`. Select
`lambda_internet_security_group` for the separate Lambda internet group.

After the core group exists, the V2V `lambda_security_groups` choice configures
its HTTPS ingress on `BTSGSD-V2V-US-LAMBDA-endpoint-sg`.
`lambda_endpoint_associations` adds that endpoint group to the five
interface endpoints. Deploy the Lambda attachments after the endpoint access
is ready, including `lambda_vpc_config` in Dev SSO.

If the core group already exists, import the group and its three egress rules
under `module.lambda_core_security_group` before applying the Dev SSO group
choice. If the V2V Connect state manages those resources, first apply V2V
`lambda_security_groups` to release them from that state while retaining them
in AWS. The resource names for the group and rules are the same in both modules.

`connect` still requires the VMX3 queue, beep-prompt, and timestamper Lambda
ARN variables. An individual Lambda choice does not require those unrelated
VMX3 inputs. `connect-resources` retains its separate backend key and requires
`connect_resources_dependencies` containing the existing V2V resource UUIDs.
The `connect-resources` choice rejects any deletion or replacement except the
plain deletion of `aws_connect_routing_profile.us_latam_vm_blended`
(`BTSGSD-V2V-US-LATAM-VM-BLENDED-RP`, removed at QA's request). Move every
console-managed user off that profile before applying. The module also
creates `BTSGSD-V2V-VM-AGENT-RP` (task channel, `BTSGSD-V2V-US-VM-QUEUE`) and
users take a `security_profiles` list.

The `BTSGSD-V2V-US-Datalake/dev` module declaration and its target in the
`secrets_manager` deployment choice have been removed. Normal deployments
no longer create this secret. The pipeline uses OIDC for AWS access.

To delete this secret, run `destroy_datalake_secret` from `main` with
`targetEnvironment=v2v-dev` and `terraformAction=plan`, then rerun the same
choice with `terraformAction=apply`. Plan and Apply reject changes other than
deletion of that exact secret resource in its existing Secrets Manager state.
The secret must already be managed in that state. The destroy choice retains
its exact resource target so it can delete the secret remaining in state after
the module declaration was removed. The existing 30-day recovery window is
preserved in state; subsequent normal deployments will not recreate it.

Each of these flow names is an individual `targetModule` choice in the existing
Connect state:

```text
BTSGSD-V2V-US-Views
BTSGSD-V2V-US-SurveyFlow
BTSGSD-V2V-US-CustomerQueueFlow
BTSGSD-V2V-US-stdgsd_Fieldforce_Flow
BTSGSD-V2V-US-AgentToAgentTransferFlow
BTSGSD-V2V-US-OutboundWhisperFlow
BTSGSD-V2V-US-Transfer-To-Agent-CustomerQueueFlow
BTSGSD-V2V-US-VoicemailFlow
BTSGSD-V2V-US-btsgsd_HR
BTSGSD-V2V-US-placeholder-inbound-flow
BTSGSD-V2V-US-transfer-to-agent-customer-queue-flow
BTSGSD-V2V-US-outbound-whisper-flow
BTSGSD-V2V-US-agent-to-agent-transfer-flow
BTSGSD-V2V-US-HR
```

The following choices use dedicated child modules, with each JSON export stored
under that module's `assets` directory:

| Choice | Child module |
| --- | --- |
| `BTSGSD-V2V-US-SurveyFlow` | `aiagent_survey_flow` |
| `BTSGSD-V2V-US-AgentToAgentTransferFlow` | `agent_to_agent_transfer_flow` |
| `BTSGSD-V2V-US-OutboundWhisperFlow` | `outbound_whisper_flow` |
| `BTSGSD-V2V-US-CustomerQueueFlow` | `customer_queue_flow` |
| `BTSGSD-V2V-US-Views` (also `abbvie_views`) | `abbvie_views` |

The four new modules share `v2v_modules/connect_flow_resource` for resource
creation and dependency resolution. The existing `abbvie_views` resource keeps
its address. Root `main.tf` contains module calls and dependency wiring for
these flows; `flow_inputs.tf` holds shared settings. Names, descriptions, tags,
JSON exports, resolver replacements, and the agent-transfer destination are
preserved. The other flow choices still target individual resources inside
`module.connect_us_east_1[0]`. Connect's public imported-flow outputs continue
to include the extracted flows.

To deploy all six dedicated flows together after the initial state migration,
select `targetModule=all-flows` with `targetEnvironment=v2v-dev`:

```yaml
targetEnvironment: v2v-dev
targetModule: all-flows
terraformAction: plan
```

This choice targets the main inbound, survey, agent-transfer, outbound-whisper,
customer-queue, and views modules in one plan. It uses the existing Connect
state and includes required Terraform dependencies. Review the plan, then run
with `terraformAction=apply` to generate and apply that run's saved plan.
`connect` continues to select the complete Connect group. The `all` choice
continues to belong to the `v2v-resources-dev` pipeline choice.

To deploy one of these flows after the initial state migration, select its
full resource name in `targetModule`, with `targetEnvironment=v2v-dev`. For example:

```yaml
targetEnvironment: v2v-dev
targetModule: BTSGSD-V2V-US-SurveyFlow
terraformAction: plan
```

Choose `terraformAction=apply` with the same flow choice to create and apply
that run's saved targeted plan. The five choices target their respective
`module.<name>[0]` addresses and include required Terraform dependencies.

The existing `btsgsd-Main-IB-Flow` choice also uses its own child module.
Its JSON export is stored at
`v2v_modules/btsgsd-Main-IB-Flow/assets/BTSGSD-Main-IB-Flow.json` and is loaded
inside that module. Root `main.tf` retains the module source, provider mapping,
and dependency inputs. This asset relocation keeps the existing resource
address `module.btsgsd-Main-IB-Flow[0].aws_connect_contact_flow.this` and needs
no additional state move. The deployed name remains `BTSGSD-V2V-US-Main-IB-Flow`.

All choices retain the existing Connect backend:
`terraform-state/v2v/us-east-1/connect/terraform.tfstate`.
Before the first deployment of this refactor, select `targetEnvironment=v2v-dev`,
`targetModule=connect`, and `terraformAction=plan`. Root `moved.tf` moves the
survey and three imported resources into their new addresses. Keep these moves
until every relevant state has migrated. Confirm that the existing flows have
no create, update, or delete actions before applying; a structural refactor
alone does not prove an unchanged live plan. Complete this group migration
before returning to individual choices, because targeted plans can exclude
other resource moves. Do not import the same flows into a new state.

The `connect_us_east_1` choice now targets the remaining Connect module plus
its Terraform dependencies. Use `connect` for all Connect resources, including
the extracted flows. Individual choices also include Terraform dependencies;
review the complete plan before applying.

Each of these data-table choices targets its own CloudFormation stack in the
existing Connect state. Select the table name in `targetModule`; the `connect`
choice is not required. Except for `BTSGSD-V2V-US-CustomerNumberDataTable`,
the table uses the existing instance resolved by
`connect_instance_alias`, without deploying the Connect module or requiring
VMX3 inputs. The Connect instance must already exist.

| Data table | Pipeline choice |
| --- | --- |
| BTSGSD-V2V-US-CustomerNumberDataTable | `BTSGSD-V2V-US-CustomerNumberDataTable` |
| BTSGSD-V2V-US-BTSGSD-CustomerNumber | `BTSGSD-V2V-US-BTSGSD-CustomerNumber` |
| BTSGSD-V2V-US-BTSGSD-HR_Transfer | `BTSGSD-V2V-US-BTSGSD-HR_Transfer` |
| BTSGSD-V2V-US-PROMPT-DATATABLE | `BTSGSD-V2V-US-PROMPT-DATATABLE` |
| BTSGSD-V2V-US-BTSGSD-Veeva_Transfer | `BTSGSD-V2V-US-BTSGSD-Veeva_Transfer` |
| BTSGSD-V2V-US-TopLevelBlockerMessage | `BTSGSD-V2V-US-TopLevelBlockerMessage` |

`BTSGSD-V2V-US-BTSGSD-CustomerNumber` and
`BTSGSD-V2V-US-PROMPT-DATATABLE` now call the reusable
`v2v_modules/connect-data-table` child module. Their CSV records and table
configuration are stored under that module's `assets/customer-number` and
`assets/prompt` directories. Edit those CSV files for future value changes;
there are no environment-level prompt overrides. The customer table retains
its country/phone composite key and inline template; the prompt table retains
its Language key and existing private S3 template delivery.

The existing pipeline choice names, Connect backend, stack names, table names,
CloudFormation logical IDs, and output shapes are retained. Root `moved.tf`
maps the two existing stacks and prompt S3 object into the child modules.
For the first migration, select `targetModule=migrate_data_table_state`,
`targetEnvironment=v2v-dev`, and `terraformAction=plan` to preview the three
state-address moves. Run the same choice with `terraformAction=apply` to
execute the saved preview from that run. Plan only reads state; Apply backs
it up in the agent's private temporary directory and runs the three required
`terraform state mv` commands with locking. The preview contains no state
attribute values. A changed state lineage, serial, contents, or preview
requires a new Plan. Duplicate source/destination entries are rejected;
already-migrated and absent objects are skipped. A partial failure can be
resumed through a fresh Plan/Apply run.

This choice requires the existing Connect backend and expected AWS account.
It does not deploy resources, run a destroy plan, build Lambda packages, or
evaluate unrelated resource configuration. Keep the moved blocks until every
relevant state has migrated. Then rerun the original individual deployment or
destroy choice with `terraformAction=plan`. Do not add the moved customer or
prompt tables to the HR/Veeva destroy plan. Voicemail retains its independent
read-only table lookup.

The same helper can be run manually after initializing that backend, from
`environments/v2v-dev`:

```bash
python3 ../../scripts/migrate_v2v_data_table_state.py --plan table-migration.json
python3 ../../scripts/migrate_v2v_data_table_state.py --apply table-migration.json
```

The manual helper defaults to a local `state-migration-backups` directory for
its private `.tfstate` backup. Do not commit or publish those state backups.

To destroy both `BTSGSD-V2V-US-BTSGSD-HR_Transfer` and
`BTSGSD-V2V-US-BTSGSD-Veeva_Transfer`, select
`targetModule=destroy_hr_veeva_transfer_tables` and
`targetEnvironment=v2v-dev`. Run with `terraformAction=plan` to review the
deletions, then `terraformAction=apply` to execute the saved destroy plan from
that run. This choice uses the existing Connect state and targets only
`aws_cloudformation_stack.hr_transfer_data_table[0]` and
`aws_cloudformation_stack.veeva_transfer_data_table[0]`. Plan and Apply reject
changes other than deletion of those exact stacks; Lambda packaging and
moved-flow deployment targets are skipped. The table definitions remain in
configuration, so a later normal deployment of those tables or the full
`connect` group can recreate them.

`BTSGSD-V2V-US-CustomerNumberDataTable` targets
`aws_cloudformation_stack.customer_number_data_table[0]` in the existing
Connect state. Its instance ARN comes from `module.connect_us_east_1[0]`,
so Terraform also includes that module's dependencies in the plan. Review
those changes before running the same choice with `terraformAction=apply`.

`connect_external_vms` targets `module.external_vms[0]` in the same
`connect-resources` state. It creates the `External VMs` phone quick connect
using `external_vm_phone_number`, currently `+18557117965`. The
`enable_external_vms` flag must be true. The module uses the selected Connect
instance alias and the `us-east-1` provider.

This quick connect is separate from the `External VMs` agent status managed
by `connect-resources`. Creating the quick connect does not resolve an
`AlreadyExists` error for that agent status; the existing status must be
identified and reconciled with its owning Terraform state.

| Lambda | Pipeline choice |
| --- | --- |
| BTSGSD-V2V-US-lambda-test | `lambda` or `lambda_us_east_1` |
| BTSGSD-V2V-US-CTR-Survey | `lambda-ctr-survey` |
| BTSGSD-V2V-US-connect-daily-ctr-export | `lambda-connect-daily-ctr-export` |
| BTSGSD-V2V-US-SNOW | `BTSGSD-V2V-US-SNOW` |
| BTSGSD-V2V-US-ServiceNow_Interaction | `BTSGSD-V2V-US-ServiceNow_Interaction` |
| BTSGSD-V2V-US-Nextthink_Handoff | `BTSGSD-V2V-US-Nextthink_Handoff` |
| BTSGSD-V2V-US-UpdateSessionAttributes | `BTSGSD-V2V-US-UpdateSessionAttributes` |
| BTSGSD-V2V-US-silence_guard | `silence_guard-dev` |
| BTSGSD-V2V-US-views (Lambda, role, log group, warm-up schedule) | `views_lambda` |
| ALARM-*-v2v CloudWatch alarms and the BTSGSD-V2V-US-alerts topic | `monitoring` |
| BTSGSD-V2V-US-conversionOfQueueMetrics | `conversion_of_queue_metrics` |
| BTSGSD-V2V-US-voicemail-* (VMX3 voicemail stack) | `voicemail` |
| BTSGSD-V2V-US-lex-QueueFlow-Callback | `BTSGSD-V2V-US-lex-QueueFlow-Callback` or `lex_queueflow_callback` |
| BTSGSD-V2V-US-lex-yesNo | `BTSGSD-V2V-US-lex-yesNo` or `lex_yesno` |

The `voicemail` choice plans `module.voicemail[0]` in the existing Connect
state: two KMS keys, both voicemail buckets, the encrypted Kinesis stream, the
Lambda role, the VMX3 layer, the six functions (including GuidedTaskPresigner),
three EventBridge rules, the task flow, the guided task flow, the voicemail task
view and the flow module. With `voicemail_associate_agent_events_stream`, it
also associates the Kinesis stream with the instance's Agent Events, and it
grants S3 invoke permissions on the Transcriber and Packager (both from the
transcripts bucket). Plan and Apply reject any deletion or replacement,
except plain deletion of the retired user-key Presigner resources (Lambda, log
group, secret, secret version, access key) and of the old recordings bucket
`aws_s3_bucket.retired_recordings[0]`, and the replacement of
`aws_lambda_permission.s3["Transcriber"]` (moved to the transcripts bucket). The console-built `voicemail-v2v*`
resources are removed manually. See `v2v_modules/voicemail/README.md`.

The V2V CTR-Raw Lambda is retired. Select `targetModule=destroy_ctr_raw` with
`targetEnvironment=v2v-dev` and `terraformAction=apply` to delete its Terraform
resources from the dedicated `lambda-ctr-raw` state. The pipeline accepts only
deletions under `module.lambda-ctr-raw[0]` in the saved plan. The shared CTR
policy no longer attaches to the retired Lambda role.

The `BTSGSD-V2V-US-UpdateSessionAttributes` choice also manages the
`BTSGSD-V2V-US-UpdateSessionAttributes-warmup` EventBridge Scheduler schedule in the existing
Connect state. It runs every five minutes with flexible time window disabled,
targets that Lambda with `{"warmup":true}`, and retries delivery up to 185 times
within a maximum event age of 86400 seconds (one day).

The execution role `BTSGSD-IVA-Lambda-Warmup-Scheduler-Role` must already exist
and trust `scheduler.amazonaws.com`. The module adds an inline policy allowing
that role to invoke this Lambda. The deployment identity needs permission to
read the role, manage its inline policy and the schedule, and pass the role to
Scheduler.

If the schedule already exists in the `default` group outside Terraform, add
this import block to `environments/v2v/imports.tf` before running Plan/Apply.
Omit it when creating a new schedule. Do not import a schedule owned by another
Terraform state without first transferring its ownership.

```hcl
import {
  for_each = local.deploy_connect ? {
    existing = "default/BTSGSD-V2V-US-UpdateSessionAttributes-warmup"
  } : {}

  to = module.BTSGSD-V2V-US-UpdateSessionAttributes[0].aws_scheduler_schedule.warmup
  id = each.value
}
```

The `BTSGSD-V2V-US-SNOW` choice also manages `BTSGSD-V2V-US-SNOW-warmup` in the
existing `terraform-state/v2v/us-east-1/lambda-snow-btsgsd-dev/terraform.tfstate`
state. The enabled schedule runs hourly (`rate(1 hour)`) with flexible time
window disabled and targets `BTSGSD-V2V-US-SNOW` with `{"warmup":true}`.
It uses the same existing warm-up execution role, with a separate inline policy
limited to the SNOW function, a maximum event age of 86400 seconds, and 185
delivery retries. Its unqualified Lambda ARN targets `$LATEST`.

If this schedule already exists in the `default` group outside Terraform, add
the following import block before running the SNOW choice. Omit it for a new
schedule, and transfer state ownership first if another state manages it.

```hcl
import {
  for_each = contains(local.enabled_module_set, "btsgsd-v2v-us-snow") ? {
    existing = "default/BTSGSD-V2V-US-SNOW-warmup"
  } : {}

  to = module.BTSGSD-V2V-US-SNOW[0].aws_scheduler_schedule.warmup
  id = each.value
}
```

The `silence_guard-dev` choice also manages the enabled
`BTSGSD-V2V-US-silence_guard-warmup` schedule in the existing Connect state. It invokes
`BTSGSD-V2V-US-silence_guard` hourly with flexible time window disabled and
`{"warmup":true}`, so the wrapper bypasses guard business logic. It reuses
`BTSGSD-IVA-Lambda-Warmup-Scheduler-Role` with its own inline invoke policy,
a maximum event age of 86400 seconds, and 185 delivery retries.

If this schedule already exists in the `default` group outside Terraform, add
the following import block before running `silence_guard-dev`. Omit it for a
new schedule, and transfer ownership first if another Terraform state owns it.

```hcl
import {
  for_each = local.deploy_connect ? {
    existing = "default/BTSGSD-V2V-US-silence_guard-warmup"
  } : {}

  to = module.silence_guard-dev[0].aws_scheduler_schedule.warmup
  id = each.value
}
```

The `views_lambda` choice creates `BTSGSD-V2V-US-views` in the Connect state. It
replaces the manually created `BTSGSD-Abbvie-views-Dev`: the deployed code is
unchanged (`DescribeContact` poll, 4-second wait), the role may only write its
logs and call `connect:DescribeContact` on the V2V Connect instance, and the
function is associated with that instance. It runs in the V2V Lambda VPC
(`lambda_vpc_id`, `lambda_subnet_ids` and `lambda_additional_security_group_ids`
in `terraform.tfvars`, plus the core Lambda security group), on Python 3.13
with the shared Application Signals layer. It also manages the enabled
`BTSGSD-V2V-US-views-warmup` schedule: hourly, `{"warmup":true}`, a maximum
event age of 86400 seconds and 185 retries, through
`BTSGSD-IVA-Lambda-Warmup-Scheduler-Role`. Deploy `lambda_security_groups` and
`lambda_endpoint_associations` first. The V2V `BTSGSD-V2V-US-Views` flow still
invokes the old function until its Lambda ARN is changed; the old function and
its schedule are not touched by this choice.
The `BTSGSD-V2V-US-ServiceNow_Interaction` choice also manages the enabled
`BTSGSD-V2V-US-ServiceNow_Interaction-warmup` schedule in its existing
`terraform-state/v2v/us-east-1/lambda-servicenow-interaction/terraform.tfstate`
state. It runs hourly with flexible time window disabled, targeting
`BTSGSD-V2V-US-ServiceNow_Interaction` with `{"warmup":true}`. It reuses
`BTSGSD-IVA-Lambda-Warmup-Scheduler-Role` with an inline policy scoped to this
function, a maximum event age of 86400 seconds, and 185 delivery retries.

If this schedule already exists in the `default` group outside Terraform, add
the following import block before running the ServiceNow Interaction choice.
Omit it for a new schedule, and transfer ownership first if another state owns it.

```hcl
import {
  for_each = contains(local.enabled_module_set, "btsgsd-v2v-us-servicenow_interaction") ? {
    existing = "default/BTSGSD-V2V-US-ServiceNow_Interaction-warmup"
  } : {}

  to = module.BTSGSD-V2V-US-ServiceNow_Interaction[0].aws_scheduler_schedule.warmup
  id = each.value
}
```

The `BTSGSD-V2V-US-Nextthink_Handoff` choice also manages the enabled
`BTSGSD-V2V-US-Nextthink_Handoff-warmup` schedule in its existing
`terraform-state/v2v/us-east-1/lambda-nextthink-handoff/terraform.tfstate` state.
It runs hourly with flexible time window disabled and invokes that Lambda
with `{"warmup":true}`. It reuses `BTSGSD-IVA-Lambda-Warmup-Scheduler-Role`
with its own narrowly scoped invoke policy, a maximum event age of 86400
seconds, and 185 delivery retries. The function uses `warmup_wrapper.handler`
with `ORIGINAL_HANDLER=lambda_function.lambda_handler` so scheduled pings skip
the Nexthink authentication and handoff calls. The existing business handler
and required secret-name setting are preserved.

If this schedule already exists in the `default` group outside Terraform, add
the following import block before running the Nextthink Handoff choice. Omit
it for a new schedule, and transfer ownership first if another state owns it.

```hcl
import {
  for_each = contains(local.enabled_module_set, "btsgsd-v2v-us-nextthink_handoff") ? {
    existing = "default/BTSGSD-V2V-US-Nextthink_Handoff-warmup"
  } : {}

  to = module.BTSGSD-V2V-US-Nextthink_Handoff[0].aws_scheduler_schedule.warmup
  id = each.value
}
```

`lex_bot`, `lex_yesno_bot`, and `lex_customer_queue_flow_bot`
now target their respective bots. `cloudwatch_log_group`,
`lex_yesno_log_group` and `lex_it_support_log_group` select their respective log
groups (the last one is `/aws/lex/BTSGSD-V2V-US-IT-Support_Agent`, 30-day
retention, no KMS key, as on `/aws/lex/btsgsd-IT-Support_Agent-dev`). The
`support_agent_tools` choice was removed because that helper module creates
no AWS resources; its output is used by `btsgsd_support_agent`.
The `monitoring` choice deploys `v2v_modules/monitoring` into its own state,
`terraform-state/v2v/us-east-1/monitoring/terraform.tfstate`. It creates the
SNS topic `BTSGSD-V2V-US-alerts` with one email subscription per address in
`monitoring_alert_email_addresses` (each recipient must confirm by email) and
104 CloudWatch alarms that replace the console-built `ALARM-*-dev` alarms. Each
alarm keeps the console name with `-dev` replaced by `-v2v` and watches the V2V
resource mapped to it in `terraform.tfvars` (`monitoring_lambda_alarms`,
`monitoring_contact_flow_alarms`, `monitoring_queue_alarms`), plus the V2V
Connect instance and the AgentCore gateway from
`BTSGSD-V2V-US-AgentCore-DefaultGateway`. Every watched resource is read by
name, so the plan fails if one is missing. Lambda Duration and
ConcurrentExecutions thresholds are 80% of each function's timeout and reserved
concurrency (or of the 1000 account limit). The AgentCore alarms add
`Operation=InvokeGateway` and `Protocol=MCP` to `Resource`, the dimensions the
gateway publishes. Plan and Apply reject changes outside the module and any
deletion or replacement of an alarm or the topic; only email subscriptions may
be replaced. No other choice may change the monitoring resources. The console
alarms and `AbbVie_alerts` are not touched.

`btsgsd_support_agent` deploys `BTSGSD-V2V-US-SupportAgent` and its prompt
with the awscc provider (`awscc_wisdom_ai_prompt`, `_ai_prompt_version`,
`_ai_agent`, `_ai_agent_version`); there is no CloudFormation stack, so tool
schemas keep their booleans and numbers. Its Retrieve, Complete and Escalate
tools are copies of the dev `btsgsd-SupportAgent` tools in
`v2v_modules/connect_ai_agent/assets/tools`, after the three gateway tools.
Retrieve pins the V2V assistant and a new `awscc_wisdom_assistant_association`
between that assistant and the existing knowledge base
`dev_support_ai_knowledge_base_id` (no knowledge base is created). After
`btsgsd_support_agent` or `connect` applies, the pipeline runs
`scripts/verify_v2v_support_agent_tools.py`, which reads the
`btsgsd_support_agent` output and fails if any published field of the three
tools differs from the repository copies. Run `destroy_support_agent_stack`
once before the first awscc apply; any other plan that would still delete the
old stack is refused, because the new agent and prompt reuse its names. The
`btsgsd_support_agent` choice also targets
`terraform_data.dev_ai_admin_security_profiles[0]`, so the new agent gets the
Admin security profile in the same run.

The `btsgsd-Main-IB-Flow` choice sets the flow's assistant, AI agent version and
IT Support Lex alias to the V2V ones: `module.btsgsd_support_agent` outputs and
the `btsgsd-alias-dev-sso` alias of `BTSGSD-V2V-US-IT-Support_Agent`, looked up
by name with `scripts/resolve-lex-bot-alias.py` (or set
`main_ib_it_support_bot_alias_arn`). The plan fails if a dev assistant, agent,
Lex bot or instance ID remains in the flow. The `lex_bot` choice configures the
IT Support bot with the V2V assistant and instance, and the SNOW and
ServiceNow Interaction choices allow the V2V instance and every AI agent on the
V2V assistant; these three states read the assistant from the
`BTSGSD-V2V-US-ai-domain` stack and the instance by alias.

Use `btsgsd_support_agent_tools_access` to grant the existing Connect `Admin`
security profile access to the three configured MCP tools. This separate choice
reads the existing gateway CloudFormation stack and takes the agent from
`module.btsgsd_support_agent`, and assigns Admin to the agent's unversioned ARN
and current numeric published-version ARN. Existing Admin associations and
complete MCP tool permissions are skipped. It does not deploy the gateway; the
gateway stack and the registered Connect MCP integration must already exist. Existing application/tool grants and other
attached security profiles are retained. The original `btsgsd_support_agent`
choice deploys the agent and prompt without running this grant.
The access choice uses the existing Connect state. If the earlier in-module
grant was applied, its marker may remain until a complete group plan removes
it. That hook has no destroy provisioner, so removing its marker does not
revoke existing AWS grants. The new choice manages its own grant marker.
The deployment identity needs `connect:ListSecurityProfiles`,
`connect:ListSecurityProfileApplications`, `connect:UpdateSecurityProfile`,
`connect:ListEntitySecurityProfiles`, `connect:AssociateSecurityProfiles`, and
`cloudformation:DescribeStacks` for the gateway stack.

The IT Support `lex_bot` choice looks up the Q in Connect built-in intent
signature for each configured locale before changing any intents. The pipeline's
AWS deployment role needs `lex:ListBuiltInIntents`; this is separate from the
bot's execution role. If a locale does not return the intent, Apply stops with
the locale name so its availability can be resolved before retrying. The script
uses the exact signature returned by AWS and follows all response pages.

Plan builds the file-based Connect Lambda ZIPs and saves every deployment
ZIP under `metadata` in the plan artifact, including packages produced by
Terraform's archive provider. Apply restores the exact ZIP bytes before
validating and applying the saved plan. The plan context includes the commit,
region, backend key, and selected choice.

State paths and Terraform module addresses are preserved. No state migration
is needed for this selector change. Prerequisites owned by other states must
already exist, including IAM roles, the Lambda code-signing configuration,
and configured Connect dependencies. The existing AWS OIDC pipeline variable
is still required.

The `BTSGSD-V2V-US-SurveyFlow` choice deploys the 43-action Yes/No
survey and voicemail flow. Deploy `lex_yesno_bot` first: the flow reads its
`lex_yesno_alias_arn` output from the existing `lex_bot` state unless
`lex_yesno_bot_alias_arn` is explicitly supplied in the Connect configuration.
The survey table, voicemail module and timestamper come from the Connect
configuration. No source-environment IDs or template placeholders are deployed.

Scoped choices use Terraform resource targeting. HashiCorp recommends
separate configurations for routine independent lifecycles; targeting can
leave outputs or other pending changes incomplete. Review each plan and run
a complete group plan when its required inputs are available to check for
remaining changes. See the
[Terraform targeting documentation](https://developer.hashicorp.com/terraform/cli/commands/plan#resource-targeting).
