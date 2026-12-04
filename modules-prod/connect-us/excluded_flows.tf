# Forget legacy flow addresses from the former prod-us Connect module without
# deleting any flows that an earlier deployment may have created.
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
