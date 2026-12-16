# Overlap check: prod Lambda PR vs. the prod-us promotion layers

> **Status (third round):** the Lambda PR is abandoned and merged into `Feature_Amit_Prod_Staging_Migration`.
> - **Fixed in this branch:** problems 1, 2, 4, 5 and 6 below (see `PHASE2_CHANGES.md` section 8).
> - **Handled by the pipeline:** problem 3 (order), through stages L02c and L08v.
> - **The table below** still describes who creates what. "Lambda PR" now means `environments/prod-us/prod_lambda.tf` in this branch.

## Which branch is the Lambda PR
- **Checked:** after `git fetch --prune`, every remote branch with commits after `origin/main` (a6b7763) that touches `modules-prod/` or `environments/prod-us/`.
- **`origin/feature_branch`: the Lambda PR.** One commit, f97ec9b "update the code of lambda" (2026-12-07). It adds `environments/prod-us/prod_lambda.tf` (all 17 Lambdas), `prod_lambda_inputs.tf` and `environments/prod-us-lambda-core/`. It also edits `environments/prod-us/providers.tf` and the Lambda modules' zip paths, and **deletes `prod-us-pipelines.yml`**.
- **`origin/feature_test`: not a Lambda PR.** In prod it changes only `.terraform.lock.hcl`, `prod_inputs.tf` and `modules-prod/lex_bot/resolve_alias.py`. It also deletes about 590 webapp files. It creates nothing in the table below.

I could not list the PRs themselves: there is no `gh` or `az` CLI here. The branch was found from git alone.

## Resources compared
Every resource the Lambda PR's modules create, apart from the `aws_lambda_function` resources, compared with our layers. All names are prod names (prefix `BTSGSD-PROD-US`).

**Columns:**
- **Lambda PR creates it?** Which module in the PR creates it.
- **We create it?** Which of our layers creates it.
- **Action:** what happens to our side.

| Resource | Lambda PR creates it? | We create it? | Action |
|---|---|---|---|
| **Voicemail stack (PR `module "voicemail"` → `modules-prod/voicemail`)** | | | |
| S3 buckets `btsgsd-prod-us-voicemail-recording` and `btsgsd-prod-us-voicemail-transcript`, with ownership, public-access block, ACL, versioning, SSE, EventBridge notification, lifecycle `V2VDeletePolicy` and bucket policy | Yes. **With Object Lock on** (`main.tf:69`) | Yes: L02a `voicemail_storage`, same names, no Object Lock | **Switched to lookup** (ours off). See problem 1. |
| KMS keys and aliases (voicemail, kinesis) | Yes | Yes: L02a `voicemail_storage` | **Switched to lookup** |
| Kinesis stream `…-voiceMail` | Yes | Yes: L02a `voicemail_storage` | **Switched to lookup** |
| Connect storage configs CTR and AGENT_EVENTS → Kinesis | Only if `associate_ctr_stream` / `associate_agent_events_stream` are true (PR default **false**) | Yes: L02a (default true) | **Switched to lookup.** See problem 2. |
| IAM role `…-voicemail-lambdaRole`, policy `…_customerManaged`, attachment | Yes | Only if `voicemail_create_lambda_role` is set (default: looked up) | Lookup (already) |
| Lambda layer `…-VMX3-Python-Layer` | Yes | Only if `voicemail_create_vmx3_layer` is set (default: looked up) | Lookup (already) |
| Event source mapping Kinesis → RecordingProcessor | Yes | Only if `voicemail_create_recording_processor_mapping` is set (default off) | Lookup (already) |
| EventBridge rules `…-voicemail-PackagerRule`, `TranscriberRule`, `TranscribeErrorHandlerRule`, plus their targets | Yes | Yes: L05b `voicemail_events` | **Switched to lookup** |
| Lambda permissions: EventBridge → Packager, Transcriber, TranscribeErrorHandler; S3 → Transcriber, Packager | Yes | Yes: L05b `voicemail_events`, same statement IDs | **Switched to lookup** |
| Lambda permission and Connect association: VoicemailTimestamper, GuidedPresigner | Yes | Yes: L09 `voicemail_connect` | **Switched to lookup** |
| Voicemail Task View, VMX3_Basic_Task_Flow, VMX3_Guided_Task_Flow, VMX3_Main_VM_Module | Yes. The Packager's `default_guided_task_flow` points at **its own** task flow | Yes: L09 `voicemail_connect` | **Switched to lookup.** Our old TODO about the Packager setting is gone. |
| **Other Lambda modules** | | | |
| Log groups `/aws/lambda/<function>` (one per Lambda) | Yes | No. Ours are `/aws/connect/…-ai-agent-logs` and `/aws/lex/…-yesNo`, `/aws/lex/…-customerQueueFlowBot` | None. No clash. |
| IAM execution roles: silence_guard, ServiceNow_Interaction, UpdateSessionAttributes, CTR-Survey, connect-daily-ctr-export, connect-daily-ctr-consolidation, plus the consolidation scheduler role | Yes | No | None. **Order:** L02b `iam-ctr` attaches our policy to the two CTR roles, so the PR must be applied before L02b. |
| Roles for SNOW, Nextthink, lex yesNo, lex callback, queue metrics, warm-up | No. The PR looks them up by name (`prod_lambda.role_names`) | No | None. They must already exist. |
| Inline role policies (logging, execution, `lambda_access`, `warmup_scheduler_invoke`, `scheduler_invoke`); attachments for VPC access, X-Ray and Application Signals telemetry | Yes | No. `iam-ctr` adds a separate managed policy, `…-ctr-reporting-policy` | None. Different resources. Access may overlap, which is harmless. |
| EventBridge Scheduler warm-up schedules: SNOW, ServiceNow_Interaction, silence_guard, UpdateSessionAttributes, Nextthink_Handoff | Yes | No | None. This confirms our L05b note. |
| Scheduler schedules: CTR-Survey and ctr-export daily export, ctr-consolidation | Yes | No | None |
| Connect permission and association: silence_guard, UpdateSessionAttributes (`AllowAmazonConnect`) | Yes | No (we only look the Lambdas up) | None |
| Connect permission on SNOW (`connect-<instance id>`) | Yes. No association. | Yes when D2 is on: L12c Main-IB-Flow adds `AllowConnectMainInboundPhoneLookup-<id>` **and** the association | **Keep ours.** The statement IDs differ, so nothing clashes. Ours is needed because it also creates the association, which the PR does not. The extra permission is harmless. |
| Bedrock AgentCore permission on SNOW and ServiceNow_Interaction | Yes | No (our `agentcore_gateway` creates no Lambda permissions) | None |
| Lex permission on lex-yesNo and lex-QueueFlow-Callback (`AllowLexV2Invocation`) | Only if `prod_lambda.lex.*_alias_arn` is set (default null) | Yes: L06 `lex_bot` alias, `AllowLex-<alias>` | **Keep ours.** The alias ARN exists only after L06 creates the bot, so ours is the one that can be created at the right time. Ask the PR to leave `lex.*_alias_arn` null. If set, both statements just co-exist. |
| Connect permission and association: conversionOfQueueMetrics | No | Yes: L05b `queue_metrics_connect` | Keep ours |
| Lambda runtime management configs, `time_sleep` waits | Yes | No | None |
| Lambda core security group (`environments/prod-us-lambda-core`) | Yes (state key `prod-us/terraform.tfstate`) | No. D8 only looks up the endpoint SG. | None |
| Inputs the PR expects to already exist: queueInfo table, reporting bucket and KMS key | No | Yes: L02a | None. **Order:** our L02a must be applied before the PR's queue-metrics and CTR Lambdas. |

**How the switch to lookup works.** A new input, `voicemail_stack_owner`, defaults to `"lambda_pr"`. While it does, `voicemail_storage`, `voicemail_events` and `voicemail_connect` have `count = 0`. Their pipeline stages (L02a, L05b, L09) then plan "no changes" and are skipped. Later layers already find the voicemail stack by name: the VMX3 flow module (L12a), the timestamper Lambda, and the alarms (L13). Setting the input to `"promotion"` turns our modules back on. That only works if the PR stops creating the same resources.

## Problems that switching to lookups does not fix (for the Lambda PR owner)
1. **Object Lock.** The PR's voicemail buckets set `object_lock_enabled = true` (`modules-prod/voicemail/main.tf:69`). Our scope says never enable it.
   - Object Lock can't be turned off after a bucket exists.
   - **Ask:** set it to false before the first apply.
   - If the PR keeps Object Lock, set `voicemail_stack_owner = "promotion"` and remove the voicemail stack from the PR instead.
2. **Kinesis streaming is off by default in the PR.** `associate_ctr_stream` and `associate_agent_events_stream` default to false in the PR, so voicemail gets no contact records. **Ask:** set both to true, unless prod already streams to another Kinesis stream (Connect allows one per type).
3. **Order between the two efforts.**
   - The PR's voicemail module takes the VM queue (our L07) and PROMPT-DATATABLE (our L08) as inputs.
   - Our L12a (CustomerQueueFlow uses the VMX3 module) and L13 (voicemail alarms) need it.
   - The other PR Lambdas need our L02a: the queueInfo table and the reporting bucket.
   - The lex Lambdas must exist before our L06, and the CTR roles before our L02b.
   - **Order:**

     | Step | What |
     |---|---|
     | 1 | Our L02a |
     | 2 | PR Lambdas, except voicemail |
     | 3 | Our L02b to L08 |
     | 4 | PR `voicemail` |
     | 5 | Our L09 to L13 |
4. **The PR links to the Connect instance module directly.** It uses `module.connect_us_east_1[0].instance_arn` (`prod_lambda.tf`). Plans are targeted (`-target`) and each module has its own state file. Planning the SNOW, silence_guard, UpdateSessionAttributes, CTR or voicemail module would pull `module.connect_us_east_1` into that module's state, and plan to create the instance again. **Ask:** look the instance up by alias instead, as our layers do (`data.aws_connect_instance.prod` → `local.prod_instance_arn`).
5. **`var.prod_lambda` has no default** and must not be null. Once the PR is merged, *every* plan in `environments/prod-us` stops with "No value for required variable" until a value is supplied. That includes ours, though `terraform validate` still passes. **Ask:** the PR adds the (non-secret) values to `prod-us.auto.tfvars` or the S3 inputs file.
6. **Merge conflicts with our branch.**
   - **`prod-us-pipelines.yml`:** the PR deletes it, and we changed it.
   - **The PR's deploy path:** without that file, the PR's only route is `prod-pipelines.yml`, which we now block for prod-us.
   - **`environments/prod-us/providers.tf`:** both sides add the same providers and `provider "awscc" { alias = "us_east_1" }`. Keep one copy (ours, which also has the unaliased defaults), otherwise Terraform reports a duplicate provider.
   - **Agree on:** which pipeline deploys the Lambdas before either side merges.
