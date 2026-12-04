moved {
  from = module.s3_v2v
  to   = module.s3_prod
}

module "s3_prod" {
  count  = 1
  source = "../../modules-prod/s3_v2v"

  providers = {
    aws = aws.us_east_1
  }

  app_name          = local.prod_name_prefix
  v2v_root_prefix   = "V2VRoot/"
  deploy_v2v_assets = var.prod_runtime_settings.prod_dist_path != null
  v2v_dist_path     = var.prod_runtime_settings.prod_dist_path
  frontend_config   = local.frontend_config
  common_tags       = local.prod_tags
}

moved {
  from = module.ssm_v2v
  to   = module.ssm_prod
}

module "ssm_prod" {
  count  = 1
  source = "../../modules-prod/ssm_v2v"

  providers = {
    aws = aws.us_east_1
  }

  ssm_hierarchy = "/${local.prod_name_prefix}/"
  parameters    = local.ssm_parameters
  common_tags   = local.prod_tags
}
