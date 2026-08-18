# Gunicorn entrypoint. Runs with a single worker: start_metrics_server()
# binds METRICS_PORT once at import time, and prometheus_client's default
# registry isn't safe to share across multiple worker processes.
from app import app, start_metrics_server

start_metrics_server()
