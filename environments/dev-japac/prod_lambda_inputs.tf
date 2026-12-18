# Production settings for the Lambda modules (prod_lambda.tf). Values are in
# prod-us.auto.tfvars. Use production resource identifiers and Secrets Manager
# secret NAMES only; never secret values.
#
# Attributes marked "null = look up" are resources that earlier promotion
# layers create (or the Q in Connect assistant). Leave them null: prod_lambda.tf
# looks them up by name, as every other cross-layer link does.
variable "prod_lambda" {
  description = "Production settings and existing AWS dependencies for the Lambda modules."
  nullable    = false

  type = object({
    # null = look up the config created in stage L02a (signing profile BTSGSD_DEV_JAPAC).
    code_signing_config_arn       = optional(string)
    otel_layer_arn                = string
    ai_agent_source_arn           = optional(string) # null = look up (assistant's ai-agent/*)
    assistant_id                  = optional(string) # null = look up (instance WISDOM_ASSISTANT)
    additional_security_group_ids = optional(list(string), [])
    python_executable             = optional(string, "python3")

    # No role_names: prod has no BTSGSD-* roles, so the roles are created and
    # named in prod_lambda.tf (local.prod_lambda_role_names).

    servicenow = object({
      instance                         = string
      secret_name                      = string
      snow_reserved_concurrency        = optional(number)
      interaction_reserved_concurrency = optional(number)
    })

    nexthink = object({
      secret_name          = string
      secret_kms_key_arn   = optional(string)
      reserved_concurrency = optional(number)
      environment          = optional(map(string), {})
    })

    # Leave both null: the Lex permission is created by the promotion layer 6
    # bot alias (see OVERLAP.md).
    lex = optional(object({
      yesno_alias_arn    = optional(string)
      callback_alias_arn = optional(string)
    }), {})

    queue_metrics = optional(object({
      table_name = optional(string) # null = BTSGSD-DEV-JAPAC-queueInfo (layer 2a)
      table_arn  = optional(string) # null = look up
    }), {})

    reporting = optional(object({
      bucket_name      = optional(string) # null = btsgsd-dev-japac-connect-reporting-bucket (layer 2a)
      kms_key_arn      = optional(string) # null = look up alias/<bucket>
      expected_regions = optional(list(string), ["NORAM", "EMEA", "JAPAC"])
    }), {})

    voicemail = object({
      queue_arn                 = optional(string) # null = look up BTSGSD-DEV-JAPAC-VM-QUEUE (layer 7)
      beep_prompt_arn           = optional(string) # null = look up "Beep.wav"
      prompt_data_table_id      = optional(string) # null = look up BTSGSD-DEV-JAPAC-SurveyDataTable stack (layer 8)
      prompt_data_table_name    = optional(string, "BTSGSD-DEV-JAPAC-PROMPT-DATATABLE")
      connect_recordings_bucket = string
      layer_zip_path            = optional(string, "metadata/layers/vmx3-python-layer.zip")
      # TODO: confirm prod does not already stream CTRs / agent events to
      # another Kinesis stream (Connect allows one stream per type).
      associate_ctr_stream          = optional(bool, true)
      associate_agent_events_stream = optional(bool, true)
    })
  })
}

# --- Lookups for the attributes left null above -------------------------------

# Security groups created in stage L01_Network (module "lambda_network").
data "aws_security_group" "prod_lambda_core" {
  provider = aws.us_east_1
  name     = "BTSGSD-DEV-JAPAC-LAMBDA-core-sg"
  vpc_id   = var.prod_us_lambda_vpc_id
}

# Only for the Lambdas that call the internet (SNOW, Nextthink_Handoff).
data "aws_security_group" "prod_lambda_internet" {
  provider = aws.us_east_1
  name     = "BTSGSD-DEV-JAPAC-LAMBDA-internet-sg"
  vpc_id   = var.prod_us_lambda_vpc_id
}

# Code-signing config created in stage L02a (module "lambda_code_signing"),
# found by its signing profile. Fails the Lambda plans with a clear message
# until stage L02a is applied.
data "external" "prod_lambda_code_signing" {
  count   = var.prod_lambda.code_signing_config_arn == null ? 1 : 0
  program = [var.python_executable, abspath("${path.module}/../../scripts/resolve-lambda-code-signing-config.py")]
  query = {
    profile_name = local.prod_lambda_signing_profile_name
    region       = var.aws_region
  }
}

data "external" "prod_lambda_ai_assistant" {
  count   = var.prod_lambda.assistant_id == null || var.prod_lambda.ai_agent_source_arn == null ? 1 : 0
  program = [var.python_executable, abspath("${path.module}/../../scripts/resolve-connect-ai-assistant.py")]
  query = {
    instance_arn = local.prod_instance_arn
    agent_name   = ""
    region       = var.aws_region
  }
}

data "aws_dynamodb_table" "prod_lambda_queue_info" {
  count    = var.prod_lambda.queue_metrics.table_arn == null ? 1 : 0
  provider = aws.us_east_1
  name     = local.prod_lambda_queue_info_table_name
}

data "aws_kms_alias" "prod_lambda_reporting" {
  count    = var.prod_lambda.reporting.kms_key_arn == null ? 1 : 0
  provider = aws.us_east_1
  name     = "alias/${local.prod_lambda_reporting_bucket}"
}

data "aws_connect_queue" "prod_lambda_voicemail" {
  count       = var.prod_lambda.voicemail.queue_arn == null ? 1 : 0
  provider    = aws.us_east_1
  instance_id = local.prod_instance_id
  name        = "BTSGSD-DEV-JAPAC-VM-QUEUE"
}

data "aws_connect_prompt" "prod_lambda_beep" {
  count       = var.prod_lambda.voicemail.beep_prompt_arn == null ? 1 : 0
  provider    = aws.us_east_1
  instance_id = local.prod_instance_id
  name        = "Beep.wav"
}

# The instance's call-recordings bucket (voicemail role policy). Looked up so a
# missing or placeholder name fails the voicemail plan instead of creating a
# policy on a bucket that does not exist.
# existing_connect_storage set: the instance's existing bucket. Otherwise
# prod_lambda.voicemail.connect_recordings_bucket (module
# connect_recordings_storage, stage L02a).
data "aws_s3_bucket" "prod_lambda_recordings" {
  provider = aws.us_east_1
  bucket   = try(var.existing_connect_storage.bucket_name, null) != null ? var.existing_connect_storage.bucket_name : var.prod_lambda.voicemail.connect_recordings_bucket
}

# Its KMS key: existing_connect_storage.kms_key_alias (e.g. alias/aws/connect),
# or alias/<bucket> created by module connect_recordings_storage.
data "aws_kms_alias" "prod_lambda_recordings" {
  provider = aws.us_east_1
  name     = try(var.existing_connect_storage.kms_key_alias, null) != null ? var.existing_connect_storage.kms_key_alias : "alias/${var.prod_lambda.voicemail.connect_recordings_bucket}"
}

data "aws_cloudformation_stack" "prod_lambda_prompt_table" {
  count    = var.prod_lambda.voicemail.prompt_data_table_id == null ? 1 : 0
  provider = aws.us_east_1
  name     = local.names.prompt_table_stack
}
