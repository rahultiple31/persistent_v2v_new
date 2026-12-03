# Retain any existing flows when releasing them from the prod-us Terraform state.
removed {
  from = aws_connect_contact_flow.placeholder

  lifecycle {
    destroy = false
  }
}

removed {
  from = aws_connect_contact_flow.transfer_to_agent_customer_queue

  lifecycle {
    destroy = false
  }
}

removed {
  from = aws_connect_contact_flow.outbound_whisper

  lifecycle {
    destroy = false
  }
}

removed {
  from = aws_connect_contact_flow.agent_to_agent_transfer

  lifecycle {
    destroy = false
  }
}
