# Layer 8: data tables (each one a CloudFormation stack).
#   BTSGSD-DEV-JAPAC-PROMPT-DATATABLE   (from dev-sso BTSGSD-Survey-DataTable; stack BTSGSD-DEV-JAPAC-SurveyDataTable)
#   BTSGSD-DEV-JAPAC-BTSGSD-CustomerNumber
#   BTSGSD-DEV-JAPAC-TopLevelBlockerMessage
#   BTSGSD-DEV-JAPAC-CustomerNumberDataTable
# TODO: every CSV below still holds the DEV phone numbers; replace them with the
# prod numbers before the first apply (prod phone numbers are added later).

# The prompt table template (~58 KB) is over CloudFormation's inline limit, so
# it is uploaded to the reporting bucket (layer 2a) first. TODO: confirm this
# bucket is acceptable for CloudFormation templates.
module "prompt_data_table" {
  source = "../../modules-dev-japac/connect-data-table"

  providers = {
    aws = aws.us_east_1
  }

  profile              = "prompt"
  connect_instance_arn = local.prod_instance_arn
  tags                 = local.prod_tags

  template_bucket = {
    name                 = data.aws_s3_bucket.reporting.bucket
    regional_domain_name = data.aws_s3_bucket.reporting.bucket_regional_domain_name
  }
}

module "bts_gsd_customer_number_data_table" {
  source = "../../modules-dev-japac/connect-data-table"

  providers = {
    aws = aws.us_east_1
  }

  profile              = "customer-number"
  connect_instance_arn = local.prod_instance_arn
  tags                 = local.prod_tags
}

# CustomerNumberDataTable and TopLevelBlockerMessage: small inline tables
# (dev main.tf customer_number_csv and top_level_blocker_csv).
module "prod_connect_data_tables" {
  source = "../../modules-dev-japac/v2v-connect-data-table"

  for_each = {
    customer_number = {
      name = "${local.prod_name_prefix}-CustomerNumberDataTable"
      # New stack name: renaming replaces the stack. Terraform deletes the old
      # stack and its table, then creates this one from the CSV (new table ID;
      # Main-IB-Flow gets it in L12c). The table keeps its name.
      #   -v2: the first stack was DELETE_FAILED (a console delete was denied).
      #   -v3: the -v2 table drifted (row keys and columns edited in the
      #        console, 2026-12-10), so its updates failed.
      stack_name      = "${local.prod_name_prefix}-CustomerNumberDataTable-v3"
      logical_id      = "CustomerNumberTable"
      description     = "Customer number configuration by system phone number."
      csv_content     = file("${path.module}/metadata/data-tables/customer_number.csv")
      primary_columns = ["system_phonenumber"]
      # Phone numbers carry a leading ' (spreadsheet export); it is stripped.
      phone_columns = ["system_phonenumber", "fieldforce_helpdesk", "hr_contact", "medcom_contact", "veeva_contact"]
    }
    blocker = {
      name            = "${local.prod_name_prefix}-TopLevelBlockerMessage"
      stack_name      = "${local.prod_name_prefix}-TopLevelBlockerMessage"
      logical_id      = "TopLevelBlockerTable"
      description     = "Top-level blocker message by system phone number."
      csv_content     = file("${path.module}/metadata/data-tables/top_level_blocker.csv")
      primary_columns = ["system_phonenumber"]
      phone_columns   = ["system_phonenumber"]
    }
  }

  providers = {
    aws = aws.us_east_1
  }

  instance_arn    = local.prod_instance_arn
  name            = each.value.name
  stack_name      = each.value.stack_name
  logical_id      = each.value.logical_id
  description     = each.value.description
  csv_content     = each.value.csv_content
  primary_columns = each.value.primary_columns
  phone_columns   = each.value.phone_columns
  tags            = local.prod_tags
}
