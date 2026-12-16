# HANDOFF: prod-us deployment through Azure DevOps (Terraform)

**Status as of:** Mon 2026-12-07, 18:30 ET
**Handed off by:** Amitkumar Patel (Senior Architect, PSL)
**Handed off to:** PSL offshore DevOps team
**Tools:** MS Copilot (Claude Opus 5.5) as the advisor, and Claude Code on the client VDI to make the changes

---

## 0. How to use this document

1. Paste this whole document into **MS Copilot** first, together with the starter prompt in section 9. Copilot is your advisor: it explains each step and writes the prompts.
2. **Claude Code on the client VDI** does the work in the repo. Start every Claude Code session by pasting the ground rules in section 5.
3. **Order:** confirm the two decisions → create the PR → fill in the prod values → deploy. Work **one step at a time.** Don't start a step until the step before it is finished and checked. Several steps need a person's answer first.
4. Reference documents are on the branch (repo root) and also in Amit's OneDrive folder `AbbVie IVA-V2V Project\DevOps_Prod Migration`:
   - `PROD_US_DISCOVERY.md`: how the repo and pipelines worked before, the dependency layers, and blockers
   - `PROD_US_SCOPE.md`: what is in scope, taken from the team workbook (`Book.xlsx`)
   - `PHASE2_CHANGES.md`: everything that was built, with sections 1–10 for each round
   - `RENAME_MAP.md`: every dev → prod name change
   - `OVERLAP.md`: how the Lambda PR's code overlaps with ours
   - `NAME_CHECK.md`: checks that the names looked up match the names created

---

## 1. Background (read this first)

- **What this is:** the **prod-us deployment** of the contact centre stack (Amazon Connect, Lambdas, Lex, flows, data tables, AI agent, voicemail, monitoring) into the prod AWS account. The code is taken from the **v2v environment**, because the team copied clean code from dev into it. It is a general prod-us deployment, not a V2V-only one.
- **The original problem:** the old prod pipeline (`prod-us-pipelines.yml`) deploys **one module per run**, each with its own manual approval. Modules depend on each other (for example, Lambdas need security groups), so the team had to move a few pieces at a time and fell 2–3 days behind.
- **The fix:** one new pipeline that deploys everything **layer by layer, in dependency order**. Each layer runs plan → an automatic create-only check → a manual approval → apply.
- **Scope rule:** a component is in scope if `Book.xlsx` marks it **Verified** in the "DEV Verification Status" column, apart from the exclusions in `PROD_US_SCOPE.md` section 1.
- **Naming rule:** `BTSGSD-V2V-US-*` → `BTSGSD-PROD-US-*`, `BTSGSD-V2V-LATAM-*` → `BTSGSD-PROD-LATAM-*`, `btsgsd-v2v-us-*` → `btsgsd-prod-us-*`, and "dev" used as an environment marker → "prod". This applies to **AWS names, tags and display names only**, never to Terraform addresses or file paths. The signing profile is the exception: it is `BTSGSD_PROD_US` with underscores, because AWS doesn't allow hyphens there.

---

## 2. Key facts

| Item | Value |
|---|---|
| Repo | `BTSGSD-Infrastructure` (Azure Repos) |
| Working branch | `Feature_Amit_Prod_Staging_Migration` (pushed to origin). **Don't change it further.** Any change after the decisions goes on a new branch created from it (section 6, Step 2). |
| Commits on the branch | `84aa642` our build, then `c44c3a7` the Lambda code merged with fixes, then `7dc499d` Lambda IAM roles and the Q in Connect assistant, then `3abd967` code signing (Warn), secrets referenced by name, SNOW permissions |
| `origin/main` | `a6b7763`, unchanged by us |
| New pipeline | **BTSGSD-Prod-US-Deploy-All** (pipeline ID 22567), YAML `pipelines/prod-us-deploy-all.yml` |
| Pipeline variable | `AWS_PROD_OIDC_ROLE_ARN` (secret), already set |
| Pipeline settings | `runMode` = `plan` or `apply`. `awsSessionDurationSeconds` defaults to 3600 (the IAM role's MaxSessionDuration must allow whatever you set). |
| Branch rule (Guard stage) | **plan** may run from the branch or main. **apply** runs only from **main**. |
| Prod AWS account / region | `142737100710` / `us-east-1` |
| Prod Connect instance | alias `btsgsd-prod-us-east-1`, ID `038f5870-4736-492f-a821-92ff04bae910` |
| State bucket | `terraform-tfstate-production-1-bucket-10232`, keys `terraform-state/prod/us-east-1/<module>/terraform.tfstate` (lock file in S3, no DynamoDB table) |
| Old Lambda PR | **Abandoned** (source branch `origin/feature_branch`, commit `f97ec9b`, left untouched). Its code is merged into our branch. The colleague who raised it has been told. |
| Secrets ticket | **RITM05696907** (Cloud Engineering): create `servicenow/prod` and `Nextthink/Clientid/Secretkey` with exactly these names |
| Terraform on the VDI | **Not installed.** Validation runs only in the pipeline. |

---

## 3. What has been done

1. **Discovery** (`PROD_US_DISCOVERY.md`) and **scope** from the workbook (`PROD_US_SCOPE.md`).
2. **Safety:** prod-us is **blocked in `prod-pipelines.yml`**, which planned the whole root and could have mixed up state files. The S3 inputs file is now optional; prod values live in `environments/prod-us/prod-us.auto.tfvars`, which holds no secrets.
3. **The prod-us root is built layer by layer** (`environments/prod-us/prod_us_layer*.tf`). Layers find each other **by name lookup**, never by direct module references.
4. **The Lambda code is merged into our branch**, with these fixes:
   - S3 Object Lock is **OFF** on the voicemail buckets (it can never be turned off once on)
   - Kinesis CTR and agent-event streaming is ON
   - the Connect instance is looked up by alias, so the instance won't be created twice
   - the core security group is looked up, not created again
   - `prod_lambda` values are in the tfvars file
   - `prod-us-pipelines.yml` is kept
   - the Lambda zips are carried from the plan job to the apply job
5. **IAM:** prod had **no** Lambda roles. The pipeline now **creates** them: one `BTSGSD-PROD-US-<function>-role` per Lambda that needs it, plus `BTSGSD-PROD-US-Lambda-Warmup-Scheduler-Role` in L02a. Permissions are least privilege. SNOW also gets VPC access and read access to `servicenow/prod`.
6. **Q in Connect assistant:** none existed in prod, so flag **D11 is ON** and stage L04a creates it right after L02a.
7. **Code signing:** prod had none. L02a creates profile `BTSGSD_PROD_US` and a code-signing config in **"Warn" mode, the same as dev**. Zips are **not** signed, again as in dev.
8. **Secrets** are referenced by name pattern (`…secret:<name>-??????`), so plans and applies don't wait for ticket RITM05696907. The features that use them will only work once the secrets exist.

### Stage order in the new pipeline
`Guard → L02a → L04a → L02c_Lambdas → L02b → L04 → L05b → L06 → L06b → L07 → L08 → L08v_Voicemail → L09 → L10a → L10b → L11 → L12a → L12b → L12c → L13`

---

## 4. Latest plan run (run 2, from the branch)

- **Green, ready to deploy:** L02a (foundation, code signing, warm-up role), L04a (assistant), L04, L07 (queues, routing profile, statuses), L09, L10a, L10b, L11.
- **Failing, as expected:** L02c, L02b, L05b, L06, L06b, L08, L08v, L12a/b/c, L13. They fail because the layers before them **haven't been deployed to prod yet**, so their lookups find nothing.
  - Confirmed for **L02c (all 11 Lambdas)** and **L02b**: **Validate = ok**. The only plan errors are the signing profile, the assistant and the warm-up role being missing, and all three are created in L02a/L04a.
  - **Not yet checked:** the validate column for L05b, L06, L06b, L08, L08v, L12a/b/c and L13. Open each stage's **Layer results → "Validate and plan result per module"** and confirm `Validate = ok`.
- **Limit:** plan-only runs can't go any further. The remaining layers can only be tested by deploying in order, starting with L02a/L04a, and that requires merging to main.

---

## 5. Ground rules: paste at the start of every Claude Code session

```
You are working in the BTSGSD-Infrastructure repo on branch <WORKING_BRANCH>, continuing the prod-us deployment. Read HANDOFF_PROD_US.md, PHASE2_CHANGES.md (sections 1–10), PROD_US_SCOPE.md and OVERLAP.md before changing anything.

Ground rules:
1. Never run terraform apply, destroy, import or any terraform state command. Never run AWS CLI commands that create, change or delete anything.
2. Commit and push ONLY to <WORKING_BRANCH> (Feature_Amit_Prod_Staging_Migration, or the new branch from Step 2). Never push to main, never force-push, never merge or rebase unless told to.
3. Never print or copy secrets, keys, passwords or tokens.
4. Follow the naming rule in PROD_US_SCOPE.md section 2 (AWS names only).
5. Never enable S3 Object Lock.
6. Change only what the current step asks for. Record every change in a new section of PHASE2_CHANGES.md.
7. End every task with a summary of max 10 lines and stop. Wait for the next instruction.
```

---

## 6. Next steps, in order (one at a time)

**Order:** confirm the two decisions → (only if code changes are needed) a new branch, plus a plan run → create the PR → fill in the prod values → deploy after the merge → second passes.

### Step 1: Confirm the two decisions (before ANY PR)
Get both answers in writing (Teams or email) before going on.

**Decision A: unrelated web app changes**
- **The problem:** merging the Lambda branch also brought in changes outside prod-us. It **deletes `proxy_backend/CICD/azure-cicd.yml`** (the web app's CI/CD pipeline) and edits three web app/proxy files.
- **Ask:** the colleague who raised the Lambda PR (and Amit): "Were these web app changes meant to go to main?"
- **Recommendation:** undo them, so the PR contains only prod-us work.

**Decision B: the views Lambda**
- **The problem:** the Views flow (`BTSGSD-PROD-US-Views`, Verified in the workbook) calls a Lambda `BTSGSD-PROD-US-views`. Nothing creates that Lambda: a module for it exists, but no prod code calls it. Until this is resolved, the L12a `abbvie_views` plan will fail.
- **Ask:** the owner of the views flow/Lambda (app/dev team), with Amit: "Add the views Lambda to prod now, or hold the Views flow back?"
- **Options:** (a) add the views Lambda to stage L02c (**recommended**), or (b) hold the Views flow back behind a flag that's OFF.

**What happens next depends on the answers:**
- **No code change needed** (keep the web app changes, and hold the Views flow back with no change): go straight to **Step 3**, and raise the PR from `Feature_Amit_Prod_Staging_Migration`.
- **Code changes needed:** do **Step 2** first. **Don't change Amit's branch.**

### Step 2: Only if Step 1 needs code changes: new branch, changes, plan run
**2a. Create a new branch from Amit's branch**
1. Azure DevOps → **Repos → Branches → New branch**.
2. Name: for example `feature/prod-us-decisions`. **Based on:** `Feature_Amit_Prod_Staging_Migration`. Click **Create**.
3. In Claude Code on the VDI: `git fetch`, then `git checkout <new-branch>` (tracking origin).

**2b. Let the pipeline run from the new branch.** The pipeline's **Guard** stage only allows plan runs from `main` and `Feature_Amit_Prod_Staging_Migration`, so the new branch has to be added. Claude Code prompt (after the ground rules, with `<WORKING_BRANCH>` = the new branch):
```
In pipelines/prod-us-deploy-all.yml, add <WORKING_BRANCH> to the branches allowed for plan runs in the Guard stage. Apply stays main-only. Change nothing else. Commit ("pipeline: allow plan from <WORKING_BRANCH>"), push, summary max 5 lines.
```
For the pipeline itself, either **reuse BTSGSD-Prod-US-Deploy-All** and pick the new branch when you run it (simplest), or create a new pipeline from the same YAML on the new branch (Pipelines → New pipeline → Azure Repos Git → repo → Existing YAML file → new branch, `/pipelines/prod-us-deploy-all.yml` → Save). Either way it needs the `AWS_PROD_OIDC_ROLE_ARN` secret variable. A reused pipeline already has it.

**2c. Make the agreed changes.** Use only the prompts that match the decisions.

Decision A = undo:
```
Revert, on <WORKING_BRANCH> only, every change that the merge of origin/feature_branch (in commit c44c3a7) made OUTSIDE environments/prod-us, environments/prod-us-lambda-core, modules-prod and the pipeline files: the deletion of proxy_backend/CICD/azure-cicd.yml and the three webapp/proxy file edits. Restore them to their origin/main versions. List the files you restored, commit ("prod-us: revert unrelated webapp/proxy changes from Lambda merge"), push, summary max 8 lines.
```
Decision B = (a), add the views Lambda:
```
On <WORKING_BRANCH>, add the views Lambda (BTSGSD-PROD-US-views) to stage L02c_Lambdas using its existing module, the same way as the other prod Lambdas: its own state file, an IAM role it creates with least privilege based on its code, the code-signing config lookup, and the BTSGSD-PROD-US naming. Add it as a choice in prod-us-pipelines.yml. Change nothing else. Commit ("prod-us: add views Lambda to L02c"), push, summary max 8 lines.
```
Decision B = (b), hold the Views flow:
```
On <WORKING_BRANCH>, put the abbvie_views module (Views flow) behind a new flag d12_views_flow in prod_us_decisions.tf, default false, so stage L12a skips it. Change nothing else. Commit ("prod-us: hold Views flow behind D12"), push, summary max 5 lines.
```

**2d. Plan run on the new branch.** Azure DevOps → Pipelines → the pipeline → **Run pipeline** → branch `<WORKING_BRANCH>`, **runMode = plan** → Run. In each stage, open **Layer results → "Validate and plan result per module"**. `Validate` must be `ok` for **every** module. A plan failure is acceptable only if it says something from an earlier layer doesn't exist yet. Layers 2a, 4a, 4, 7, 9, 10a, 10b and 11 should stay green.

### Step 3: Create the PR
1. Azure DevOps → **Repos → Pull requests → New pull request**.
2. **Source:** the new branch from Step 2, or `Feature_Amit_Prod_Staging_Migration` if Step 2 wasn't needed. **Target:** `main`.
3. **Title:** `prod-us: layered deploy-all pipeline (layers 2–13) incl. prod Lambdas`.
4. **Description:** link this handoff and `PHASE2_CHANGES.md`, and mention:
   - the Lambda PR (`feature_branch`) was folded into this one
   - the outcome of Decisions A and B
   - the plan-run result
   - known open items: the values in Step 4, and the flags in section 7
5. **Reviewers:** the usual approvers, plus the colleague who raised the Lambda PR.
6. If the Step 4 values won't arrive before review, **create it as a draft**, and publish it when they're in. Pushing to the source branch updates the PR automatically.

### Step 4: Fill in the missing prod values (before deploying)
Push these to the PR's source branch, so they're included in the PR.

| Value | Needed by | Who provides it | Where it goes |
|---|---|---|---|
| S3 location of the 30-second hold-music `.wav` (`moh_30sec_prompt_s3_uri`) | L07 (MOH prompt), L12a CustomerQueueFlow | Connect/telephony team | `prod-us.auto.tfvars` |
| Prod Connect call-recordings bucket name | L08v voicemail | Connect admin (Connect console → instance → Data storage) | `prod-us.auto.tfvars` |
| Prod phone numbers (data-table CSVs, outbound caller ID, Main-IB-Flow) | L07, L08, L12c | Telephony team | the CSVs listed in `PHASE2_CHANGES.md` section 5, and tfvars |
| Is the prod instance already streaming CTRs or agent events to Kinesis? | L08v | Connect admin | confirm only |
| Quick connect users (D6), on-call alert emails | D6, L13 | Amit / AbbVie | tfvars |

**Important:** the data-table CSVs **still contain dev phone numbers.** Don't deploy L08 until they're replaced.

### Step 5: After the merge: the first apply run (from main)
1. Run **BTSGSD-Prod-US-Deploy-All** from **main** with **runMode = apply**.
2. **Expect to approve each stage.** In each stage, check the plan before approving: it must show **only creates**. The create-only check fails automatically if anything would be updated or destroyed. If it fails, **stop and investigate**, never work around it.
3. **Expect the run to stop at some point.** Later layers can only be fully planned once the earlier ones exist. When a stage fails: fix it on a new branch from main, open a small PR to main, then run apply again. Stages that are already deployed plan "no changes" and are skipped.
4. Lex builds and CloudFormation stacks are slow. If a job fails at AWS sign-in partway through, raise `awsSessionDurationSeconds`, and ask Cloud Engineering to raise the role's MaxSessionDuration to match.

### Step 6: Second passes after deployment (updates, so run them one module at a time with `prod-us-pipelines.yml`)
See `PHASE2_CHANGES.md` section 5, "Second passes": the outbound whisper flow on the queues (D7), the gateway audience and SupportAgent tools (D1), the instance settings (D5), and quick connects (D6). Some D5 items (Lex bot management, bot analytics, transcripts, AI agent traces) aren't supported in the AWS provider and need console steps.

---

## 7. Open decisions (flags in `prod_us_decisions.tf`, all OFF unless noted)

| Flag | What it controls | Status / owner |
|---|---|---|
| **D2** | SupportAgent AI agent. **Main-IB-Flow is skipped while this is OFF, so prod has no inbound flow without it.** | **Critical.** Amit and the AI team to decide. |
| D1 | AgentCore gateway, its targets and MCP tools | Live agent or Nexthink? (Rahul) |
| D3 | LATAM/VM routing profiles | Workbook note says prod needs them (Mahendra) |
| D4 | Users | Prod user list (Mahendra) |
| D5 | Instance settings (Contact Lens, flow logs, Lex management, and so on) | Needed by the bots and streaming (Rahul) |
| D6 | Quick connects | Prod quick connect details (Mahendra) |
| D7 | OutboundWhisperFlow | Which version goes to prod? |
| D8 | Endpoint security group on the 5 VPC endpoints | Rahul to confirm. Prod VPC endpoint Name tags needed. |
| D9 | SNOW and Nextthink "vpc dependency – Block" note in the workbook | Confirm |
| D10 | Lex bots marked "Done" in the workbook | Read as "already exist". Confirm. |
| **D11** | Create the Q in Connect assistant | **ON** (none exists in prod) |

---

## 8. Do NOT do

- Don't raise the PR before Decisions A and B are confirmed (section 6, Step 1).
- Don't push further changes to `Feature_Amit_Prod_Staging_Migration`. Use a new branch created from it.
- Don't run `prod-pipelines.yml` for prod-us. It's blocked; keep it that way.
- Don't apply from a branch, and don't bypass the create-only check or the approvals.
- Don't enable S3 Object Lock anywhere.
- Don't run the `environments/prod-us-lambda-core` root separately. It creates the same core security group as the existing `lambda_core_security_group` choice and uses the same state file.
- Don't use `modules-prod/v2v-foundation` as it is. It would create the endpoint security group again.
- Don't deploy L08 while the CSVs still hold dev phone numbers.
- Don't reactivate or merge the abandoned Lambda PR (`feature_branch`). Its code is already in our branch.

---

## 9. Starter prompt for MS Copilot

```
You are my DevOps advisor for an Amazon Connect prod-us deployment using Terraform and an Azure DevOps pipeline. I'm new to DevOps. Below is the full handoff document from the previous team member. Read it fully, then guide me ONE step at a time, starting at section 6, Step 1. For each step:
- explain in plain words what we're doing and why,
- tell me exactly what to click in Azure DevOps or AWS, or give me the exact prompt to paste into Claude Code on the client VDI (always starting with the ground rules in section 5),
- tell me what result to expect and what to send back to you,
- never give me the next step until I report the result of the current one,
- if a decision needs a person, tell me who and what to ask, and wait.
Never suggest applying from a branch, bypassing approvals, or enabling S3 Object Lock.

[paste HANDOFF_PROD_US.md here]
```
