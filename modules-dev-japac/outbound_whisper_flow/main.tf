module "flow" {
  source = "../connect_flow_resource"

  flow = merge(var.settings, {
    name        = "BTSGSD-DEV-JAPAC-OutboundWhisperFlow"
    type        = "OUTBOUND_WHISPER"
    description = "Imported flow: BTSGSD-DEV-JAPAC-OutboundWhisperFlow"
    content     = file("${path.module}/assets/BTSGSD-OutboundWhisperFlow.json")
  })
}
