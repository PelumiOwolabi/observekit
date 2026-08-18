data "aws_iam_policy_document" "ec2_assume_role" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

# Flask app instance role: write access to its CloudWatch Log Group, plus
# SSM so it can be reached via Session Manager without opening SSH to the
# internet.
resource "aws_iam_role" "flask_app" {
  name               = "${var.project_name}-flask-app"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume_role.json
}

data "aws_iam_policy_document" "flask_app_cloudwatch_logs" {
  statement {
    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents",
      "logs:DescribeLogStreams",
    ]
    resources = ["${aws_cloudwatch_log_group.flask_app.arn}:*"]
  }
}

resource "aws_iam_role_policy" "flask_app_cloudwatch_logs" {
  name   = "${var.project_name}-flask-app-cloudwatch-logs"
  role   = aws_iam_role.flask_app.id
  policy = data.aws_iam_policy_document.flask_app_cloudwatch_logs.json
}

resource "aws_iam_role_policy_attachment" "flask_app_ssm" {
  role       = aws_iam_role.flask_app.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "flask_app" {
  name = "${var.project_name}-flask-app"
  role = aws_iam_role.flask_app.name
}

# Monitoring instance role: SSM access only, so it can be reached via
# Session Manager. It doesn't write to CloudWatch Logs.
resource "aws_iam_role" "monitoring" {
  name               = "${var.project_name}-monitoring"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume_role.json
}

resource "aws_iam_role_policy_attachment" "monitoring_ssm" {
  role       = aws_iam_role.monitoring.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "monitoring" {
  name = "${var.project_name}-monitoring"
  role = aws_iam_role.monitoring.name
}
