# One KMS key + two SNS topics (critical / warning) = the central alert bus.
# Every alarm and event rule in the account can publish here.

locals {
  name       = "${var.project}-${var.env}"
  account_id = data.aws_caller_identity.current.account_id
  severities = toset(["critical", "warning"])

  subscribers = {
    critical = var.critical_emails
    warning  = var.warning_emails
  }
}

# Customer-managed key. The AWS-managed alias/aws/sns key does NOT let
# CloudWatch or EventBridge publish, so encrypted topics need a CMK.
data "aws_iam_policy_document" "kms" {
  statement {
    sid       = "AccountAdmin"
    actions   = ["kms:*"]
    resources = ["*"]
    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${local.account_id}:root"]
    }
  }

  statement {
    sid       = "AllowAlarmAndEventPublishers"
    actions   = ["kms:Decrypt", "kms:GenerateDataKey*"]
    resources = ["*"]
    principals {
      type        = "Service"
      identifiers = ["cloudwatch.amazonaws.com", "events.amazonaws.com"]
    }
  }
}

resource "aws_kms_key" "alerts" {
  description         = "${local.name} SNS alert encryption"
  enable_key_rotation = true
  policy              = data.aws_iam_policy_document.kms.json
}

resource "aws_kms_alias" "alerts" {
  name          = "alias/${local.name}-alerts"
  target_key_id = aws_kms_key.alerts.key_id
}

resource "aws_sns_topic" "alerts" {
  for_each          = local.severities
  name              = "${local.name}-alerts-${each.key}"
  kms_master_key_id = aws_kms_key.alerts.arn
}

data "aws_iam_policy_document" "topic" {
  for_each = local.severities

  statement {
    sid       = "AllowCloudWatchAndEventBridge"
    actions   = ["SNS:Publish"]
    resources = [aws_sns_topic.alerts[each.key].arn]
    principals {
      type        = "Service"
      identifiers = ["cloudwatch.amazonaws.com", "events.amazonaws.com"]
    }
    # Stop other accounts' alarms from using this topic (confused deputy).
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
  }
}

resource "aws_sns_topic_policy" "alerts" {
  for_each = local.severities
  arn      = aws_sns_topic.alerts[each.key].arn
  policy   = data.aws_iam_policy_document.topic[each.key].json
}

resource "aws_sns_topic_subscription" "email" {
  for_each = {
    for pair in flatten([
      for sev, emails in local.subscribers : [
        for e in emails : { key = "${sev}:${e}", sev = sev, email = e }
      ]
    ]) : pair.key => pair
  }

  topic_arn = aws_sns_topic.alerts[each.value.sev].arn
  protocol  = "email"
  endpoint  = each.value.email
}
