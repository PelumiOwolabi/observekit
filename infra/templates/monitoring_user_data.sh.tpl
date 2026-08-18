#!/bin/bash
set -euo pipefail

# --- Prometheus ---
PROM_VERSION="2.53.0"
id -u prometheus &>/dev/null || useradd --no-create-home --shell /usr/sbin/nologin prometheus

mkdir -p /etc/prometheus /var/lib/prometheus
cd /tmp
curl -sLO "https://github.com/prometheus/prometheus/releases/download/v$PROM_VERSION/prometheus-$PROM_VERSION.linux-amd64.tar.gz"
tar xzf "prometheus-$PROM_VERSION.linux-amd64.tar.gz"
cp "prometheus-$PROM_VERSION.linux-amd64/prometheus" /usr/local/bin/
cp "prometheus-$PROM_VERSION.linux-amd64/promtool" /usr/local/bin/
cp -r "prometheus-$PROM_VERSION.linux-amd64/consoles" /etc/prometheus/
cp -r "prometheus-$PROM_VERSION.linux-amd64/console_libraries" /etc/prometheus/
rm -rf "prometheus-$PROM_VERSION.linux-amd64" "prometheus-$PROM_VERSION.linux-amd64.tar.gz"

cat > /etc/prometheus/prometheus.yml <<'PROMETHEUS_EOF'
${prometheus_config}
PROMETHEUS_EOF

chown -R prometheus:prometheus /etc/prometheus /var/lib/prometheus

cat > /etc/systemd/system/prometheus.service <<'EOF'
[Unit]
Description=Prometheus
After=network.target

[Service]
User=prometheus
ExecStart=/usr/local/bin/prometheus \
  --config.file=/etc/prometheus/prometheus.yml \
  --storage.tsdb.path=/var/lib/prometheus \
  --web.listen-address=:9090
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable --now prometheus

# --- Grafana ---
cat > /etc/yum.repos.d/grafana.repo <<'EOF'
[grafana]
name=grafana
baseurl=https://rpm.grafana.com
repo_gpgcheck=1
enabled=1
gpgcheck=1
gpgkey=https://rpm.grafana.com/gpg.key
sslverify=1
sslcacert=/etc/pki/tls/certs/ca-bundle.crt
EOF

dnf install -y grafana

mkdir -p /etc/grafana/provisioning/datasources /etc/grafana/provisioning/dashboards /var/lib/grafana/dashboards

cat > /etc/grafana/provisioning/datasources/datasource.yml <<'DATASOURCE_EOF'
${grafana_datasource_config}
DATASOURCE_EOF

cat > /etc/grafana/provisioning/dashboards/dashboards.yml <<'DASHBOARD_PROVIDER_EOF'
${grafana_dashboard_provider}
DASHBOARD_PROVIDER_EOF

cat > /var/lib/grafana/dashboards/observekit-overview.json <<'DASHBOARD_JSON_EOF'
${grafana_dashboard_json}
DASHBOARD_JSON_EOF

chown -R grafana:grafana /etc/grafana/provisioning /var/lib/grafana/dashboards

systemctl enable --now grafana-server
