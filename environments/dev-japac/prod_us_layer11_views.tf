# Layer 11: views. (The Voicemail Task View is created in layer 9.)
module "connect_views" {
  source = "../../modules-dev-japac/connect_views"

  providers = {
    awscc = awscc.us_east_1
  }

  connect_instance_arn = local.prod_instance_arn
  view_name            = local.names.customer_details_view
  view_template        = file("${path.module}/metadata/views/customer_details.json")
  common_tags          = local.prod_tags
}

# Dev: root resource awscc_connect_view.customer_information (customer_information_view.tf).
module "customer_information_view" {
  source = "../../modules-dev-japac/connect_views"

  providers = {
    awscc = awscc.us_east_1
  }

  connect_instance_arn = local.prod_instance_arn
  view_name            = local.names.customer_info_view
  view_description     = "Customer Information View"
  view_template        = file("${path.module}/metadata/views/customer_information.json")
  common_tags          = local.prod_tags
}
