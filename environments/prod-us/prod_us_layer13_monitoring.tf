# Layer 13: CloudWatch alarms, their SNS topic, and the dashboard (from the dev
# dashboard JSON; modules-prod/monitoring/assets/dashboard.json.tftpl).
# Every watched resource is looked up by name. Alarm labels follow the dev
# console names with the naming rule applied ("dev" -> "prod"); see RENAME_MAP.md.
# Alarm count with every flag off: 16 Lambdas x 4 + 2 flows x 2 + 5 queues +
# 7 instance alarms = 80. D2 adds 2 (Main-IB-Flow), D9 adds 8 (SNOW,
# Nextthink_Handoff), D1 adds 3 (gateway): 93 with all on. The workbook says
# 85. TODO: confirm the alarm list with the team.

locals {
  monitoring_lambda_alarms = merge(
    {
      "BTSGSD-PROD-US-connect-daily-ctr-consolidation"  = { alarm_label = "btsgsd-prod-us-east-1-connect-daily-ctr-consolidation" }
      "BTSGSD-PROD-US-connect-daily-ctr-export"         = { alarm_label = "btsgsd-prod-us-east-1-connect-daily-ctr-export" }
      "BTSGSD-PROD-US-conversionOfQueueMetrics"         = { alarm_label = "conversionOfQueueMetrics-prod" }
      "BTSGSD-PROD-US-CTR-Survey"                       = { alarm_label = "btsgsd-prod-us-east-1-CTR-Survey" }
      "BTSGSD-PROD-US-lex-QueueFlow-Callback"           = { alarm_label = "BTSGSD-lex-QueueFlow-Callback-prod" }
      "BTSGSD-PROD-US-lex-yesNo"                        = { alarm_label = "BTSGSD-lex-yesNo-prod" }
      "BTSGSD-PROD-US-ServiceNow_Interaction"           = { alarm_label = "ServiceNow_Interaction_btsgsd-prod" }
      "BTSGSD-PROD-US-silence_guard"                    = { alarm_label = "NonSSO-silence_guard-prod" }
      "BTSGSD-PROD-US-UpdateSessionAttributes"          = { alarm_label = "UpdateSessionAttributes-prod" }
      "BTSGSD-PROD-US-voicemail-GuidedTaskPresigner"    = { alarm_label = "VMX3-GuidedTaskPresigner-btsgsd-prod-us-east-1" }
      "BTSGSD-PROD-US-voicemail-Packager"               = { alarm_label = "VMX3-Packager-btsgsd-prod-us-east-1" }
      "BTSGSD-PROD-US-voicemail-RecordingProcessor"     = { alarm_label = "VMX3-RecordingProcessor-btsgsd-prod-us-east-1" }
      "BTSGSD-PROD-US-voicemail-TranscribeErrorHandler" = { alarm_label = "VMX3-TranscribeErrorHandler-btsgsd-prod-us-east-1" }
      "BTSGSD-PROD-US-voicemail-Transcriber"            = { alarm_label = "VMX3-Transcriber-btsgsd-prod-us-east-1" }
      "BTSGSD-PROD-US-voicemail-VoicemailTimestamper"   = { alarm_label = "VMX3-VoicemailTimestamper-btsgsd-prod-us-east-1" }
      # Views: watched in the dev dashboard (dev alarm label BTSGSD-Abbvie-views-Dev).
      "BTSGSD-PROD-US-views" = { alarm_label = "BTSGSD-Abbvie-views-prod" }
    },
    # D9: SNOW and Nextthink_Handoff may be blocked by the VPC dependency.
    var.d9_snow_nextthink_live ? {
      "BTSGSD-PROD-US-Nextthink_Handoff" = { alarm_label = "Nextthink_Handoff_btsgsd-prod" }
      "BTSGSD-PROD-US-SNOW"              = { alarm_label = "SNOW_btsgsd-prod" }
    } : {},
  )

  # Out-of-scope dev flows (btsgsd_HR, HR, placeholder, Fieldforce,
  # VoicemailFlow) are dropped. Main-IB-Flow is watched only once it exists (D2).
  monitoring_contact_flow_alarms = merge(
    {
      "BTSGSD-PROD-US-SurveyFlow" = { alarm_label = "BTSGSD-AIAgent-SurveyFlow" }
      "BTSGSD-PROD-US-Views"      = { alarm_label = "AbbVie_Views" }
    },
    local.main_ib_enabled ? {
      "BTSGSD-PROD-US-Main-IB-Flow" = { alarm_label = "btsgsd-Main-IB-Flow" }
    } : {},
  )

  # The dev "DEV SSO-US-MAIN-QUEUE" (connect_queue) is out of scope.
  monitoring_queue_alarms = {
    "BTSGSD-PROD-LATAM-MAIN-QUEUE" = { alarm_label = "BTSGSD-PROD-SSO-LATAM-MAIN-QUEUE" }
    "BTSGSD-PROD-LATAM-OUT-QUEUE"  = { alarm_label = "BTSGSD-PROD-SSO-LATAM-OUT-QUEUE" }
    "BTSGSD-PROD-US-MAIN-QUEUE"    = { alarm_label = "BTSGSD-PROD-SSO-US-MAIN-QUEUE" }
    "BTSGSD-PROD-US-OUT-QUEUE"     = { alarm_label = "BTSGSD-PROD-SSO-US-OUT-QUEUE" }
    "BTSGSD-PROD-US-VM-QUEUE"      = { alarm_label = "BTSGSD-PROD-SSO-US-VM-QUEUE" }
  }
}

module "monitoring" {
  source = "../../modules-prod/monitoring"

  providers = {
    aws = aws.us_east_1
  }

  alarm_name_suffix      = "-prod"
  topic_name             = "${local.prod_name_prefix}-alerts"
  alert_email_addresses  = var.monitoring_alert_email_addresses
  connect_instance_alias = local.prod_connect_instance_alias
  gateway_stack_name     = var.d1_agentcore_gateway_enabled ? local.names.gateway_stack : null
  lambda_alarms          = local.monitoring_lambda_alarms
  contact_flow_alarms    = local.monitoring_contact_flow_alarms
  queue_alarms           = local.monitoring_queue_alarms
  dashboard_name         = "${local.prod_name_prefix}-Dashboard"
  tags = merge(local.prod_tags, {
    App     = "AbbVie-ServiceDesk"
    Owner   = "ContactCenter"
    Service = "IVA"
  })
}
