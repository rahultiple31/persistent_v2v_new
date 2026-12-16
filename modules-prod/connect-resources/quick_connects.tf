# Phone-number quick connects (decision D6: off unless create_quick_connects
# is true). One per entry in phone_quick_connects (display name => E.164
# number). They are attached to the US and LATAM main queues (queues.tf), so
# agents working those queues see them in the Contact Control Panel.
#
# Transfers to an external number need outbound calling on the instance and
# an outbound caller ID on the agent's outbound queue (outbound_caller_id_number_id).
resource "aws_connect_quick_connect" "phone" {
  for_each = var.create_quick_connects ? var.phone_quick_connects : {}

  instance_id = local.instance_id
  name        = each.key
  description = "Transfer to ${each.key} (${each.value})"

  quick_connect_config {
    quick_connect_type = "PHONE_NUMBER"

    phone_config {
      phone_number = each.value
    }
  }

  tags = merge(var.tags, { Name = each.key })
}

locals {
  phone_quick_connect_ids = [for name in sort(keys(aws_connect_quick_connect.phone)) : aws_connect_quick_connect.phone[name].quick_connect_id]
}
