# Central app log group + metric filter that turns ERROR lines into a metric.
# Point the CloudWatch agent (or any log shipper) on the instances at this group.

resource "aws_cloudwatch_log_group" "app" {
  name              = "/${var.project}/${var.env}/app"
  retention_in_days = var.log_retention_days
}

resource "aws_cloudwatch_log_metric_filter" "app_errors" {
  name           = "${local.name}-app-errors"
  log_group_name = aws_cloudwatch_log_group.app.name
  pattern        = "?ERROR ?Exception ?FATAL"

  metric_transformation {
    name          = "AppErrorCount"
    namespace     = "${var.project}/${var.env}"
    value         = "1"
    default_value = "0"
  }
}

resource "aws_cloudwatch_metric_alarm" "app_errors" {
  alarm_name          = "${local.name}-app-errors"
  alarm_description   = "[WARNING] > ${var.app_error_threshold} ERROR log lines in 5 min. Logs: ${aws_cloudwatch_log_group.app.name}"
  namespace           = "${var.project}/${var.env}"
  metric_name         = "AppErrorCount"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = var.app_error_threshold
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"

  alarm_actions = [aws_sns_topic.alerts["warning"].arn]
  ok_actions    = [aws_sns_topic.alerts["warning"].arn]

  depends_on = [aws_cloudwatch_log_metric_filter.app_errors]
}
