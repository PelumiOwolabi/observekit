resource "aws_cloudwatch_log_group" "flask_app" {
  name              = "/${var.project_name}/flask-app"
  retention_in_days = var.log_retention_days

  tags = {
    Name = "${var.project_name}-flask-app-logs"
  }
}

resource "aws_sns_topic" "alerts" {
  name = "${var.project_name}-alerts"
}

resource "aws_sns_topic_subscription" "alerts_email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# Two log-based metrics drive the error rate: every "request completed" line
# has a numeric status_code, so >=200 counts all requests and >=500 counts
# only failures. Dividing one by the other in the alarm gives a true rate
# rather than a raw error count.
resource "aws_cloudwatch_log_metric_filter" "request_count" {
  name           = "${var.project_name}-request-count"
  log_group_name = aws_cloudwatch_log_group.flask_app.name
  pattern        = "{ $.status_code >= 200 }"

  metric_transformation {
    name          = "RequestCount"
    namespace     = var.project_name
    value         = "1"
    default_value = "0"
  }
}

resource "aws_cloudwatch_log_metric_filter" "error_count" {
  name           = "${var.project_name}-error-count"
  log_group_name = aws_cloudwatch_log_group.flask_app.name
  pattern        = "{ $.status_code >= 500 }"

  metric_transformation {
    name          = "ErrorCount"
    namespace     = var.project_name
    value         = "1"
    default_value = "0"
  }
}

resource "aws_cloudwatch_metric_alarm" "error_rate" {
  alarm_name          = "${var.project_name}-error-rate"
  alarm_description   = "Error rate exceeded ${var.error_rate_threshold_percent}% of requests over ${var.alarm_evaluation_period_seconds}s"
  comparison_operator = "GreaterThanThreshold"
  threshold           = var.error_rate_threshold_percent
  evaluation_periods  = 1
  datapoints_to_alarm = 1
  treat_missing_data  = "notBreaching"

  metric_query {
    id          = "errors"
    return_data = false

    metric {
      metric_name = aws_cloudwatch_log_metric_filter.error_count.metric_transformation[0].name
      namespace   = var.project_name
      period      = var.alarm_evaluation_period_seconds
      stat        = "Sum"
    }
  }

  metric_query {
    id          = "requests"
    return_data = false

    metric {
      metric_name = aws_cloudwatch_log_metric_filter.request_count.metric_transformation[0].name
      namespace   = var.project_name
      period      = var.alarm_evaluation_period_seconds
      stat        = "Sum"
    }
  }

  metric_query {
    id          = "error_rate"
    expression  = "(errors / requests) * 100"
    label       = "Error Rate (%)"
    return_data = true
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
  ok_actions    = [aws_sns_topic.alerts.arn]
}
