mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }
  mock_data "aws_region" {
    defaults = { region = "us-west-2" }
  }
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }
}

run "full_stack" {
  command = plan
  variables {
    critical_emails         = ["a@example.com"]
    warning_emails          = ["b@example.com", "c@example.com"]
    alb_arn_suffix          = "app/x/1"
    target_group_arn_suffix = "targetgroup/y/2"
    asg_name                = "ha-web-asg"
  }
  assert {
    condition     = length(aws_cloudwatch_metric_alarm.this) == 6
    error_message = "expected 6 metric alarms"
  }
  assert {
    condition     = length(aws_cloudwatch_composite_alarm.service_down) == 1
    error_message = "expected composite alarm"
  }
  assert {
    condition     = length(aws_sns_topic_subscription.email) == 3
    error_message = "expected 3 subscriptions"
  }
  assert {
    condition     = length(aws_cloudwatch_event_rule.asg_failures) == 1
    error_message = "expected ASG event rule"
  }
}

run "logs_only" {
  command = plan
  assert {
    condition     = length(aws_cloudwatch_metric_alarm.this) == 0 && length(aws_cloudwatch_composite_alarm.service_down) == 0
    error_message = "no infra alarms when inputs empty"
  }
}
