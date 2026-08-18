output "flask_app_public_ip" {
  description = "Public IP of the Flask app instance."
  value       = aws_instance.flask_app.public_ip
}

output "flask_app_private_ip" {
  description = "Private IP of the Flask app instance (what Prometheus scrapes)."
  value       = aws_instance.flask_app.private_ip
}

output "monitoring_public_ip" {
  description = "Public IP of the Prometheus + Grafana instance."
  value       = aws_instance.monitoring.public_ip
}

output "grafana_url" {
  description = "Grafana UI, reachable only from admin_cidr."
  value       = "http://${aws_instance.monitoring.public_ip}:${var.grafana_port}"
}

output "prometheus_url" {
  description = "Prometheus UI, reachable only from admin_cidr."
  value       = "http://${aws_instance.monitoring.public_ip}:${var.prometheus_port}"
}

output "cloudwatch_log_group_name" {
  description = "CloudWatch Log Group receiving Flask app logs."
  value       = aws_cloudwatch_log_group.flask_app.name
}

output "sns_topic_arn" {
  description = "SNS topic ARN that the error rate alarm publishes to."
  value       = aws_sns_topic.alerts.arn
}

output "flask_app_instance_id" {
  description = "Instance ID of the Flask app instance. Set this as the FLASK_INSTANCE_ID GitHub repo secret."
  value       = aws_instance.flask_app.id
}

output "github_actions_deploy_role_arn" {
  description = "Role the GitHub Actions workflow assumes via OIDC. Set this as the AWS_DEPLOY_ROLE_ARN GitHub repo secret."
  value       = aws_iam_role.github_actions_deploy.arn
}
