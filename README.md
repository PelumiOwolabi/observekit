# ObserveKit

A production-ready observability stack for small teams, built on AWS.

ObserveKit takes a plain Flask app and gives it everything a team needs to know what it's doing in production: structured logs, custom Prometheus metrics, a live Grafana dashboard, and an alert that actually fires — all provisioned as code and deployed by a CI/CD pipeline with a real health-check gate.

## The problem

Most small-team apps ship with no visibility into their own behavior. Nobody knows the request rate, the error rate, or how slow things are getting until a user complains — and by then there's no data to explain what happened. Adding "observability" later usually means bolting on a SaaS vendor, learning a new query language, and hoping the free tier covers you.

ObserveKit is the alternative: a self-hosted, fully open-source stack (Prometheus + Grafana + CloudWatch) that a small team can run for the cost of two small EC2 instances, understand end-to-end because it's ~20 files of Terraform and Python, and extend without vendor lock-in.

## Architecture

![ObserveKit architecture](docs/architecture.svg)

| Component | Role |
|---|---|
| **Flask app** (EC2) | Serves the application on port 80. Emits structured JSON logs to a local file and exposes Prometheus metrics on a *separate* port (8000) that's only reachable from the monitoring instance. |
| **CloudWatch Agent** (on the Flask instance) | Tails the app's log file and ships it to CloudWatch Logs. |
| **Prometheus** (EC2) | Scrapes the Flask app's `/metrics` endpoint every 15 seconds and stores the time series. |
| **Grafana** (same EC2 as Prometheus) | Queries Prometheus and renders the ObserveKit dashboard, provisioned automatically from JSON committed in this repo. |
| **CloudWatch Logs** | Searchable store for the app's structured logs. Two log-based metric filters turn log lines into an `ErrorCount` and a `RequestCount` metric. |
| **CloudWatch Alarm** | Watches `ErrorCount / RequestCount` (the real error rate, not a raw count) and fires when it crosses a threshold. |
| **SNS Topic** | Delivers the alarm as an email notification. |
| **GitHub Actions** | On every push to `main`, authenticates to AWS via OIDC (no stored keys) and runs the deploy over SSM — no SSH, no open port 22, no key pair. |

**Why port 8000 is walled off:** the security group only lets the monitoring instance reach it. Metrics can reveal internal endpoint names and error patterns, so they're never exposed on the public port — same reasoning as not putting `/admin` on the internet.

## What's inside

```
app/         Flask application — routes, metrics, structured logging, gunicorn entrypoint
infra/       Terraform: networking, compute, IAM, CloudWatch/SNS/alarm, GitHub OIDC
monitoring/  Prometheus scrape config + Grafana datasource/dashboard provisioning (committed JSON)
.github/     The deploy workflow and the script it runs on the instance via SSM
docs/        This diagram, and the LinkedIn write-up series
```

## The metrics, and what each one tells you

All three are defined in [`app/app.py`](app/app.py) using the official `prometheus_client` library.

| Metric | Type | Labels | What it tells you |
|---|---|---|---|
| `http_requests_total` | Counter | `endpoint`, `status_code` | Traffic volume per endpoint, and the split between successes and failures. `rate(http_requests_total[5m])` gives requests/sec; filtering `status_code=~"5.."` isolates server errors. |
| `http_request_duration_seconds` | Histogram | `endpoint` | Latency distribution. `histogram_quantile(0.95, rate(http_request_duration_seconds_bucket[5m]))` gives p95 latency — averages hide the slow requests that actually annoy users, percentiles don't. |
| `http_requests_active` | Gauge | none | How many requests are in flight *right now*. Rises and falls in real time; useful for spotting a pile-up (e.g. a downstream dependency stalling) before it shows up as errors. |

The Grafana dashboard ([`monitoring/grafana/dashboards/observekit-overview.json`](monitoring/grafana/dashboards/observekit-overview.json)) turns these into four panels: requests/sec by endpoint, error rate %, p50/p95/p99 duration, and the active-requests gauge.

## Alerting

The alarm doesn't watch a raw error count — a count means nothing without knowing the traffic volume it happened against. Instead:

1. Every "request completed" log line is JSON with a `status_code` field.
2. A CloudWatch Logs metric filter matching `{ $.status_code >= 200 }` increments `RequestCount`.
3. A second filter matching `{ $.status_code >= 500 }` increments `ErrorCount`.
4. The alarm computes `(ErrorCount / RequestCount) * 100` via CloudWatch metric math and fires above `error_rate_threshold_percent` (default 5%).
5. `treat_missing_data = "notBreaching"` avoids false alarms when there's simply no traffic (a 0/0 division).
6. On breach, the alarm publishes to an SNS topic, which emails whatever address you set as `alert_email`.

## Prerequisites

- An AWS account (this provisions billable resources: 2× EC2, EBS, CloudWatch, SNS — modest, but not free)
- [Terraform](https://developer.hashicorp.com/terraform) >= 1.5
- [AWS CLI](https://aws.amazon.com/cli/) v2, configured (`aws configure` or `aws configure sso`)
- A public GitHub repository (the Flask instance clones over plain HTTPS with no credentials — see [Deploying changes](#deploying-changes) if you need it private)
- [GitHub CLI](https://cli.github.com/) (`gh`), only if you want to set repo secrets from the terminal instead of the GitHub UI

## Setup

**1. Clone this repo and fork/push it to your own GitHub account** (the Flask instance needs to clone *your* copy to deploy it).

**2. Configure Terraform variables:**

```bash
cd infra
cp terraform.tfvars.example terraform.tfvars
```

Edit `terraform.tfvars`:

```hcl
admin_cidr  = "YOUR_IP/32"              # curl ifconfig.me to find it
alert_email = "you@example.com"
github_repo = "your-github-username/observekit"
```

**3. Provision the infrastructure:**

```bash
terraform init
terraform plan    # review what will be created
terraform apply
```

This takes a few minutes — Terraform provisions the VPC/instances, then each instance's boot script installs and configures its software (Flask app + CloudWatch agent on one, Prometheus + Grafana on the other).

**4. Confirm the SNS subscription.** AWS emails `alert_email` a confirmation link right after apply. The alarm stays silent until you click it.

**5. Wire up GitHub Actions.** Terraform prints the values you need:

```bash
terraform output flask_app_instance_id
terraform output github_actions_deploy_role_arn
```

Set these as repository secrets/variables (Settings → Secrets and variables → Actions):

| Name | Value | Type |
|---|---|---|
| `FLASK_INSTANCE_ID` | `terraform output flask_app_instance_id` | Secret |
| `AWS_DEPLOY_ROLE_ARN` | `terraform output github_actions_deploy_role_arn` | Secret |
| `AWS_REGION` | your `aws_region` (default `us-east-1`) | Variable |

Or via `gh`:

```bash
gh secret set FLASK_INSTANCE_ID --body "$(terraform output -raw flask_app_instance_id)"
gh secret set AWS_DEPLOY_ROLE_ARN --body "$(terraform output -raw github_actions_deploy_role_arn)"
gh variable set AWS_REGION --body "us-east-1"
```

**6. Push to `main`.** The workflow deploys automatically and gates on `/metrics` responding — see [`.github/workflows/deploy.yml`](.github/workflows/deploy.yml).

**7. View it:**

```bash
terraform output grafana_url
terraform output prometheus_url
```

Log into Grafana (`admin` / `admin` on first boot — change it immediately) and open the **ObserveKit Overview** dashboard. It's already there; nobody has to build it by hand.

## Deploying changes

Push to `main`. GitHub Actions assumes an AWS role via OIDC (no long-lived keys stored anywhere), sends a deploy script to the Flask instance over SSM (`aws ssm send-command`), and that script does `git pull`, reinstalls dependencies, restarts the `observekit` systemd service, waits 30 seconds, then curls `localhost:8000/metrics`. If that curl fails, the SSM command exits non-zero and the GitHub Actions job fails — that's the health-check gate.

This only works against a **public** repo as shipped, since the instance clones without credentials. For a private repo, add a fine-grained PAT or deploy key to the clone step in [`infra/templates/flask_user_data.sh.tpl`](infra/templates/flask_user_data.sh.tpl).

## Local development

```bash
cd app
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
python3 app.py          # app on :5000, metrics on :8000
```

```bash
curl http://127.0.0.1:5000/health
curl http://127.0.0.1:8000/metrics
```

## Known limitations

- **Single gunicorn worker.** The metrics server binds once per process; running multiple workers would mean multiple, inconsistent Prometheus registries. Fine for small-team traffic; scaling further needs `prometheus_client`'s multiprocess mode.
- **One AZ, one subnet.** No multi-AZ redundancy — this is a starter observability stack, not a highly-available production topology.
- **Public repo required** for the deploy step as shipped (see above).
