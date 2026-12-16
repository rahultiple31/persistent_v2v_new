# prod-us promotion: discovery report (Phase 1)

Date: 2026-12-07. Source: local checkout of `BTSGSD-Infrastructure` at `a6b7763` (same as `origin/main` at the last fetch).

How this was produced: by reading files and local git history only. No Terraform, AWS or network commands were run. Terraform, the AWS CLI and Python are not installed on this machine, so nothing here has been through `terraform validate` or `plan`. Anything that depends on what exists in AWS is marked **UNKNOWN**.

Glossary:
- A **root module** is a folder where `terraform init` runs.
- **State** is Terraform's record of what it created, stored as a file in S3.
- A **choice** is one value of the pipeline's `targetModule` dropdown.

---

## A. Repo map: Terraform root modules

| Root (where `terraform init` runs) | What it deploys | AWS account | State backend (bucket / key) | Pipeline |
|---|---|---|---|---|
| `environments/v2v-dev` | The full V2V contact centre in dev: Connect config, 14 Lambdas, 3 Lex bots, contact flows, data tables, Q in Connect AI agent, AgentCore gateway, voicemail, reporting, monitoring (50 module blocks, ~4,000 lines) | dev `518902362956` | `bts-cloud-terraform-tfstate` / `terraform-state/v2v/us-east-1/<group>/terraform.tfstate`. There are 20 groups, e.g. `connect` (49 choices), `lex_bot`, `code-signing`, `cloudwatch_log_group`, `dynamodb`. Mapping is in `scripts/terraform-target-v2v.sh`. | `v2v-azure-pipeline.yml` |
| `environments/v2v-resources-dev` | V2V web app hosting: ECR, ECS, ALB, WAF, DNS, IAM, networking, CloudWatch, SSM | dev | Hard-coded in `providers.tf`: `bts-cloud-terraform-tfstate` / `terraform-state/V2V-poc/terraform.tfstate` | `v2v-azure-pipeline.yml`, `proxy_backend/CICD/azure-cicd.yml` |
| `environments/dev-sso-env` | Dev SSO extras: the **dev** Lambda core and internet security groups, fr_CA Lex locales, an AgentCore gateway | dev | `bts-cloud-terraform-tfstate` / `terraform-state/dev/us-east-1/dev-sso-env/terraform.tfstate` | `dev-sso-pipelines.yml` |
| `environments/prod-us` | **Today:** only the prod Connect instance (`module.connect_us_east_1`) and the Lambda endpoint security group (`module.lambda_security_groups`) | prod `142737100710` | `terraform-tfstate-production-1-bucket-10232` / `terraform-state/prod/us-east-1/<choice>/terraform.tfstate`; the core-SG choice uses `prod-us/terraform.tfstate` | `prod-us-pipelines.yml` (and also `prod-pipelines.yml`, see E) |
| `environments/prod-eu` | Connect instance only (eu-central-1) | prod | `terraform-tfstate-production-1-bucket-10232` / `terraform-state/prod/eu-central-1/<module>/terraform.tfstate` | `prod-pipelines.yml` |
| `environments/prod-ap` | Connect instance only (ap-southeast-1) | prod | same bucket / `terraform-state/prod/ap-southeast-1/<module>/terraform.tfstate` | `prod-pipelines.yml` |
| `environments/.prod-us-pipeline` (created at run time) | A temporary copy of `environments/prod-us` that `prod-us-pipelines.yml` builds on each run | prod | as prod-us | `prod-us-pipelines.yml` |

Module libraries (these are not roots):
- `v2v_modules/` holds the dev modules.
- `modules-prod/` holds prod copies of almost every V2V module, with PROD names, a `lambda_vpc` variable, and no dev VPC IDs.
- `v2v-resource-modules/` is used by `v2v-resources-dev`.

All backends use S3 with `use_lockfile = true`. Locking is a lock file in the same bucket, so **no DynamoDB lock table is needed** (requires Terraform 1.10 or newer; the pipelines pin 1.10.0 and 1.10.5).

---

## B. Environments: how dev and prod are selected today

**v2v-dev**
- Folder: `environments/v2v-dev`, plus the checked-in `terraform.tfvars`.
- The pipeline picks a state group from the choice and passes `-var=enabled_modules=["<group>"]`.
- Every module has a `count = contains(local.enabled_module_set, "<group>")` switch.
- Each group has its own state file.

**prod-us**
- `prod-us-pipelines.yml` copies `environments/prod-us` to a temp folder.
- It downloads `prod-us.tfvars.json` from S3 (the location is in the `PROD_US_TF_INPUTS_S3_URI` pipeline variable, with several fallback paths).
- It runs `terraform plan -target=module.<choice>` into that choice's own state file.

There are no Terraform workspaces and no Azure DevOps variable groups. Secrets are per-pipeline variables (see E).

**Does a prod-us config exist?** Only partly.
- Commit `24f3add` (2026-12-07) deleted about 1,500 lines from `environments/prod-us`: the Lex, Lambda, foundation, Connect, AI, data-table, reporting, voicemail and inputs files.
- Commits `c4d27f4` and `8e2caf7` later re-added only the endpoint security group.
- The old files are still in git (`git show 24f3add^:environments/prod-us/<file>`). They are a useful reference but **not** a working base: they used undefined values such as `local.prod_survey_table_id` and `var.prod_us_prod.main_queue_name`, so they would not have planned.

**What is missing for prod-us:**
1. About 45 module blocks. Prod copies of the modules exist in `modules-prod/`, but nothing in the prod-us root calls them.
2. Providers. `providers.tf` declares only `aws`; the modules also need `awscc`, `archive`, `external` and `time`.
3. Input variables. The S3 JSON is still renamed into `prod_us_prod` and `prod_runtime_settings` (`prod-us-pipelines.yml:317-321`), but those variables are no longer declared.
4. Shared lookups: Connect instance by alias, AI domain stack, core security group, code-signing ARN.
5. Lambda packaging. v2v uses `scripts/v2v-lambda-packages.py`; prod has nothing equivalent.
6. A prod design for the survey/prompt data table.
7. Pipeline choices for several resources (see E).

---

## C. Dependency layers

Each layer depends only on lower layers. Names are the **prod-us** choice names; *(new)* means the choice or module doesn't exist yet.

0. **Must already exist** (created by other teams or by hand):
   - prod VPC `vpc-09bc9df5afda11bbb` and its two app subnets, plus the VPC interface endpoints (secretsmanager, transcribe, connect, wisdom, lambda)
   - KMS alias `alias/IAI`
   - existing IAM roles that modules look up by name (yesNo, queue-callback, queue-metrics, SNOW, Nexthink, `BTSGSD-IVA-Lambda-Warmup-Scheduler-Role`)
   - ServiceNow and Nexthink secrets
   - claimed phone numbers
   - the Q in Connect knowledge base, plus Bedrock model access for `global.anthropic.claude-sonnet-5` and `amazon.nova-2-sonic-v1:0`
   - the MOH `.wav` file in S3, and the Connect recordings bucket
   - `prod-us.tfvars.json` in S3
1. **Network:**
   - `lambda_core_security_group`
   - `lambda_security_groups` *(new choice; also needs the core-SG egress rules, which no module owns today)*
   - `lambda_endpoint_associations` *(new)*
2. **Foundation:**
   - `code-signing` *(new: signer profile and code-signing config)*
   - `dynamodb` *(new: queueInfo table)*
   - `s3_connect_reporting` *(new)*
   - `cloudwatch_log_group` *(new: Lex and AI-agent log groups)*
   - `s3_prod`, `ssm_prod`
3. **Connect instance:** `connect_us_east_1`
4. **AI domain:** `ai_domain` *(new choice: the Q in Connect assistant stack)*
5. **Lambdas:**
   - `lex_yesno`, `lex_queueflow_callback`
   - `conversion_of_queue_metrics` (+ its Connect permission and association)
   - `BTSGSD-PROD-US-UpdateSessionAttributes`, `silence_guard-prod`, `views_lambda`
   - `BTSGSD-PROD-US-SNOW`, `BTSGSD-PROD-US-ServiceNow_Interaction`, `BTSGSD-PROD-US-Nextthink_Handoff`
   - `lambda-ctr-survey`, `lambda-connect-daily-ctr-export`, `lambda-connect-daily-ctr-consolidation`
   - then `iam-ctr`, which attaches to the CTR Lambda roles
6. **Lex bots:** `lex_yesno_bot`, `lex_customer_queue_flow_bot`, `lex_bot` (IT Support; needs layer 4)
7. **Connect configuration:**
   - `connect_queue`
   - `outbound_whisper_flow`
   - the transfer-to-customer-queue flow *(no prod module; decision needed)*
   - `agent_to_agent_transfer_flow`
   - `connect_resources` (likely needs two applies)
   - `external_vms`
8. **Data tables:** `prod_connect_data_tables` (routing, blocker), survey/prompt table *(new design)*
9. **Voicemail:** `voicemail`
10. **AI agent:**
    - `agentcore_gateway` (two applies, to set the audience)
    - `connect_Integrations`
    - `btsgsd_support_agent`
    - `btsgsd_support_agent_tools_access` and the admin security profiles *(new choice)*
11. **Views:** `connect_views`, Customer Information view *(new choice)*, then `abbvie_views`
12. **Contact flows:** `aiagent_survey_flow`, `customer_queue_flow`, then `btsgsd-Main-IB-Flow`
13. **Monitoring:** `monitoring` (alarms on everything above, found by name)

```mermaid
flowchart TD
  L0["0 Pre-existing: VPC/subnets/endpoints, KMS alias/IAI, IAM roles, secrets, phone numbers, KB, Bedrock access, MOH wav, tfvars JSON"]
  L1["1 Network: core SG, endpoint SG + egress, endpoint associations"]
  L2["2 Foundation: code signing, queueInfo DynamoDB, reporting S3, log groups, s3_prod, ssm_prod"]
  L3["3 Connect instance"]
  L4["4 Q in Connect AI domain"]
  L5["5 Lambdas (Lex hooks, queue metrics, session attrs, silence guard, views, SNOW/ServiceNow/Nexthink, CTR) + iam-ctr"]
  L6["6 Lex bots: yesNo, customerQueueFlow, IT Support"]
  L7["7 Connect config: queue, whisper/transfer flows, connect_resources, external VMs"]
  L8["8 Data tables: routing, blocker, survey/prompt"]
  L9["9 Voicemail (VMX3)"]
  L10["10 AI agent: AgentCore gateway, integrations, support agent, tools access"]
  L11["11 Views"]
  L12["12 Contact flows: survey, customer queue, Main IB"]
  L13["13 Monitoring"]
  L0 --> L1 --> L2 --> L3
  L3 --> L4
  L2 --> L5
  L3 --> L5
  L4 --> L5
  L5 --> L6
  L4 --> L6
  L3 --> L7
  L3 --> L8
  L7 --> L9
  L8 --> L9
  L5 --> L10
  L4 --> L10
  L5 --> L11
  L6 --> L12
  L7 --> L12
  L8 --> L12
  L9 --> L12
  L10 --> L12
  L11 --> L12
  L12 --> L13
```

**Hidden dependencies.** These links exist only as a name lookup, so Terraform won't warn you if the order is wrong:
- The voicemail flow module (by name) must exist before `customer_queue_flow`.
- The IT Support Lex alias (by name) must exist before `btsgsd-Main-IB-Flow`.
- The callback queues and the `MOH_30SEC` prompt must exist before `customer_queue_flow`; its plan-time script looks them up.

---

## D. Hard-coded dev values

The prod path should use the `modules-prod/` copies. These are already clean of dev VPC, subnet and security-group IDs; what is left is listed under D2. D1 lists the dev values that each need a **prod equivalent supplied as an input**, and D3 lists dev-only modules with no prod copy yet. Personal email addresses are given by file and line only.

### D1. v2v-dev values that need a prod equivalent

| File | Line | Value type | Suggested fix |
|---|---|---|---|
| environments/v2v-dev/terraform.tfvars | 1 | `environment = "dev"` | prod-us already validates `environment == "prod"` |
| environments/v2v-dev/terraform.tfvars | 4, 90-92 | Name prefix `BTSGSD-V2V-US`, app name, SSM hierarchy `/BTSGSD-V2V-US/` | Variables: `BTSGSD-PROD-US`, `/BTSGSD-PROD-US/` |
| environments/v2v-dev/terraform.tfvars | 7 | Code-signing config ARN in account 518902362956 | Variable, set from the layer-2 `code-signing` output (prod ARN) |
| environments/v2v-dev/terraform.tfvars | 10, 82 | Connect alias `btsgsd-dev-v2v-poc-us-east-1` and its URL | Data source `aws_connect_instance` by alias `btsgsd-prod-us-east-1` (from `modules-prod/connect-us`) |
| environments/v2v-dev/terraform.tfvars | 15-16, 216 | Personal email addresses (admin user, alarm subscriber) | Prod values in the S3 tfvars JSON |
| environments/v2v-dev/terraform.tfvars | 18, 174 | Queue names containing `DEV SSO` / `V2V` | Variables with PROD names |
| environments/v2v-dev/terraform.tfvars | 20, 196 | Phone number (outbound and external VM) | Prod claimed numbers (variable) |
| environments/v2v-dev/terraform.tfvars | 23-37 | UUIDs of existing dev queue, flows and quick connects | Name lookups, or layer outputs passed in as variables |
| environments/v2v-dev/terraform.tfvars | 56, 109 | Dev bucket `btsgsd-v2v-us-atsgsd-dev-us-east-1-ai-agent` (MOH prompt, AI template) | Prod bucket (variable); upload MOH wav (layer 0) |
| environments/v2v-dev/terraform.tfvars | 60-71 | Flow dependency-name map, including 2 queue ARNs in dev instance `c227a737…` | Prod map (old version in `24f3add^:prod_inputs.tf:124-151`, plus the missing survey-table entry) |
| environments/v2v-dev/terraform.tfvars | 103-120 | `dev_ai_*` settings and knowledge base ID `4dbc482c-…` | Prod knowledge base ID (variable) |
| environments/v2v-dev/terraform.tfvars | 179-180 | Voicemail queue and beep prompt ARNs in dev instance `bcc989e5…` | Look up by name after layer 7 |
| environments/v2v-dev/terraform.tfvars | 184 | Connect recordings bucket `amazon-connect-e9a2e832a017` | Prod instance's bucket (variable) |
| environments/v2v-dev/terraform.tfvars | 202 | Lex alias ARN in 518902362956 | Remove; the prod Lex alias module grants the permission itself |
| environments/v2v-dev/terraform.tfvars | 204-210 | Dev VPC, subnets, SG `sg-0e77977e08fb0dedb` | Already in prod-us tfvars (`vpc-09bc9df5afda11bbb` and 2 subnets); SG by name lookup |
| environments/v2v-dev/terraform.tfvars | 215-260 | Alarm labels `-dev` / `DEV-SSO` | Prod labels (variable) |
| environments/v2v-dev/terraform.tfvars | 95, 97 | Nova Sonic model `amazon.nova-2-sonic-v1:0`, Bedrock region `us-east-1` | Same values are fine for prod-us (validated as us-east-1 in `v2v.tf:44`); confirm model access in prod |
| environments/v2v-dev/main.tf | 188, 201 | Dev VPC ID | `var.prod_us_lambda_vpc_id` |
| environments/v2v-dev/main.tf | 643-645 | 3 Lambda ARNs in 518902362956 (AgentCore targets) | `aws_lambda_function` data sources by prod name |
| environments/v2v-dev/main.tf | 681 | Bucket `btsgsd-v2v-us-intent-kb` | Variable (only if the intent KB is needed in prod) |
| environments/v2v-dev/main.tf | 730, 775 | Connect instance ARN `bcc989e5…` (Lex aliases) | Data source `aws_connect_instance` |
| environments/v2v-dev/main.tf | 854 | `BTSGSD-DEV-US-LAMBDA-core-sg` | `BTSGSD-PROD-US-LAMBDA-core-sg` |
| environments/v2v-dev/variables.tf | 613, 667 | LATAM queue default; code-signing regex pinned to 518902362956 | Prod variables |
| environments/v2v-dev/imports.tf | 5 | Import ID with dev instance | **Do not copy to prod** |
| environments/v2v-dev/survey_flow_dependencies.tf | 3-13 | `terraform_remote_state` on the dev bucket and key | See F |
| environments/v2v-dev/metadata/contact-flows/BTSGSD-VoicemailFlow.json | 226, 410 | Lambda ARNs in a **third account** `925529666915` (us-west-2) | Confirm with the flow owner; substitute or remove |
| v2v_modules/abbvie_views/assets/abbvie_views.json | 312 | Dev Lambda ARN | The prod copy already uses a `__VIEWS_LAMBDA_ARN__` token |

### D2. Values still hard-coded in the prod copies (`modules-prod/`)

| File | Line | Value type | Suggested fix |
|---|---|---|---|
| modules-prod/btsgsd-Main-IB-Flow/assets/BTSGSD-Main-IB-Flow.json | 94, 102, 612, 1407, 1579, 1613, 1622, 1643, 1645 | Dev Q in Connect, Lex alias and flow ARNs | Already replaced at plan time and guarded by a precondition. Confirm the prod phone number in the same file. |
| modules-prod/customer_queue_flow/assets/BTSGSD_Abbvie_CustomerQueueFlow.json | 688, 891, 990, 1413, 1529, 1548 | Dev prompt, Lex alias and callback queue ARNs | Replaced by name at plan time; add the prod survey-table mapping |
| modules-prod/lambda-snow-btsgsd-prod/scheduler.tf, lambda-servicenow-interaction/scheduler.tf, lambda-nextthink-handoff/scheduler.tf | 2 | Role name `BTSGSD-IVA-Lambda-Warmup-Scheduler-Role` | Make it a variable (the other 3 Lambdas already take it); confirm it exists in prod |
| modules-prod/lambda_security_groups/main.tf and modules-prod/v2v-foundation/main.tf | 7 and 36 | Both create `BTSGSD-PROD-US-LAMBDA-endpoint-sg` | Keep one owner (retire `v2v-foundation`) |

### D3. Dev modules with no prod copy yet

Each needs a prod copy with names and IDs as variables:
- `lambda_endpoint_associations`: dev SG name and VPC defaults
- `signing_profile`: name `BTFSD_V2V_US`
- `code_signing_config`
- `s3_connect_reporting`: bucket name default. **Turns on S3 Object Lock, which can never be switched off.**
- `s3_intent_kb`: also turns on Object Lock
- `dynamodb`
- `cloudwatch_log_group`
- `v2v_modules/lex_bot/configure_it_support.py:50` refuses any account other than 518902362956. Use the `modules-prod/lex_bot` version, which doesn't have that check.

### Secrets scan

No real secrets found. The pattern hits are test fixtures only:
- `proxy_backend/test/tls.test.js:37` is a regex assertion, not a key.
- `v2v_modules/lambda-nextthink-handoff/tests/test_handler.py:60` and `v2v_modules/lambda-snow-btsgsd-dev/tests/test_handler.py:27` contain mock secret payloads used in unit tests.

Values were not printed. The pipelines read the OIDC role ARNs from secret pipeline variables.

---

## E. Current pipelines

| Pipeline | Root | Stages / jobs | Auth | Approvals |
|---|---|---|---|---|
| `prod-us-pipelines.yml` (BTSGSD-Prod-US-Infrastructure) | staged copy of prod-us | `TerraformPlan` (1 job), then `Terraformapply` (`ManualValidation@1` server job, then a deployment job on Azure DevOps environment **`prod-us`**) | Azure DevOps OIDC token, then AWS `AssumeRoleWithWebIdentity` using the secret pipeline variable `AWS_PROD_OIDC_ROLE_ARN`. No service connection. Account must be `142737100710`. | Manual approval every run, plus any checks configured on the `prod-us` environment (UNKNOWN; configured in the Azure DevOps UI) |
| `prod-pipelines.yml` (BTSGSD-Prod-Infrastructure) | `environments/<prod-us/eu/ap>` | `plan` (runs fmt, checkov, plan of the **whole** root), then `apply` on environment `prod` | Same OIDC method | Environment `prod` checks (UNKNOWN) |
| `prod-terraform-stages.yml` | — | Stage template. **Not referenced by any pipeline** (orphan). | — | — |
| `v2v-azure-pipeline.yml` | v2v-dev / v2v-resources-dev | Plan, then Apply | OIDC, `AWS_DEV_OIDC_ROLE_ARN` | None |
| `dev-sso-pipelines.yml` | dev-sso-env | Plan, then Apply (environment `dev`) | OIDC | `dev` environment |
| `asbuilt-pipeline.yml` | docs | Uses the AWS service connection `BTSGSD-AsBuilt-AWS` | Service connection | — |

Every pipeline: `trigger: none`, and the plan only runs when the branch is `refs/heads/main`. **Changes must be merged to `main` before they can be planned.**

**Why today's process forces a few pieces at a time:**
1. **One choice per run.** `targetModule` is a single dropdown, and each run plans one `-target=module.<choice>` into one state file. Twelve-plus layers means dozens of separate runs, each with its own manual approval.
2. **Order isn't automatic.** Modules find each other by name lookups (data sources). A lookup fails at plan time if the earlier layer hasn't been applied, so people have to run choices by hand in the right order.
3. **New states are refused.** `prod-us-pipelines.yml:231-245` stops if the state file doesn't exist. Only `s3_prod` is allowed a first run, so every other new choice fails until someone creates its state.
4. **No packaging step for prod.** Lambda zips that v2v builds with a script have no prod equivalent.
5. **The prod-us root is mostly empty**, so most choices have nothing to deploy (B).
6. **Two pipelines share the same prod state keys.** `prod-pipelines.yml` plans the **entire** prod-us root, with no `-target`, into `terraform-state/prod/us-east-1/<module>/terraform.tfstate`, the same key pattern as `prod-us-pipelines.yml`. Running it for prod-us would try to put the Connect instance into every module's state. **Recommend blocking prod-us in `prod-pipelines.yml`.**

---

## F. Cross-module links: will each work for prod-us?

| Link | Where | Works for prod-us? | Fix |
|---|---|---|---|
| `terraform_remote_state "survey_lex"` | v2v-dev `survey_flow_dependencies.tf:3-13` | **No.** It points at the dev bucket and key `terraform-state/v2v/us-east-1/lex_bot`. | Resolve the Yes/No alias by name with the existing `scripts/resolve-lex-bot-alias.py` (`data "external"`), or read remote state from prod key `terraform-state/prod/us-east-1/lex_yesno_bot/terraform.tfstate` (needs a root output there) |
| Direct module references (`module.connect_us_east_1[0].instance_arn` and others) | v2v-dev `flow_inputs.tf:3` and ~20 other places; old prod root too | **No.** Each prod choice is its own state, so a reference to another choice's module pulls it into that state. The prod `connect-us` module *creates* the instance, so this would mean duplicate creates. | Replace with data sources (by alias or name) or variables |
| `data "aws_connect_instance"` (by alias) | 6 modules + v2v-dev root | Yes, once the alias is the prod one | Input `btsgsd-prod-us-east-1` |
| `data "aws_security_group"` (by name) | prod `lambda_security_groups`, views, Lambdas | Yes, after layer 1 | — |
| `data "aws_iam_role"` (11 in modules-prod) | yesNo, callback, queue-metrics, SNOW, Nexthink, warm-up | **Only if those roles already exist in prod (UNKNOWN)** | Confirm with the IAM team, or let the modules create the roles |
| `data "aws_lambda_function"` / `aws_cloudwatch_log_group` (by name) | Lex bots | Yes, after layers 2 and 5 | — |
| `data "aws_cloudformation_stack"` (by name) | AI domain, survey table, gateway | Yes, once the stacks have prod names | — |
| `data "aws_kms_key" alias/IAI` | queueInfo table | **Only if the alias exists in prod (UNKNOWN)** | Confirm |
| `data "aws_secretsmanager_secret"` | Nexthink | **Only if the secret exists (UNKNOWN)** | Confirm with the secret owner |
| `data "external"` scripts (Python 3 + AWS CLI at plan time) | customer queue flow, Main IB, Lex, AI agent, phone number lookup | Yes on `ubuntu-latest`, as long as its AWS CLI supports `qconnect` and `connect list-data-tables` (UNKNOWN version) | Pin or check the CLI version in the pipeline |
| SSM parameters | `ssm_v2v` only **writes** parameters for the web app; no module **reads** SSM | n/a | — |

---

## G. Blockers needing other teams

1. **prod state bucket contents.** Someone with prod access lists `s3://terraform-tfstate-production-1-bucket-10232/terraform-state/prod/us-east-1/`. If old states still hold resources (for example `prod_foundation`, whose module was deleted), a plan would propose **destroying** them. This check must come before any plan. No DynamoDB lock table is needed.
2. **Prod AWS access for the pipeline.** Needed:
   - `AWS_PROD_OIDC_ROLE_ARN` set as a secret pipeline variable
   - an IAM OIDC identity provider for the Azure DevOps organisation in account 142737100710
   - a role that trusts it, with permissions for Connect, Lex, Lambda, IAM, KMS, S3, CloudFormation, Signer, Q in Connect (wisdom/qconnect), Bedrock AgentCore, AppIntegrations, Kinesis, EventBridge Scheduler, DynamoDB, SNS, CloudWatch and Secrets Manager (read)

   Whether this already works for the full set of services is UNKNOWN.
3. **The inputs file.** Its owner must confirm the contents of `prod-us.tfvars.json` and update it with every new prod value (D1).
4. **Network team:**
   - IDs or tags of the VPC interface endpoints
   - confirmation of the app subnets
   - a route through the central firewall for ServiceNow and Nexthink (HTTPS to the internet)
5. **Connect / telephony:**
   - claimed prod phone numbers
   - the prod SAML/IdP setup for the instance's admin user
   - the MOH `.wav` uploaded to a prod bucket that Connect can read
6. **AI / Bedrock:**
   - the prod Q in Connect knowledge base ID
   - model access for `global.anthropic.claude-sonnet-5` and Nova Sonic
   - AgentCore availability in the account
   - fr_CA Q in Connect support
7. **IAM / Secrets:** the pre-existing roles and secrets listed in F.
8. **Azure DevOps admins:** approvers on the `prod-us` environment; `main` branch policies (who approves the PR, and how fast).
9. **The voicemail flow owner:** the Lambdas in account `925529666915` (D1).
10. **Coordination.** Another engineer changed prod-us today (`24f3add`, `c4d27f4`, `8e2caf7`). Agree who edits `environments/prod-us` and `prod-us-pipelines.yml`, to avoid conflicting changes.

---

## H. Fastest path to deploy all of prod-us in one day

**Idea:** add one new pipeline, `prod-us-deploy-all.yml`, with **one stage per layer** from section C.
- Within a stage, each choice is its own job. Jobs in the same stage run in parallel, which is safe because they use different state files.
- Each job runs plan, then an automatic "create-only" check (fail if the plan would update or delete anything), then apply.
- Plans can't all be made up front, because layer N+1's lookups need layer N to exist. So the run uses one approval gate per layer. To save time, a layer can be approved automatically when its plan only creates resources.
- It reuses the same state keys as `prod-us-pipelines.yml`, so the single-choice pipeline still works for later fixes.

| Step | Who | Estimate |
|---|---|---|
| 0. Confirm blockers G1–G7 (state list, inputs file, layer-0 resources). Start immediately, in parallel with steps 1–3. | You + other teams | 1–3 h (mostly waiting) |
| 1. Create branch `feature/prod-us-promotion`; pipeline changes: allow first-time states with a create-only check, add the missing choices, block prod-us in `prod-pipelines.yml`, add the prod Lambda packaging step | Me, you review | 2–3 h |
| 2. prod-us root: providers, input variables, shared lookups (instance, AI domain, SG, code signing) | Me, you review | 1–2 h |
| 3. Port the modules layer by layer from `modules-prod/`, with every cross-choice reference replaced by a lookup; fix the defects in D2/D3; design the survey table | Me, you review | 5–7 h |
| 4. Local `terraform validate` (needs Terraform 1.10.5 installed locally, read-only, `-backend=false`) | Me | 0.5–1 h |
| 5. Write `prod-us-deploy-all.yml` | Me, you review | 1–2 h |
| 6. PR review and merge to `main` (you merge; I won't) | You + approvers | 1 h+ |
| 7. One pipeline run, layers 1→13. Lex builds, CloudFormation stacks and Connect changes are slow; gateway and `connect_resources` need second applies. | Pipeline + approvers | 3–5 h |

**Honest total: about 14–20 hours of elapsed work.** One calendar day is possible only if:
- the layer-0 prerequisites are confirmed this morning;
- the old prod states turn out to be empty;
- reviews are fast.

If not, the lower-risk split is to deploy layers 1–6 (network, foundation, Connect, Lambdas, Lex) on day 1, and layers 7–13 (Connect config, flows, AI agent, monitoring) on day 2.

**Recommended not to migrate:**
- `lambda_us_east_1` (a test Lambda)
- the HR and Veeva transfer tables (being destroyed in dev)
- `survey_ai`
- `secrets_manager` / `datalake_secret` (modules already deleted)
- the dev AI template bucket
- duplicate flows inside the dev connect module
- `imports.tf`, `moved.tf`, `remove_survey_ai.tf`
- `environments/v2v-resources-dev` (the web app on ECS/ALB/WAF). It has no prod equivalent; confirm whether prod needs it.
