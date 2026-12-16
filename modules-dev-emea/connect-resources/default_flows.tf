# Default flows that every Connect instance has (they cannot be created or
# deleted, so they are not aws_connect_contact_flow resources). Their content
# is set from assets/ with UpdateContactFlowContent (stage L07), as
# instance_attributes.tf does for instance settings.
#   "Default agent whisper": plays nothing to the agent (prod console change of
#   2026-12-10; the AWS default announces the queue name).
# Runs once at apply, and again only if the content or the flow changes.
# Removing an entry here does not restore the AWS default; do that in the console.
locals {
  default_flow_contents = {
    "Default agent whisper" = {
      type    = "AGENT_WHISPER"
      content = jsonencode(jsondecode(file("${path.module}/assets/default_agent_whisper.json")))
    }
  }
}

data "aws_connect_contact_flow" "default" {
  for_each = local.default_flow_contents

  instance_id = var.instance_id
  name        = each.key
}

resource "terraform_data" "default_flow_content" {
  for_each = local.default_flow_contents

  triggers_replace = {
    instance_id = var.instance_id
    flow_id     = data.aws_connect_contact_flow.default[each.key].contact_flow_id
    content     = each.value.content
  }

  lifecycle {
    precondition {
      condition     = data.aws_connect_contact_flow.default[each.key].type == each.value.type
      error_message = "The \"${each.key}\" flow is not of type ${each.value.type}."
    }
  }

  provisioner "local-exec" {
    command = "aws connect update-contact-flow-content --region \"$REGION\" --instance-id \"$INSTANCE_ID\" --contact-flow-id \"$FLOW_ID\" --content \"$CONTENT\""

    environment = {
      REGION              = split(":", var.instance_arn)[3]
      INSTANCE_ID         = self.triggers_replace.instance_id
      FLOW_ID             = self.triggers_replace.flow_id
      CONTENT             = self.triggers_replace.content
      AWS_PAGER           = ""
      AWS_CLI_AUTO_PROMPT = "off"
    }
  }
}
