variable "vpc_id" {
  description = "Production VPC containing the Lambda functions and interface endpoints."
  type        = string
}

variable "subnet_ids" {
  description = "Existing Lambda subnet IDs to verify against the production VPC."
  type        = set(string)
  default     = []
}

variable "common_tags" {
  description = "Tags to apply to the security group and its rule."
  type        = map(string)
  default     = {}
}
