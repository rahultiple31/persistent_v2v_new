variable "gateway_id" {
  type = string
}

variable "existing_target_id" {
  type = string
}

variable "existing_target_name" {
  type = string
}

variable "existing_lambda_arn" {
  type = string
}

variable "interaction_target_name" {
  type    = string
  default = "Target-2"
}

variable "interaction_lambda_arn" {
  type = string
}

variable "gateway_role_name" {
  description = "Name (not ARN) of the gateway's execution role; it is given permission to invoke interaction_lambda_arn."
  type        = string
}
