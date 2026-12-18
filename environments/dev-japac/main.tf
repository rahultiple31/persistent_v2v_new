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

# Creates a NEW Connect instance only when connect_instance_arn is null. dev-japac
# sets connect_instance_arn (terraform.tfvars), so this is off and every layer
# uses the existing instance (data.aws_connect_instance.prod, by instance ID).
# The "us_east_1" in the module and provider alias names is only a label; the
# region is var.aws_region.
module "connect_us_east_1" {
  count  = var.connect_instance_arn == null ? 1 : 0
  source = "../../modules-dev-japac/connect-us"

  providers = {
    aws = aws.us_east_1
  }

  project_name          = var.project_name
  environment           = var.environment
  aws_region            = var.aws_region
  region_code           = var.aws_region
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
