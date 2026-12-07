# Supply prod_us_account_id for the target account before running Terraform plan.
environment                = "prod"
project_name               = "btsgsd"
aws_region                 = "us-east-1"
contact_center_alias       = "btsgsd"
connect_name_suffix        = "connect-saml"
app_name                   = "btsgsd-prod-us-east-1"
connect_admin_user_enabled = true
connect_admin_first_name   = "Lokesh"
connect_admin_last_name    = "Kothapally"
connect_admin_username     = "lokesh.kothapally@abbvie.com"
connect_admin_email        = "lokesh.kothapally@abbvie.com"

common_tags = {
  CostCenter = "contact-center"
  Owner      = "platform-engineering"
}
