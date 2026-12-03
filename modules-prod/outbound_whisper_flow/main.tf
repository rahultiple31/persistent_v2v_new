module "flow" {
  source = "../connect_flow_resource"

  flow = merge(var.settings, {
    name        = "BTSGSD-PROD-US-OutboundWhisperFlow"
    type        = "OUTBOUND_WHISPER"
    description = "Imported flow: BTSGSD-PROD-US-OutboundWhisperFlow"
    content     = file("${path.module}/assets/BTSGSD-OutboundWhisperFlow.json")
  })
}
