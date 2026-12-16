# One dashboard = single pane of glass. Widgets for skipped groups are left out.

locals {
  r = data.aws_region.current.region

  all_alarm_arns = concat(
    [for a in aws_cloudwatch_metric_alarm.this : a.arn],
    aws_cloudwatch_metric_alarm.alb_5xx_rate[*].arn,
    aws_cloudwatch_composite_alarm.service_down[*].arn,
    [aws_cloudwatch_metric_alarm.app_errors.arn],
  )

  widgets = concat(
    [{
      type       = "alarm", x = 0, y = 0, width = 24, height = 4
      properties = { title = "Alarm status", alarms = local.all_alarm_arns }
    }],

    [for w in [
      {
        type = "metric", x = 0, y = 4, width = 12, height = 6
        properties = {
          title = "ALB requests and 5xx", region = local.r, stat = "Sum", period = 60
          metrics = [
            ["AWS/ApplicationELB", "RequestCount", "LoadBalancer", var.alb_arn_suffix],
            [".", "HTTPCode_ELB_5XX_Count", ".", "."],
            [".", "HTTPCode_Target_5XX_Count", ".", "."],
          ]
        }
      },
      {
        type = "metric", x = 12, y = 4, width = 12, height = 6
        properties = {
          title = "Latency (s)", region = local.r, period = 60
          metrics = [
            ["AWS/ApplicationELB", "TargetResponseTime", "LoadBalancer", var.alb_arn_suffix, { stat = "p50" }],
            ["...", { stat = "p95" }],
            ["...", { stat = "p99" }],
          ]
        }
      },
    ] : w if local.alb_on],

    [for w in [{
      type = "metric", x = 0, y = 10, width = 12, height = 6
      properties = {
        title = "Target health", region = local.r, stat = "Average", period = 60
        metrics = [
          ["AWS/ApplicationELB", "HealthyHostCount", "TargetGroup", var.target_group_arn_suffix, "LoadBalancer", var.alb_arn_suffix],
          [".", "UnHealthyHostCount", ".", ".", ".", "."],
        ]
      }
    }] : w if local.tg_on],

    [for w in [{
      type = "metric", x = 12, y = 10, width = 12, height = 6
      properties = {
        title = "ASG CPU % and in-service", region = local.r, period = 300
        metrics = [
          ["AWS/EC2", "CPUUtilization", "AutoScalingGroupName", var.asg_name, { stat = "Average" }],
          ["AWS/AutoScaling", "GroupInServiceInstances", "AutoScalingGroupName", var.asg_name, { stat = "Minimum", yAxis = "right" }],
        ]
      }
    }] : w if local.asg_on],

    [{
      type = "log", x = 0, y = 16, width = 24, height = 6
      properties = {
        title  = "Latest app errors"
        region = local.r
        query  = "SOURCE '${aws_cloudwatch_log_group.app.name}' | fields @timestamp, @message | filter @message like /ERROR|Exception|FATAL/ | sort @timestamp desc | limit 50"
      }
    }],
  )
}

resource "aws_cloudwatch_dashboard" "main" {
  dashboard_name = "${local.name}-overview"
  dashboard_body = jsonencode({ widgets = local.widgets })
}
