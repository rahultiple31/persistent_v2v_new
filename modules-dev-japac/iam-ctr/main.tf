resource "aws_iam_policy" "ctr" {
  name   = var.policy_name
  policy = jsonencode(local.reporting_policy)
}

resource "aws_iam_role_policy_attachment" "ctr" {
  for_each = var.role_names

  role       = each.value
  policy_arn = aws_iam_policy.ctr.arn
}

locals {
  reporting_policy = {
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["connect:SearchContacts", "connect:DescribeContact", "connect:GetContactAttributes", "connect:DescribeUser", "connect:DescribeQueue"]
        Resource = "*"
      },
      {
        Effect   = "Allow"
        Action   = ["s3:PutObject", "s3:AbortMultipartUpload"]
        Resource = "${var.reporting_bucket_arn}/*"
      },
      {
        Effect   = "Allow"
        Action   = ["kms:GenerateDataKey", "kms:Decrypt"]
        Resource = var.reporting_kms_key_arn
      }
    ]
  }
}
variable "reporting_bucket_arn" {
  type = string
}
variable "reporting_kms_key_arn" {
  type = string
}
