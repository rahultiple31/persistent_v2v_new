# Package the source using the module name expected by the Python handler.
data "archive_file" "export" {
  type                    = "zip"
  source_content          = file(var.source_file == null ? "${path.module}/src/lambda_function_ctr_export.py" : var.source_file)
  source_content_filename = "${split(".", var.handler)[0]}.py"
  output_path             = "${path.root}/metadata/lambda/${var.function_name}.zip"
}

module "application_signals" {
  source         = "../lambda-application-signals"
  otel_layer_arn = var.otel_layer_arn
  role_name      = aws_iam_role.execution["lambda"].name

  # As in dev: no AWSXRayDaemonWriteAccess on this role.
  attach_xray_policy = false
}

# Deploy the core security group before planning these Lambda settings.


resource "aws_lambda_function" "export" {
  code_signing_config_arn = var.code_signing_config_arn

  layers = [module.application_signals.layer_arn]

  tracing_config {
    mode = "Active"
  }

  function_name    = var.function_name
  role             = aws_iam_role.execution["lambda"].arn
  runtime          = var.runtime
  handler          = var.handler
  architectures    = var.architectures
  memory_size      = var.memory_size
  timeout          = var.timeout
  package_type     = "Zip"
  filename         = data.archive_file.export.output_path
  source_code_hash = data.archive_file.export.output_base64sha256
  tags             = local.effective_tags

  ephemeral_storage {
    size = var.ephemeral_storage_size
  }

  vpc_config {
    # Lambda derives the VPC from these subnet IDs.
    subnet_ids         = var.lambda_vpc.subnet_ids
    security_group_ids = var.lambda_vpc.security_group_ids

    ipv6_allowed_for_dual_stack = false
  }

  # As in dev: no AWS_LAMBDA_EXEC_WRAPPER, so the ADOT layer does not
  # instrument this function (no Application Signals data from it).
  environment {
    variables = merge(var.environment_variables, {
      CONNECT_INSTANCE_ID = data.aws_connect_instance.selected.id
      S3_BUCKET           = var.s3_bucket_name
      S3_PREFIX           = local.s3_prefix_by_area[var.deployment_area]
      S3_REGION           = data.aws_region.current.region
      }, {
      for name, value in module.application_signals.environment_variables :
      name => value if name != "AWS_LAMBDA_EXEC_WRAPPER"
    })
  }

  logging_config {
    log_format = "Text"
    log_group  = aws_cloudwatch_log_group.daily_export.name
  }

  depends_on = [
    aws_iam_role_policy_attachment.lambda_vpc_access,
  ]
}
