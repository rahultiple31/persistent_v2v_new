terraform {
  required_version = "<= 1.17.3"
  required_providers {
    aws = {
      source = "hashicorp/aws"
      version = "<= 6.75.0"
    }
  }
}

resource "aws_s3_bucket" "this" {
  bucket = var.bucket_name
}

module "encryption" {
  source = "../s3_bucket_encryption"

  bucket_name = aws_s3_bucket.this.id
}
