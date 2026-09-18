resource "aws_route53_zone" "public" {
  name    = "demo-app.example"
  comment = "Public hosted zone for the demo app"

  tags = {
    App         = "vulnerable-demo-app-1"
    Environment = "demo"
  }
}

provider "aws" {
  region = "us-east-1"
  alias  = "kms_region"
}

data "aws_caller_identity" "current" {}

# Create a new KMS Key with a policy for DNSSEC
# If you already have a key, make sure the policy is correct and refer to your key in "aws_route53_key_signing_key" instead.
resource "aws_kms_key" "dnssec" {
  provider                 = aws.kms_region
  description              = "DNSSEC signing key for Route 53"
  deletion_window_in_days  = 7
  customer_master_key_spec = "ECC_NIST_P256"
  key_usage                = "SIGN_VERIFY"
  # Key Policy that allows Route 53 to use the KMS Key
  policy = jsonencode({
    Statement = [
      {
        "Sid" : "Allow Route 53 DNSSEC Service",
        "Effect" : "Allow",
        "Principal" : {
          "Service" : "dnssec-route53.amazonaws.com"
        },
        "Action" : ["kms:DescribeKey",
          "kms:GetPublicKey",
        "kms:Sign"],
        "Resource" : "*",
        "Condition" : {
          "StringEquals" : {
            "aws:SourceAccount" : "${data.aws_caller_identity.current.account_id}"
          },
          "ArnEquals" : {
            "aws:SourceArn" : "arn:aws:route53:::hostedzone/${aws_route53_zone.public.id}"
          }
        }
      },
      {
        "Sid" : "Allow Route 53 DNSSEC to CreateGrant",
        "Effect" : "Allow",
        "Principal" : {
          "Service" : "dnssec-route53.amazonaws.com"
        },
        "Action" : ["kms:CreateGrant"],
        "Resource" : "*",
        "Condition" : {
          "Bool" : {
            "kms:GrantIsForAWSResource" : true
          }
        }
      },
      {
        "Action" : "kms:*",
        "Effect" : "Allow",
        "Principal" : {
          "AWS" : "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
        },
        "Resource" : "*",
        "Sid" : "Enable IAM User Permissions"
      },
    ]
    "Version" = "2012-10-17"
  })
}

# Define a key signing key (KSK) for DNSSEC
resource "aws_route53_key_signing_key" "dnssec" {
  hosted_zone_id             = aws_route53_zone.public.id
  key_management_service_arn = aws_kms_key.dnssec.arn
  name                       = "dnssec-ksk"
  status                     = "ACTIVE"
}

# Enable DNSSEC for the hosted zone
resource "aws_route53_hosted_zone_dnssec" "public" {
  hosted_zone_id = aws_route53_zone.public.id
  depends_on = [
    aws_route53_key_signing_key.dnssec
  ]
}

resource "aws_route53_record" "app_a" {
  zone_id = aws_route53_zone.public.zone_id
  name    = "app.${aws_route53_zone.public.name}"
  type    = "A"
  ttl     = 300
  # TEST-NET-3 placeholder IP (non-routable, safe for examples)
  records = ["203.0.113.10"]
}
