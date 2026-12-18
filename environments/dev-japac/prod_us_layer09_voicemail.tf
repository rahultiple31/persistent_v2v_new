# Layer 9: voicemail (VMX3) Connect resources.
#   BTSGSD-DEV-JAPAC-VMX3_Main_VM_Module (flow module)
#   BTSGSD-DEV-JAPAC-VMX3_Basic_Task_Flow, BTSGSD-DEV-JAPAC-VMX3_Guided_Task_Flow
#   BTSGSD-DEV-JAPAC-Voicemail Task View (moved here from layer 11: the guided
#   task flow embeds the view ARN, so the view must exist first)
# Needs: VM queue (layer 7), PROMPT-DATATABLE (layer 8), the voicemail Lambdas.
#
# Off while voicemail_stack_owner = "lambda_pr": the Lambda PR's
# modules-prod/voicemail creates these same resources (see OVERLAP.md). That
# module needs the VM queue (layer 7) and PROMPT-DATATABLE (layer 8) as inputs,
# so it must be applied after layer 8 and before layer 12a, whose
# CustomerQueueFlow looks up BTSGSD-DEV-JAPAC-VMX3_Main_VM_Module by name.
module "voicemail_connect" {
  count  = var.voicemail_stack_owner == "promotion" ? 1 : 0
  source = "../../modules-dev-japac/voicemail_connect"

  providers = {
    aws   = aws.us_east_1
    awscc = awscc.us_east_1
  }

  name_prefix                  = local.prod_name_prefix
  instance_arn                 = local.prod_instance_arn
  voicemail_queue_name         = "BTSGSD-DEV-JAPAC-VM-QUEUE"
  prompt_data_table_name       = "${local.prod_name_prefix}-PROMPT-DATATABLE"
  prompt_data_table_stack_name = local.names.prompt_table_stack
  tags                         = local.prod_tags
}
