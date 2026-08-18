import json
import logging
import os
import sys
import time
import uuid
from datetime import datetime, timezone

from flask import Flask, g, jsonify, request
from prometheus_client import Counter, Gauge, Histogram, start_http_server
from werkzeug.exceptions import HTTPException

REQUEST_COUNT = Counter(
    "http_requests_total",
    "Total number of HTTP requests",
    ["endpoint", "status_code"],
)
REQUEST_LATENCY = Histogram(
    "http_request_duration_seconds",
    "HTTP request duration in seconds",
    ["endpoint"],
)
ACTIVE_REQUESTS = Gauge(
    "http_requests_active",
    "Number of HTTP requests currently in progress",
)

LOG_FIELDS = ("request_id", "endpoint", "method", "status_code", "response_time_ms", "error")


class JSONFormatter(logging.Formatter):
    def format(self, record):
        timestamp = datetime.fromtimestamp(record.created, tz=timezone.utc).strftime(
            "%Y-%m-%dT%H:%M:%S.%f"
        )[:-3] + "Z"
        payload = {
            "timestamp": timestamp,
            "level": record.levelname,
            "message": record.getMessage(),
        }
        for field in LOG_FIELDS:
            value = getattr(record, field, None)
            if value is not None:
                payload[field] = value
        return json.dumps(payload)


def configure_logging():
    handler = logging.StreamHandler(sys.stdout)
    handler.setFormatter(JSONFormatter())
    logger = logging.getLogger("observekit")
    logger.setLevel(logging.INFO)
    logger.handlers = [handler]
    logger.propagate = False
    return logger


logger = configure_logging()
app = Flask(__name__)


@app.before_request
def before_request():
    g.request_id = str(uuid.uuid4())
    g.start_time = time.perf_counter()
    g.error = None
    ACTIVE_REQUESTS.inc()


@app.after_request
def after_request(response):
    endpoint = request.endpoint or request.path
    duration = time.perf_counter() - g.get("start_time", time.perf_counter())

    REQUEST_COUNT.labels(endpoint=endpoint, status_code=response.status_code).inc()
    REQUEST_LATENCY.labels(endpoint=endpoint).observe(duration)

    logger.info(
        "request completed",
        extra={
            "request_id": g.get("request_id"),
            "endpoint": endpoint,
            "method": request.method,
            "status_code": response.status_code,
            "response_time_ms": round(duration * 1000, 2),
            "error": g.get("error"),
        },
    )
    response.headers["X-Request-ID"] = g.get("request_id", "")
    return response


@app.teardown_request
def teardown_request(exception):
    ACTIVE_REQUESTS.dec()


@app.errorhandler(Exception)
def handle_exception(exc):
    if isinstance(exc, HTTPException):
        return exc
    g.error = str(exc)
    logger.error(
        "unhandled exception",
        extra={"request_id": g.get("request_id"), "error": str(exc)},
    )
    return jsonify({"error": "internal server error"}), 500


@app.route("/health")
def health():
    return jsonify({"status": "ok"})


@app.route("/")
def index():
    return jsonify({"service": "observekit", "status": "running"})


@app.route("/api/users")
def list_users():
    return jsonify({"users": [{"id": 1, "name": "Alice"}, {"id": 2, "name": "Bob"}]})


@app.route("/api/users/<int:user_id>")
def get_user(user_id):
    users = {1: "Alice", 2: "Bob"}
    if user_id not in users:
        return jsonify({"error": "user not found"}), 404
    return jsonify({"id": user_id, "name": users[user_id]})


@app.route("/api/error")
def simulate_error():
    raise RuntimeError("simulated failure for testing alerts")


def start_metrics_server():
    # Served on its own port, not as a Flask route, so it stays off the
    # public app port — the security group only opens METRICS_PORT to
    # Prometheus, never to the internet.
    port = int(os.environ.get("METRICS_PORT", 8000))
    start_http_server(port)


if __name__ == "__main__":
    start_metrics_server()
    app.run(host="0.0.0.0", port=5000)
