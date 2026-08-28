data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

resource "aws_instance" "flask_app" {
  ami                    = data.aws_ami.al2023.id
  instance_type          = var.flask_instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.flask_app.id]
  iam_instance_profile   = aws_iam_instance_profile.flask_app.name

  user_data = templatefile("${path.module}/templates/flask_user_data.sh.tpl", {
    project_name    = var.project_name
    log_group_name  = aws_cloudwatch_log_group.flask_app.name
    github_repo_url = "https://github.com/${var.github_repo}.git"
    app_port        = var.flask_app_port
    metrics_port    = var.flask_metrics_port
  })

  tags = {
    Name = "${var.project_name}-flask-app"
  }
}

resource "aws_instance" "monitoring" {
  ami                    = data.aws_ami.al2023.id
  instance_type          = var.monitoring_instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.monitoring.id]
  iam_instance_profile   = aws_iam_instance_profile.monitoring.name

  root_block_device {
    # Must be >= the AMI's root snapshot size (this AL2023 variant's is 30GB)
    # or RunInstances rejects it with InvalidBlockDeviceMapping.
    volume_size = 30
    volume_type = "gp3"
  }

  user_data = templatefile("${path.module}/templates/monitoring_user_data.sh.tpl", {
    prometheus_config = templatefile("${path.module}/../monitoring/prometheus/prometheus.yml.tpl", {
      flask_private_ip = aws_instance.flask_app.private_ip
      metrics_port     = var.flask_metrics_port
    })
    grafana_datasource_config  = file("${path.module}/../monitoring/grafana/provisioning/datasources/datasource.yml")
    grafana_dashboard_provider = file("${path.module}/../monitoring/grafana/provisioning/dashboards/dashboards.yml")
    grafana_dashboard_json     = file("${path.module}/../monitoring/grafana/dashboards/observekit-overview.json")
  })

  tags = {
    Name = "${var.project_name}-monitoring"
  }
}
