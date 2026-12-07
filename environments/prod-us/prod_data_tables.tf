variable "prod_us_connect_table_csv_paths" {
  description = "CSV paths containing the production routing and blocker records."
  type = object({
    customer_number = string
    routing         = string
    blocker         = string
  })
  nullable = false
}

locals {
  prod_us_connect_instance_arn = module.connect_us_east_1[0].instance_arn

  prod_us_connect_tables = {
    customer_number = {
      name            = "${local.prod_name_prefix}-CustomerNumberDataTable"
      stack_name      = "${local.prod_name_prefix}-CustomerNumberDataTable"
      logical_id      = "CustomerNumberTable"
      description     = "Language and greeting configuration by dialed phone number."
      primary_columns = ["system_phonenumber"]
      phone_columns   = ["system_phonenumber", "hr_contact"]
      csv_path        = var.prod_us_connect_table_csv_paths.customer_number
    }
    routing = {
      name            = "${local.prod_name_prefix}-BTSGSD-CustomerNumber"
      stack_name      = "${local.prod_name_prefix}-BTS-GSD-CustomerNumber"
      logical_id      = "CustomerNumberTable"
      description     = "Routing configuration by country and system phone number."
      primary_columns = ["country", "system_phonenumber"]
      phone_columns   = ["system_phonenumber", "hr_contact", "medcom_contact", "veeva_contact"]
      csv_path        = var.prod_us_connect_table_csv_paths.routing
    }
    blocker = {
      name            = "${local.prod_name_prefix}-TopLevelBlockerMessage"
      stack_name      = "${local.prod_name_prefix}-TopLevelBlockerMessage"
      logical_id      = "TopLevelBlockerTable"
      description     = "Top-level blocker message by system phone number."
      primary_columns = ["system_phonenumber"]
      phone_columns   = ["system_phonenumber"]
      csv_path        = var.prod_us_connect_table_csv_paths.blocker
    }
  }
}

moved {
  from = module.v2v_connect_data_tables
  to   = module.prod_connect_data_tables
}

module "prod_connect_data_tables" {
  for_each = local.prod_us_connect_tables
  source   = "../../modules-prod/v2v-connect-data-table"

  providers = {
    aws = aws.us_east_1
  }

  instance_arn    = local.prod_us_connect_instance_arn
  name            = each.value.name
  stack_name      = each.value.stack_name
  logical_id      = each.value.logical_id
  description     = each.value.description
  csv_content     = file(each.value.csv_path)
  primary_columns = each.value.primary_columns
  phone_columns   = each.value.phone_columns
  tags            = local.prod_tags
}

