variable "dry_run" {
  type    = string
  default = "true"
}

data "archive_file" "fixer" {
  type        = "zip"
  source_file = "${path.module}/lambda/fixer.py"
  output_path = "${path.module}/lambda/fixer.zip"
}

resource "aws_iam_role" "fixer" {
  name = "threat-response-fixer"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_cloudwatch_log_group" "fixer" {
  name              = "/aws/lambda/threat-response-fixer"
  retention_in_days = 7
}

resource "aws_iam_role_policy" "fixer" {
  name = "minimum-permissions"
  role = aws_iam_role.fixer.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:GetBucketTagging", "s3:PutBucketPublicAccessBlock"]
        Resource = "arn:aws:s3:::threat-response-test-*"
      },
      {
        Effect   = "Allow"
        Action   = "ec2:DescribeSecurityGroups"
        Resource = "*"
      },
      {
        Effect    = "Allow"
        Action    = "ec2:RevokeSecurityGroupIngress"
        Resource  = "arn:aws:ec2:${var.region}:${local.account_id}:security-group/*"
        Condition = { StringEquals = { "aws:ResourceTag/AutoFix" = "true" } }
      },
      {
        Effect   = "Allow"
        Action   = "sns:Publish"
        Resource = aws_sns_topic.security_alerts.arn
      },
      {
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "${aws_cloudwatch_log_group.fixer.arn}:*"
      }
    ]
  })
}

resource "aws_lambda_function" "fixer" {
  function_name    = "threat-response-fixer"
  role             = aws_iam_role.fixer.arn
  runtime          = "python3.13"
  handler          = "fixer.handler"
  filename         = data.archive_file.fixer.output_path
  source_code_hash = data.archive_file.fixer.output_base64sha256
  timeout          = 30

  environment {
    variables = {
      DRY_RUN   = var.dry_run
      TOPIC_ARN = aws_sns_topic.security_alerts.arn
    }
  }

  depends_on = [aws_iam_role_policy.fixer, aws_cloudwatch_log_group.fixer]
}

resource "aws_lambda_permission" "eventbridge" {
  statement_id  = "AllowEventBridge"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.fixer.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.securityhub.arn
}

resource "aws_cloudwatch_event_target" "fixer" {
  rule = aws_cloudwatch_event_rule.securityhub.name
  arn  = aws_lambda_function.fixer.arn
}
