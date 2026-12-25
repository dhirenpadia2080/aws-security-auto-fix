resource "aws_cloudwatch_event_rule" "guardduty" {
  name = "threat-response-guardduty"

  event_pattern = jsonencode({
    source        = ["aws.guardduty"]
    "detail-type" = ["GuardDuty Finding"]
  })
}

resource "aws_cloudwatch_event_target" "guardduty_email" {
  rule = aws_cloudwatch_event_rule.guardduty.name
  arn  = aws_sns_topic.security_alerts.arn

  input_transformer {
    input_paths = {
      type     = "$.detail.type"
      severity = "$.detail.severity"
    }
    input_template = "\"GuardDuty alert: <type> | Severity: <severity>\""
  }
}

resource "aws_cloudwatch_event_rule" "securityhub" {
  name = "threat-response-securityhub"

  event_pattern = jsonencode({
    source        = ["aws.securityhub"]
    "detail-type" = ["Security Hub Findings - Imported"]
    detail = {
      findings = {
        Compliance = {
          Status            = ["FAILED"]
          SecurityControlId = ["S3.8", "EC2.19"]
        }
        RecordState = ["ACTIVE"]
        Workflow    = { Status = ["NEW"] }
      }
    }
  })
}

resource "aws_cloudwatch_event_target" "securityhub_email" {
  rule = aws_cloudwatch_event_rule.securityhub.name
  arn  = aws_sns_topic.security_alerts.arn

  input_transformer {
    input_paths = {
      title    = "$.detail.findings[0].Title"
      resource = "$.detail.findings[0].Resources[0].Id"
    }
    input_template = "\"Security Hub alert: <title> | <resource>\""
  }
}

resource "aws_sns_topic_policy" "allow_eventbridge" {
  arn = aws_sns_topic.security_alerts.arn

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AllowEventBridge"
      Effect    = "Allow"
      Principal = { Service = "events.amazonaws.com" }
      Action    = "sns:Publish"
      Resource  = aws_sns_topic.security_alerts.arn
    }]
  })
}
