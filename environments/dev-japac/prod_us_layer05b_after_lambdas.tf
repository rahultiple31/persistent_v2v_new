# Layer 5b: after the Lambdas (created in stage L02c by prod_lambda.tf).
#
# Warm-up rules (Nextthink_Handoff, ServiceNow_Interaction, silence_guard,
# SNOW, UpdateSessionAttributes): NOT built here. They are EventBridge
# Scheduler schedules created with each Lambda (the Lambda modules'
# scheduler.tf, stage L02c).

# Voicemail rules PackagerRule, TranscriberRule, TranscribeErrorHandlerRule.
# Off while voicemail_stack_owner = "lambda_pr" (see OVERLAP.md).
module "voicemail_events" {
  count  = var.voicemail_stack_owner == "promotion" ? 1 : 0
  source = "../../modules-dev-japac/voicemail_events"

  providers = {
    aws = aws.us_east_1
  }

  name_prefix                        = local.prod_name_prefix
  create_recording_processor_mapping = var.voicemail_create_recording_processor_mapping
  tags                               = local.prod_tags
}

# Connect permission + instance association for conversionOfQueueMetrics
# (dev: aws_lambda_permission.queue_metrics_connect in the root). No prod
# module owns it: the Lambda PR's conversionOfQueueMetrics-prod module creates
# neither (checked, see OVERLAP.md).
module "queue_metrics_connect" {
  source = "../../modules-dev-japac/connect_lambda_associations"

  providers = {
    aws = aws.us_east_1
  }

  instance_arn   = local.prod_instance_arn
  function_names = [local.prod_lambda_names.queue_metrics]
}
