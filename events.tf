# Events that have no metric: ASG launch/terminate failures -> SNS.
# (Example: bad AMI, no capacity in AZ, launch template error.)

resource "aws_cloudwatch_event_rule" "asg_failures" {
  count       = local.asg_on ? 1 : 0
  name        = "${local.name}-asg-failures"
  description = "ASG could not launch or terminate an instance"

  event_pattern = jsonencode({
    source        = ["aws.autoscaling"]
    "detail-type" = ["EC2 Instance Launch Unsuccessful", "EC2 Instance Terminate Unsuccessful"]
    detail        = { AutoScalingGroupName = [var.asg_name] }
  })
}

resource "aws_cloudwatch_event_target" "asg_failures" {
  count = local.asg_on ? 1 : 0
  rule  = aws_cloudwatch_event_rule.asg_failures[0].name
  arn   = aws_sns_topic.alerts["critical"].arn

  input_transformer {
    input_paths = {
      type   = "$.detail-type"
      asg    = "$.detail.AutoScalingGroupName"
      reason = "$.detail.StatusMessage"
    }
    input_template = "\"[CRITICAL] <type> in ASG <asg>: <reason>\""
  }
}
