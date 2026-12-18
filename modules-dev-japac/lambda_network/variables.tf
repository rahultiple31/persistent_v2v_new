variable "vpc_id" {
  description = "Production VPC for the Lambdas and endpoints."
  type        = string
}

variable "lambda_subnet_ids" {
  description = "Lambda subnets. Their route tables get the DynamoDB gateway endpoint."
  type        = set(string)
}

variable "endpoint_subnet_ids" {
  description = "Subnets for the interface endpoints (one per AZ)."
  type        = set(string)
}

variable "name_prefix" {
  description = "Prefix for the security group and endpoint names."
  type        = string
  default     = "BTSGSD-DEV-JAPAC-LAMBDA"
}

variable "interface_endpoint_services" {
  description = "Interface endpoints to create: Name suffix => service (com.amazonaws.<region>.<service>). wisdom is the Q in Connect API."
  type        = map(string)
  default = {
    secretsmanager = "secretsmanager"
    transcribe     = "transcribe"
    connect        = "connect"
    wisdom         = "wisdom"
    lambda         = "lambda"
  }
}

variable "common_tags" {
  type    = map(string)
  default = {}
}
