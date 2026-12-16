# All simple metric alarms are data in one map -> one resource block.
# Add a new alarm = add one map entry.

locals {
  alb_on = var.alb_arn_suffix != ""
  tg_on  = local.alb_on && var.target_group_arn_suffix != ""
  asg_on = var.asg_name != ""

  alb_dim = { LoadBalancer = var.alb_arn_suffix }
  tg_dim  = { LoadBalancer = var.alb_arn_suffix, TargetGroup = var.target_group_arn_suffix }
  asg_dim = { AutoScalingGroupName = var.asg_name }

  # Every entry has the same keys (Terraform needs one object type).
  # stat XOR ext_stat; "on" decides if the alarm is created.
  all_alarms = {
    alb-latency-p95 = {
      on      = local.alb_on, severity = "warning", ns = "AWS/ApplicationELB", metric = "TargetResponseTime", dims = local.alb_dim
      stat    = null, ext_stat = "p95", period = 60, threshold = var.latency_p95_seconds, op = "GreaterThanThreshold"
      periods = 5, points = 3, missing = "notBreaching"
      desc    = "p95 latency > ${var.latency_p95_seconds}s in 3 of 5 minutes"
    }
    tg-unhealthy-hosts = {
      on      = local.tg_on, severity = "critical", ns = "AWS/ApplicationELB", metric = "UnHealthyHostCount", dims = local.tg_dim
      stat    = "Maximum", ext_stat = null, period = 60, threshold = 0, op = "GreaterThanThreshold"
      periods = 3, points = 2, missing = "notBreaching"
      desc    = "At least one target failed ALB health checks"
    }
    tg-no-healthy-hosts = {
      on      = local.tg_on, severity = "critical", ns = "AWS/ApplicationELB", metric = "HealthyHostCount", dims = local.tg_dim
      stat    = "Minimum", ext_stat = null, period = 60, threshold = 1, op = "LessThanThreshold"
      periods = 2, points = 2, missing = "breaching"
      desc    = "No healthy targets: site is DOWN"
    }
    asg-cpu-high = {
      on      = local.asg_on, severity = "warning", ns = "AWS/EC2", metric = "CPUUtilization", dims = local.asg_dim
      stat    = "Average", ext_stat = null, period = 300, threshold = var.cpu_high_percent, op = "GreaterThanThreshold"
      periods = 3, points = 3, missing = "missing"
      desc    = "ASG avg CPU > ${var.cpu_high_percent}% for 15 min (scaling may be capped at max)"
    }
    asg-status-check-failed = {
      on      = local.asg_on, severity = "critical", ns = "AWS/EC2", metric = "StatusCheckFailed", dims = local.asg_dim
      stat    = "Maximum", ext_stat = null, period = 60, threshold = 0, op = "GreaterThanThreshold"
      periods = 2, points = 2, missing = "notBreaching"
      desc    = "An instance in the ASG failed EC2 status checks"
    }
    asg-capacity-low = {
      on      = local.asg_on, severity = "critical", ns = "AWS/AutoScaling", metric = "GroupInServiceInstances", dims = local.asg_dim
      stat    = "Minimum", ext_stat = null, period = 60, threshold = var.asg_min_size, op = "LessThanThreshold"
      periods = 5, points = 5, missing = "breaching"
      desc    = "In-service instances < min size (${var.asg_min_size}) for 5 min"
    }
  }

  metric_alarms = { for k, v in local.all_alarms : k => v if v.on }
}

resource "aws_cloudwatch_metric_alarm" "this" {
  for_each = local.metric_alarms

  alarm_name          = "${local.name}-${each.key}"
  alarm_description   = "[${upper(each.value.severity)}] ${each.value.desc}"
  namespace           = each.value.ns
  metric_name         = each.value.metric
  dimensions          = each.value.dims
  statistic           = each.value.stat
  extended_statistic  = each.value.ext_stat
  period              = each.value.period
  evaluation_periods  = each.value.periods
  datapoints_to_alarm = each.value.points
  threshold           = each.value.threshold
  comparison_operator = each.value.op
  treat_missing_data  = each.value.missing

  alarm_actions = [aws_sns_topic.alerts[each.value.severity].arn]
  ok_actions    = [aws_sns_topic.alerts[each.value.severity].arn]
}

# 5xx as a RATE (not a raw count), so it means the same at 10 rps and 10k rps.
resource "aws_cloudwatch_metric_alarm" "alb_5xx_rate" {
  count = local.alb_on ? 1 : 0

  alarm_name          = "${local.name}-alb-5xx-rate"
  alarm_description   = "[CRITICAL] 5xx > ${var.alb_5xx_rate_percent}% of requests"
  comparison_operator = "GreaterThanThreshold"
  threshold           = var.alb_5xx_rate_percent
  evaluation_periods  = 5
  datapoints_to_alarm = 3
  treat_missing_data  = "notBreaching"

  metric_query {
    id          = "rate"
    expression  = "IF(req > 50, 100 * (FILL(elb5xx,0) + FILL(tgt5xx,0)) / req, 0)"
    label       = "5xx %"
    return_data = true
  }

  dynamic "metric_query" {
    for_each = {
      req    = "RequestCount"
      elb5xx = "HTTPCode_ELB_5XX_Count"
      tgt5xx = "HTTPCode_Target_5XX_Count"
    }
    content {
      id = metric_query.key
      metric {
        namespace   = "AWS/ApplicationELB"
        metric_name = metric_query.value
        dimensions  = local.alb_dim
        period      = 60
        stat        = "Sum"
      }
    }
  }

  alarm_actions = [aws_sns_topic.alerts["critical"].arn]
  ok_actions    = [aws_sns_topic.alerts["critical"].arn]
}

# One "service down" signal that rolls up the symptoms -> fewer duplicate pages.
resource "aws_cloudwatch_composite_alarm" "service_down" {
  count = local.tg_on ? 1 : 0

  alarm_name        = "${local.name}-SERVICE-DOWN"
  alarm_description = "[CRITICAL] No healthy hosts OR high 5xx rate"
  alarm_rule = join(" OR ", [
    "ALARM(\"${aws_cloudwatch_metric_alarm.this["tg-no-healthy-hosts"].alarm_name}\")",
    "ALARM(\"${aws_cloudwatch_metric_alarm.alb_5xx_rate[0].alarm_name}\")",
  ])

  alarm_actions = [aws_sns_topic.alerts["critical"].arn]
  ok_actions    = [aws_sns_topic.alerts["critical"].arn]
}
