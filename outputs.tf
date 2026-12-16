output "sns_topic_arns" {
  description = "Publish any other alarm here to centralize it"
  value       = { for k, t in aws_sns_topic.alerts : k => t.arn }
}

output "app_log_group" {
  value = aws_cloudwatch_log_group.app.name
}

output "dashboard_url" {
  value = "https://${data.aws_region.current.region}.console.aws.amazon.com/cloudwatch/home?region=${data.aws_region.current.region}#dashboards/dashboard/${aws_cloudwatch_dashboard.main.dashboard_name}"
}

output "alarm_names" {
  value = concat(
    [for a in aws_cloudwatch_metric_alarm.this : a.alarm_name],
    aws_cloudwatch_metric_alarm.alb_5xx_rate[*].alarm_name,
    aws_cloudwatch_composite_alarm.service_down[*].alarm_name,
    [aws_cloudwatch_metric_alarm.app_errors.alarm_name],
  )
}
