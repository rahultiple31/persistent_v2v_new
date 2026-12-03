module "s3_v2v" {
  count  = 1
  source = "../../modules-prod/s3_v2v"

  providers = {
    aws = aws.ap_southeast_1
  }

  app_name          = local.v2v_name_prefix
  v2v_root_prefix   = "V2VRoot/"
  deploy_v2v_assets = false
  v2v_dist_path     = null
  frontend_config   = local.frontend_config
  common_tags       = local.v2v_tags
}

module "ssm_v2v" {
  count  = 1
  source = "../../modules-prod/ssm_v2v"

  providers = {
    aws = aws.ap_southeast_1
  }

  ssm_hierarchy = "/${local.v2v_name_prefix}/"
  parameters    = local.ssm_parameters
  common_tags   = local.v2v_tags
}
