module "voicemail" {
  count  = 1
  source = "../../modules-prod/voicemail"
  providers = {
    aws     = aws.us_east_1
    archive = archive
    awscc   = awscc.us_east_1
  }

  name_prefix  = local.v2v_name_prefix
  instance_arn = local.prod_us_connect_instance_arn

  # V2V voicemail queue, Beep.wav prompt and prompt data table.
  voicemail_queue_arn  = module.connect_resources[0].voicemail_queue_arn
  beep_prompt_arn      = var.prod_us_v2v.voicemail_beep_prompt_arn
  prompt_data_table_id = local.v2v_survey_table_id

  connect_recordings_bucket_name = var.prod_us_v2v.connect_recordings_bucket
  associate_ctr_stream           = var.prod_us_v2v.associate_voicemail_ctr_stream
  associate_agent_events_stream  = var.prod_us_v2v.associate_voicemail_agent_events_stream
  code_signing_config_arn        = local.v2v_code_signing_arn
  tags                           = local.v2v_tags
  lambda_vpc                     = local.v2v_lambda_vpc
  prompt_data_table_name         = var.prod_us_v2v.survey_table_name
  vmx3_layer_zip_path            = var.prod_us_v2v.voicemail_layer_zip_path
  otel_layer_arn                 = var.prod_us_v2v.otel_layer_arn
}
