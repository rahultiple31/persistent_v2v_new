# Instance settings the aws_connect_instance resource does not cover, set with
# UpdateInstanceAttribute (stage L07):
#   ENHANCED_CHAT_MONITORING     "Enable Enhanced Monitoring for Chat"
#   MULTI_PARTY_CHAT_CONFERENCE  "Enable Multi-Party Chats"
# Runs once at apply (again only if the instance or attribute changes).
# Removing an entry here does not switch the setting off; do that in the console.
locals {
  instance_attributes_enabled = toset([
    "ENHANCED_CHAT_MONITORING",
    "MULTI_PARTY_CHAT_CONFERENCE",
  ])
}

resource "terraform_data" "instance_attribute" {
  for_each = local.instance_attributes_enabled

  triggers_replace = {
    instance_id = var.instance_id
    attribute   = each.value
    value       = "true"
  }

  provisioner "local-exec" {
    command = "aws connect update-instance-attribute --region \"$REGION\" --instance-id \"$INSTANCE_ID\" --attribute-type \"$ATTRIBUTE\" --value true"

    environment = {
      REGION              = split(":", var.instance_arn)[3]
      INSTANCE_ID         = self.triggers_replace.instance_id
      ATTRIBUTE           = self.triggers_replace.attribute
      AWS_PAGER           = ""
      AWS_CLI_AUTO_PROMPT = "off"
    }
  }
}
