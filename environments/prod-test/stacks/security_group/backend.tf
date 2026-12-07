terraform {
  backend "s3" {
    bucket       = "terraform-tfstate-production-1-bucket-10232"
    key          = "terraform-state/prod-test/us-east-1/security_group/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}
