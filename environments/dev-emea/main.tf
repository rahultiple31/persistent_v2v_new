locals {
  common_tags = merge(var.common_tags, {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
    Platform    = "Amazon Connect"
    Application = var.app_name
    Network     = "Production VPC"
  })
}

module "connect_us_east_1" {
  count  = 1
  source = "../../modules-prod/connect-us"

  providers = {
    aws = aws.us_east_1
  }

  project_name          = var.project_name
  environment           = var.environment
  aws_region            = "us-east-1"
  region_code           = "us-east-1"
  common_tags           = local.common_tags
  contact_center_alias  = var.contact_center_alias
  service_name_suffix   = var.connect_name_suffix
  admin_user_enabled    = var.connect_admin_user_enabled
  admin_user_first_name = var.connect_admin_first_name
  admin_user_last_name  = var.connect_admin_last_name
  admin_user_username   = var.connect_admin_username
  admin_user_email      = var.connect_admin_email

  # Decision D5 (off by default: no change to the instance).
  instance_settings_enabled = var.d5_instance_settings_enabled
}
