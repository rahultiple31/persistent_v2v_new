variable "lambda_vpc" {
  type = object({
    subnet_ids         = list(string)
    security_group_ids = list(string)
  })
}

variable "otel_layer_arn" {
  type = string
}
