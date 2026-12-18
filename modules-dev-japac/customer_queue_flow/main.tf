locals {
  # Prod console export (2026-12-10). The Lambda and data table are
  # placeholders filled below; the callback queues are placeholders that
  # dependency_names maps to queue names. The prompt, flow module and Lex
  # aliases keep the exported prod IDs and are re-resolved by name at plan time.
  export = file("${path.module}/assets/BTSGSD_Abbvie_CustomerQueueFlow.json")

  target_instance_id = split("/", var.settings.instance_arn)[1]
  target_account_id  = split(":", var.settings.instance_arn)[4]

  # Connect instances and AWS accounts in the export other than the target's
  # (for example a dev export); none may remain once the dependencies are
  # resolved for the target instance.
  source_references = distinct(concat(
    [for id in regexall("instance/([0-9a-f-]{36})", local.export)[*][0] : "instance/${id}" if id != local.target_instance_id],
    [for id in regexall("arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:([0-9]{12}):", local.export)[*][0] : ":${id}:" if id != local.target_account_id],
  ))
}

module "flow" {
  source = "../connect_flow_resource"
  flow = merge(var.settings, {
    name        = "BTSGSD-DEV-JAPAC-CustomerQueueFlow"
    type        = "CUSTOMER_QUEUE"
    description = "Imported flow: BTSGSD-DEV-JAPAC-CustomerQueueFlow"
    content = replace(
      replace(
        local.export,
        "__QUEUE_METRICS_LAMBDA_ARN__",
        var.settings.queue_metrics_lambda_arn
      ),
      "__SURVEY_DATA_TABLE_ID__",
      var.settings.survey_data_table_id
    )
    resolve_dependencies = true
    forbidden_references = local.source_references
  })
}
