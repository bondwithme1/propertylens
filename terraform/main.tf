terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = "eu-west-2"
}

resource "aws_s3_bucket" "tfstate" {
  bucket = "propertylens-tfstate-abiodun"

  lifecycle {
    prevent_destroy = true
  }
}