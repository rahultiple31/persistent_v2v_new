module "s3_v2v" {
  count  = 1
  source = "../../modules-prod/s3_v2v"

  providers = {
    aws = aws.us_east_1
  }

  app_name          = local.v2v_name_prefix
  v2v_root_prefix   = "V2VRoot/"
  deploy_v2v_assets = var.v2v_runtime_settings.v2v_dist_path != null
  v2v_dist_path     = var.v2v_runtime_settings.v2v_dist_path
  frontend_config   = local.frontend_config
  common_tags       = local.v2v_tags
}

module "ssm_v2v" {
  count  = 1
  source = "../../modules-prod/ssm_v2v"

  providers = {
    aws = aws.us_east_1
  }

  ssm_hierarchy = "/${local.v2v_name_prefix}/"
  parameters    = local.ssm_parameters
  common_tags   = local.v2v_tags
}
