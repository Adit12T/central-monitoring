# Central Monitoring and Alerting (CloudWatch + SNS)

This Terraform stack gives one place for alarms, logs, dashboards and alerts.

## What it creates

| Part | Resource | Purpose |
|---|---|---|
| Alert bus | 2 SNS (Simple Notification Service) topics: `critical`, `warning` | All alarms and events send here. |
| Encryption | 1 KMS (Key Management Service) customer-managed key | Encrypts the topics. CloudWatch and EventBridge can use it. |
| Metric alarms | ALB (Application Load Balancer), target group, ASG (Auto Scaling Group), EC2 (Elastic Compute Cloud) | See the alarm table. |
| Composite alarm | `SERVICE-DOWN` | One page when there are no healthy hosts OR the 5xx rate is high. |
| Logs | `/<project>/<env>/app` log group + metric filter | Counts `ERROR`, `Exception`, `FATAL` lines. |
| Events | EventBridge rule | Sends ASG launch/terminate failures to `critical`. |
| Dashboard | `<project>-<env>-overview` | Alarm status, traffic, latency, host health, CPU, latest errors. |

## Alarms

| Alarm | Severity | Fires when |
|---|---|---|
| `alb-5xx-rate` | Critical | 5xx > 5% of requests (3 of 5 min). Ignored below 50 req/min. |
| `alb-latency-p95` | Warning | p95 latency > 1 s (3 of 5 min) |
| `tg-unhealthy-hosts` | Critical | 1 or more targets fail health checks |
| `tg-no-healthy-hosts` | Critical | 0 healthy targets |
| `asg-cpu-high` | Warning | Average CPU > 80% for 15 min |
| `asg-status-check-failed` | Critical | An instance fails EC2 status checks |
| `asg-capacity-low` | Critical | In-service instances < min size for 5 min |
| `app-errors` | Warning | > 10 error log lines in 5 min |
| `SERVICE-DOWN` | Critical | `tg-no-healthy-hosts` OR `alb-5xx-rate` |

Each alarm sends an ALARM message and an OK message.

If you leave `alb_arn_suffix`, `target_group_arn_suffix` or `asg_name` empty, Terraform skips that alarm group.

## Prerequisites

1. Install Terraform 1.5 or later.
2. Configure AWS credentials with permission for CloudWatch, SNS, KMS, EventBridge and Logs.
3. Get these values from your web app stack: ALB `arn_suffix`, target group `arn_suffix`, ASG name.

## Procedure: deploy

1. Copy the example variables file:
   ```bash
   cp terraform.tfvars.example terraform.tfvars
   ```
2. Edit `terraform.tfvars`. Set your emails and your ALB, target group and ASG values.
3. Do not commit `terraform.tfvars`. Add it to `.gitignore`.
4. Run:
   ```bash
   terraform init
   terraform plan
   terraform apply
   ```
5. Open each subscription email. Click **Confirm subscription**. SNS does not send alerts until you confirm.

## Procedure: use as a module in the HA web app stack

1. Put this folder next to the web app stack.
2. Remove the `provider` block from `versions.tf` in this folder. The parent stack gives the provider.
3. Add this to the web app stack:
   ```hcl
   module "monitoring" {
     source                  = "../central-monitoring"
     project                 = var.project
     env                     = "prod"
     critical_emails         = ["oncall@example.com"]
     warning_emails          = ["team@example.com"]
     alb_arn_suffix          = aws_lb.this.arn_suffix
     target_group_arn_suffix = aws_lb_target_group.this.arn_suffix
     asg_name                = aws_autoscaling_group.this.name
     asg_min_size            = var.asg_min
   }
   ```
4. Change `aws_lb.this`, `aws_lb_target_group.this` and `aws_autoscaling_group.this` to your resource names.

## Procedure: send app logs to the log group

1. Install the CloudWatch agent on the instances (in the launch template user data).
2. Set the agent `log_group_name` to the `app_log_group` output.
3. Attach the `CloudWatchAgentServerPolicy` managed policy to the instance role.

Note: the agent also sends memory and disk metrics. EC2 does not send these by default.

## Procedure: test the alert path

1. Force an alarm to ALARM state:
   ```bash
   aws cloudwatch set-alarm-state \
     --alarm-name ha-web-dev-app-errors \
     --state-value ALARM \
     --state-reason "manual test"
   ```
2. Make sure that you get the email.
3. The alarm goes back to OK at the next evaluation.

## Procedure: add an alarm

1. Open `alarms.tf`.
2. Add one entry to `local.all_alarms`. Use the same keys as the other entries.
3. Set `on = true`, or set it to a flag such as `local.asg_on`.
4. Run `terraform plan`.

## Procedure: send other alarms to this bus

Use the `sns_topic_arns` output as `alarm_actions` in any other stack in the same account.

## Run the tests

CI runs the same checks on every pull request (`.github/workflows/terraform.yml`).

The tests use a mock AWS provider. They do not need credentials.

```bash
terraform init -backend=false
terraform test
```

## Cost (approximate)

- Standard metric alarms: about $0.10 each per month.
- Composite alarm: about $0.50 per month.
- KMS key: $1 per month.
- Dashboard: first 3 dashboards free, then $3 per month.
- Logs: pay for ingest and storage. `log_retention_days` limits storage.

## License

All rights reserved. See `LICENSE`.

Check the current AWS pricing page before you deploy.

## Possible next steps

- Add a Slack or Teams channel with AWS Chatbot on the `critical` topic.
- Add `aws_cloudwatch_metric_alarm` anomaly detection for request count.
- For many accounts: use CloudWatch cross-account observability to send metrics to one monitoring account.
