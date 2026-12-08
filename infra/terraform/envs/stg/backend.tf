# Remote state bucket MUST be in mx-central-1 per account (see variables.tf).
terraform {
  backend "s3" {}
}