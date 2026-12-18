# Layer 6d: phone numbers claimed in the existing Connect instance
# (connect_phone_numbers in prod-us.auto.tfvars: the UK DID; Netherlands
# numbers cannot be claimed here and are requested through AWS Support).
# Runs before layer 7, which uses one of them as the OUT queues' outbound
# caller ID (outbound_caller_id_claimed_number) and finds it by its
# description, not by a reference to this module (separate state files).
#
# The numbers are not routed to a flow here: until one is associated with a
# contact flow, inbound calls to it get the instance's default flow.
module "connect_phone_numbers" {
  count  = length(var.connect_phone_numbers) > 0 ? 1 : 0
  source = "../../modules-dev-japac/connect_phone_numbers"

  providers = {
    aws = aws.us_east_1
  }

  instance_arn  = local.prod_instance_arn
  phone_numbers = var.connect_phone_numbers
  tags          = local.prod_tags
}
