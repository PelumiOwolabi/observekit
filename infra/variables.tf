variable "aws_region" {
  description = "AWS region to deploy into."
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Short name used to prefix and tag all resources."
  type        = string
  default     = "observekit"
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC."
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidr" {
  description = "CIDR block for the single public subnet both instances live in."
  type        = string
  default     = "10.0.1.0/24"
}

variable "admin_cidr" {
  description = "Your IP in CIDR notation (e.g. 203.0.113.5/32), allowed to reach Grafana (3000) and Prometheus (9090) on the monitoring instance."
  type        = string
}

variable "alert_email" {
  description = "Email address subscribed to the SNS alert topic. AWS sends a confirmation link to this address after apply; the subscription stays pending until it's clicked."
  type        = string
}

variable "flask_instance_type" {
  description = "Instance type for the Flask app EC2 instance."
  type        = string
  default     = "t3.micro"
}

variable "monitoring_instance_type" {
  description = "Instance type for the Prometheus + Grafana EC2 instance."
  type        = string
  default     = "t3.small"
}

variable "flask_app_port" {
  description = "Port the Flask application listens on for normal HTTP traffic."
  type        = number
  default     = 80
}

variable "flask_metrics_port" {
  description = "Port the Flask app's /metrics endpoint listens on, scraped by Prometheus."
  type        = number
  default     = 8000
}

variable "grafana_port" {
  description = "Port Grafana's web UI listens on."
  type        = number
  default     = 3000
}

variable "prometheus_port" {
  description = "Port Prometheus's web UI listens on."
  type        = number
  default     = 9090
}

variable "log_retention_days" {
  description = "Number of days to retain Flask app logs in CloudWatch Logs."
  type        = number
  default     = 14
}

variable "error_rate_threshold_percent" {
  description = "Error rate (as a percentage of requests returning 5xx) that triggers the CloudWatch alarm."
  type        = number
  default     = 5
}

variable "alarm_evaluation_period_seconds" {
  description = "Width, in seconds, of the evaluation window used by the error rate alarm."
  type        = number
  default     = 300
}

variable "github_repo" {
  description = "GitHub repo in 'owner/repo' form (e.g. 'sammyswiss10/observekit'). Used both to scope the GitHub Actions OIDC trust policy to this repo's main branch, and as the source the Flask instance clones its code from."
  type        = string
}
