#!/bin/bash
set -euo pipefail

dnf install -y amazon-cloudwatch-agent git python3-pip

mkdir -p "/var/log/${project_name}"

# --- App checkout + venv ---
APP_DIR="/opt/${project_name}"
if [ ! -d "$APP_DIR/.git" ]; then
  git clone --branch main --depth 1 "${github_repo_url}" "$APP_DIR"
fi

python3 -m venv "$APP_DIR/venv"
"$APP_DIR/venv/bin/pip" install -q --upgrade pip
"$APP_DIR/venv/bin/pip" install -q -r "$APP_DIR/app/requirements.txt"

# stdout/stderr (the app's JSON log lines) land in the file the CloudWatch
# agent below is configured to tail.
cat > "/etc/systemd/system/${project_name}.service" <<EOF
[Unit]
Description=${project_name} Flask app
After=network.target

[Service]
WorkingDirectory=$APP_DIR/app
Environment=METRICS_PORT=${metrics_port}
ExecStart=$APP_DIR/venv/bin/gunicorn --workers 1 --threads 4 --bind 0.0.0.0:${app_port} wsgi:app
Restart=on-failure
RestartSec=5
StandardOutput=append:/var/log/${project_name}/app.log
StandardError=append:/var/log/${project_name}/app.log

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable --now "${project_name}"

# --- CloudWatch agent (ships /var/log/${project_name}/app.log to CloudWatch Logs) ---
cat > /opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json <<EOF
{
  "logs": {
    "logs_collected": {
      "files": {
        "collect_list": [
          {
            "file_path": "/var/log/${project_name}/app.log",
            "log_group_name": "${log_group_name}",
            "log_stream_name": "{instance_id}",
            "timestamp_format": "%Y-%m-%dT%H:%M:%S.%f%z"
          }
        ]
      }
    }
  }
}
EOF

/opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
  -a fetch-config -m ec2 -s \
  -c file:/opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json
