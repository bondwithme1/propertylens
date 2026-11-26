terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    snowflake = {
      source  = "snowflakedb/snowflake"
      version = "~> 2.20"
    }
  }

  backend "s3" {
    bucket       = "propertylens-tfstate-abiodun"
    key          = "terraform.tfstate"
    region       = "eu-west-2"
    encrypt      = true
    use_lockfile = true
  }
}

# ---------------------------------------------------------------
# Providers
# ---------------------------------------------------------------

provider "aws" {
  region = "eu-west-2"
}

provider "snowflake" {
  organization_name = "YQBDZHN"
  account_name      = "HM86666"
  user              = "TERRAFORM_SVC"
  role              = "ACCOUNTADMIN"
  authenticator     = "SNOWFLAKE_JWT"
  private_key       = file(pathexpand("~/.snowflake/terraform_key.p8"))
}

# ---------------------------------------------------------------
# State bucket: Terraform's memory box
# ---------------------------------------------------------------

resource "aws_s3_bucket" "tfstate" {
  bucket = "propertylens-tfstate-abiodun"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  versioning_configuration {
    status = "Enabled"
  }
}

# ---------------------------------------------------------------
# Bronze bucket: raw data from all 3 sources lands here
# ---------------------------------------------------------------

resource "aws_s3_bucket" "bronze" {
  bucket = "propertylens-bronze-abiodun"
}

resource "aws_s3_bucket_public_access_block" "bronze" {
  bucket = aws_s3_bucket.bronze.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ---------------------------------------------------------------
# Snowflake connection test: only reads, creates nothing
# ---------------------------------------------------------------

data "snowflake_databases" "all" {
  with_describe   = false
  with_parameters = false
}
variable "snowflake_iam_user_arn" { type = string }
variable "snowflake_external_id"  { type = string }

data "aws_iam_policy_document" "snowflake_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "AWS"
      identifiers = [var.snowflake_iam_user_arn]
    }
    condition {
      test     = "StringEquals"
      variable = "sts:ExternalId"
      values   = [var.snowflake_external_id]
    }
  }
}

resource "aws_iam_role" "snowflake_s3" {
  name               = "propertylens-snowflake-s3"
  assume_role_policy = data.aws_iam_policy_document.snowflake_trust.json
}

data "aws_iam_policy_document" "snowflake_s3_read" {
  statement {
    actions   = ["s3:GetObject", "s3:GetObjectVersion"]
    resources = ["${aws_s3_bucket.bronze.arn}/price_paid/*"]
  }
  statement {
    actions   = ["s3:ListBucket", "s3:GetBucketLocation"]
    resources = [aws_s3_bucket.bronze.arn]
  }
}

resource "aws_iam_role_policy" "snowflake_s3_read" {
  name   = "snowflake-read-bronze"
  role   = aws_iam_role.snowflake_s3.id
  policy = data.aws_iam_policy_document.snowflake_s3_read.json
}