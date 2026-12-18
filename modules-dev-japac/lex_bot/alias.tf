locals {
  # EMEA bots publish and enable all seven EMEA locales.
  published_alias_locales = var.emea_bot_type != null ? var.locale_ids : setintersection(
    var.locale_ids,
    toset(["en_US", "es_419", "pt_BR", "fr_CA", "es_ES", "pt_PT"])
  )

  # Text conversation logs on the alias. Prod sets alias_text_logs_enabled =
  # true for its child-directed bots (logs set in the console, 2026-12-10).
  alias_text_logs = var.alias_configuration != null && coalesce(var.alias_text_logs_enabled, !var.child_directed)

  is_customer_queue_bot = var.publish_customer_queue_version || var.emea_bot_type == "customerQueueFlowBot"
}

resource "aws_iam_role_policy" "alias_text_logs" {
  count = local.alias_text_logs ? 1 : 0

  name = "${var.bot_name}-text-logs"
  role = aws_iam_role.lex.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
      Resource = "${trimsuffix(var.alias_configuration.text_log_group_arn, ":*")}:*"
    }]
  })
}

# Publish a separate alias snapshot using the current COPPA setting.
# The production alias uses this immutable snapshot of its enabled locales.
resource "aws_lexv2models_bot_version" "alias_text_logs" {
  count = var.alias_configuration != null ? 1 : 0

  bot_id = aws_lexv2models_bot.this.id

  description = local.is_customer_queue_bot ? (
    "Customer queue multilingual bot version"
  ) : "YesNo multilingual survey bot version"

  locale_specification = {
    for locale in local.published_alias_locales : locale => {
      source_bot_version = "DRAFT"
    }
  }

  depends_on = [
    terraform_data.yesno_locale_build,
    aws_lexv2models_bot_version.yesno_version_1,
    terraform_data.customer_queue_locale_build,
    terraform_data.script_locale,
  ]

  lifecycle {
    create_before_destroy = true
    # french_locale_trigger always exists (script_locale has no instances
    # without fr_CA/es_ES/pt_PT, and replace_triggered_by fails on a resource
    # with no instances).
    replace_triggered_by = [aws_lexv2models_bot.this.data_privacy, terraform_data.french_locale_trigger]
  }
}

resource "awscc_lex_bot_alias" "this" {
  count = var.alias_configuration != null ? 1 : 0

  bot_id         = aws_lexv2models_bot.this.id
  bot_version    = aws_lexv2models_bot_version.alias_text_logs[0].bot_version
  bot_alias_name = var.alias_configuration.name
  description    = local.is_customer_queue_bot ? "Customer queue multilingual alias" : "YesNo multilingual survey alias"

  bot_alias_locale_settings = [
    for locale in sort(tolist(local.published_alias_locales)) : {
      locale_id = locale
      bot_alias_locale_setting = {
        enabled = true
        code_hook_specification = {
          lambda_code_hook = {
            code_hook_interface_version = "1.0"
            lambda_arn                  = var.alias_configuration.lambda_function_arn
          }
        }
      }
    }
  ]

  # No audio_log_settings: an empty list is not stored by Lex (the alias reads
  # back without it), so "audio_log_settings = []" planned an in-place update
  # on every run. Left unset, the provider keeps the read-back value (none).
  conversation_log_settings = !local.alias_text_logs ? null : {
    text_log_settings = [{
      enabled = true
      destination = {
        cloudwatch = {
          cloudwatch_log_group_arn = trimsuffix(var.alias_configuration.text_log_group_arn, ":*")
          log_prefix               = var.alias_configuration.name
        }
      }
    }]
  }

  depends_on = [aws_iam_role_policy.alias_text_logs]
}

resource "aws_lambda_permission" "lex_alias" {
  count = var.alias_configuration != null ? 1 : 0

  statement_id   = "AllowLex-${var.alias_configuration.name}"
  action         = "lambda:InvokeFunction"
  function_name  = var.alias_configuration.lambda_function_arn
  principal      = "lexv2.amazonaws.com"
  source_arn     = awscc_lex_bot_alias.this[0].arn
  source_account = split(":", awscc_lex_bot_alias.this[0].arn)[4]

  # An unqualified Lambda function ARN invokes $LATEST.
}

resource "awscc_lex_resource_policy" "connect" {
  count = var.alias_configuration != null ? 1 : 0

  resource_arn = awscc_lex_bot_alias.this[0].arn
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid = format(
        "connect-%s-%s",
        split(":", var.alias_configuration.connect_instance_arn)[3],
        split("/", var.alias_configuration.connect_instance_arn)[1]
      )
      Effect = "Allow"
      Principal = {
        Service = "connect.amazonaws.com"
      }
      # Sorted, the order AWS returns them in, so the plan shows no diff.
      Action = [
        "lex:RecognizeMessageAsync",
        "lex:RecognizeText",
        "lex:StartConversation",
      ]
      Resource = awscc_lex_bot_alias.this[0].arn
      Condition = {
        StringEquals = {
          "AWS:SourceAccount" = split(":", var.alias_configuration.connect_instance_arn)[4]
        }
        ArnEquals = {
          "AWS:SourceArn" = var.alias_configuration.connect_instance_arn
        }
      }
    }]
  })
}

resource "awscc_connect_integration_association" "lex_alias" {
  count = var.alias_configuration != null ? 1 : 0

  instance_id      = var.alias_configuration.connect_instance_arn
  integration_arn  = awscc_lex_bot_alias.this[0].arn
  integration_type = "LEX_BOT"

  depends_on = [
    awscc_lex_resource_policy.connect,
    aws_lambda_permission.lex_alias,
  ]
}
