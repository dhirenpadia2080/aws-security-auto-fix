resource "aws_vpc" "test" {
  cidr_block = "10.20.0.0/16"
  tags       = { Name = "threat-response-test" }
}

resource "aws_security_group" "test" {
  name        = "threat-response-test"
  description = "Unsafe on purpose, attached to nothing"
  vpc_id      = aws_vpc.test.id
  tags        = { AutoFix = "true" }

  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_s3_bucket" "test" {
  bucket        = "threat-response-test-${local.account_id}"
  force_destroy = true
  tags          = { AutoFix = "true" }
}

resource "aws_s3_bucket_public_access_block" "test" {
  bucket                  = aws_s3_bucket.test.id
  block_public_acls       = false
  block_public_policy     = false
  ignore_public_acls      = false
  restrict_public_buckets = false
}

output "test_group_arn" {
  value = aws_security_group.test.arn
}

output "test_bucket_arn" {
  value = aws_s3_bucket.test.arn
}
