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
  # abv-vpc-accas-prod-subnet-app-2-a (10.225.198.128/26, rtb-0bb19a573dfd49df7)
  "subnet-07189ad511aa202ef",

  # abv-vpc-accas-prod-subnet-app-2-b (10.225.198.192/26, rtb-0389a637acc078979)
  "subnet-0ced3918f88910781",
]
# app-a/b (subnet-0cd6a5c2ef3db4612, subnet-0a4077bafb5cf3e15) are kept for V2V.

prod_us_endpoint_subnet_ids = [
  # abv-vpc-accas-prod-subnet-endpoint-a (10.225.198.32/28)
  "subnet-0064501fa006b15e2",

  # abv-vpc-accas-prod-subnet-endpoint-b (10.225.198.48/28)
  "subnet-0b619676a2d650707",
]
