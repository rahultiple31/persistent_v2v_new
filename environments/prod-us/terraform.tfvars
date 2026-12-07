environment                = "prod"
prod_us_account_id         = "142737100710"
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

# abv-vpc-accas-prod-vpc-01
# arn:aws:ec2:us-east-1:142737100710:vpc/vpc-09bc9df5afda11bbb
prod_us_lambda_vpc_id = "vpc-09bc9df5afda11bbb"

prod_us_lambda_subnet_ids = [
  # abv-vpc-accas-prod-subnet-app-a
  # arn:aws:ec2:us-east-1:142737100710:subnet/subnet-0cd6a5c2ef3db4612
  "subnet-0cd6a5c2ef3db4612",

  # abv-vpc-accas-prod-subnet-app-b
  # arn:aws:ec2:us-east-1:142737100710:subnet/subnet-0a4077bafb5cf3e15
  "subnet-0a4077bafb5cf3e15",
]
