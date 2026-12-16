variable "region" {
  description = "AWS region"
  type        = string
  default     = "us-west-2"
}

variable "project" {
  description = "Name prefix for all resources"
  type        = string
  default     = "ha-web"
}

variable "env" {
  description = "Environment name (dev, stage, prod)"
  type        = string
  default     = "dev"
}

# ---------- Who gets alerts ----------
variable "critical_emails" {
  description = "Emails for CRITICAL alerts (page-worthy). Each address must confirm the subscription."
  type        = list(string)
  default     = []
}

variable "warning_emails" {
  description = "Emails for WARNING alerts (look during work hours)."
  type        = list(string)
  default     = []
}

# ---------- What to watch (leave "" to skip that group of alarms) ----------
variable "alb_arn_suffix" {
  description = "ALB arn_suffix, e.g. app/ha-web-alb/abc123. Empty = no ALB alarms."
  type        = string
  default     = ""
}

variable "target_group_arn_suffix" {
  description = "Target group arn_suffix, e.g. targetgroup/ha-web-tg/def456. Needed for host-health alarms."
  type        = string
  default     = ""
}

variable "asg_name" {
  description = "Auto Scaling group name. Empty = no ASG/EC2 alarms."
  type        = string
  default     = ""
}

variable "asg_min_size" {
  description = "ASG min size. Alarm fires when in-service instances drop below this."
  type        = number
  default     = 2
}

# ---------- Thresholds ----------
variable "cpu_high_percent" {
  type    = number
  default = 80
}

variable "alb_5xx_rate_percent" {
  description = "Critical when ALB+target 5xx responses exceed this % of requests"
  type        = number
  default     = 5
}

variable "latency_p95_seconds" {
  type    = number
  default = 1
}

variable "app_error_threshold" {
  description = "App log ERROR lines per 5 minutes before WARNING"
  type        = number
  default     = 10
}

variable "log_retention_days" {
  type    = number
  default = 30
}
