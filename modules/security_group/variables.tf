variable "security_group_name" {
  type = string
}
variable "description" {
  type    = string
  default = "Managed by Terraform"
}
variable "vpc_id" {
  type = string
}
variable "tags" {
  type    = map(string)
  default = {}
}
variable "ingress_rules" {
  type = map(object({
    description = string
    cidr_ipv4   = string
    ip_protocol = string
    from_port   = optional(number)
    to_port     = optional(number)
  }))
  default = {}
}
variable "egress_rules" {
  type = map(object({
    description = string
    cidr_ipv4   = string
    ip_protocol = string
    from_port   = optional(number)
    to_port     = optional(number)
  }))
  default = {}
}
