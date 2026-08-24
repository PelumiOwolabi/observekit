# LinkedIn post series — ObserveKit

Five posts, one per build phase. Post them over five days (or however you like) as you push the corresponding code. Each stands alone but references the running thread — swap `[repo link]` for your actual GitHub URL once it's live.

---

## Day 1 — Instrumenting a Flask app for observability

Most side projects log nothing beyond `print()` statements and a stack trace when something breaks. I spent today fixing that in a project I'm calling ObserveKit.

Two changes, same idea: make the app tell you what it's doing.

**Structured JSON logs.** Every request now emits one log line with a request ID, endpoint, method, status code, and response time — as JSON, not a sentence a human has to parse. That one change is what makes logs queryable instead of just scrollable.

**Three Prometheus metrics, each answering a different question:**
- A Counter (`http_requests_total`) — how many requests, and how many failed?
- A Histogram (`http_request_duration_seconds`) — how slow, at p50/p95/p99? (Averages hide the requests that actually annoy users.)
- A Gauge (`http_requests_active`) — how busy is it *right now*?

None of this needed a vendor SDK or a new query language — just the official `prometheus_client` library and a few `before_request`/`after_request` hooks.

Next: provisioning the AWS infrastructure this actually runs on, with Terraform.

`[repo link]`

#observability #python #flask #prometheus #softwareengineering

---

## Day 2 — Provisioning AWS with Terraform (and a security decision I almost skipped)

Today: the infrastructure for ObserveKit — two EC2 instances, a VPC, IAM roles, CloudWatch, SNS — all as Terraform, none clicked through the console.

The interesting part wasn't the happy path, it was a decision I had to make explicit: how do I actually get onto these boxes to manage them?

The easy default is SSH — open port 22, manage a key pair, done. I didn't do that. I used AWS Systems Manager Session Manager instead: no open port, no key to lose or leak, access controlled entirely through IAM. It costs a little more setup complexity for a real security improvement — one less thing on the internet that can be brute-forced.

The rest follows the same instinct: the app's metrics port is only reachable from the monitoring instance's security group, never the internet. The Grafana and Prometheus UIs are locked to my own IP. Nothing is open "just in case."

Infrastructure-as-code isn't just about repeatability — writing it down forces you to actually decide these things instead of clicking "allow all" and moving on.

`[repo link]`

#terraform #aws #infrastructureascode #cloudsecurity

---

## Day 3 — A Grafana dashboard that ships itself

Today I connected Prometheus and Grafana, and built the dashboard — then made sure nobody who deploys this project ever has to build it again.

The dashboard JSON is committed straight into the repo. Grafana's provisioning system picks it up on boot and it's just *there* — four panels, wired to real data, day one:

1. Requests/sec, broken down by endpoint
2. Error rate as an actual percentage (not a raw count — a count means nothing without knowing the traffic it happened against)
3. Request duration at p50/p95/p99
4. Active requests as a live gauge

The habit I want to call out: I didn't just write the dashboard JSON and assume it worked. I stood up Prometheus and Grafana locally, ran the Flask app, generated real traffic, and checked every panel actually rendered data through the Grafana API before calling it done. "The config looks right" and "it works" are different claims — treat them differently.

`[repo link]`

#grafana #prometheus #monitoring #dataviz

---

## Day 4 — A CI/CD pipeline with a real health check gate

Today's build: GitHub Actions deploys ObserveKit automatically on every push to `main`. The part I actually want to talk about is the health check gate, because most tutorials — and, honestly, most junior-engineer PRs I've reviewed — stop one step short of it.

It's easy to write a pipeline that deploys code. It's a different thing to write one that *knows whether the deploy worked*. Mine does this: after restarting the service, it waits 30 seconds, then curls the app's `/metrics` endpoint. If that fails, the deployment is marked failed — loudly, in the Actions log, not silently in production three hours later when someone notices.

One wrinkle I had to solve: the security group from Day 2 means `/metrics` isn't reachable from the internet, which is where GitHub's runners live. So the health check runs *on the instance itself*, over the same SSM connection used for the deploy — the check's exit code is what GitHub Actions sees as pass/fail. Closing the loop between "we deployed" and "we confirmed it worked" is the whole point of a health check gate, and it's maybe an hour of extra work most people skip.

`[repo link]`

#cicd #githubactions #devops #aws

---

## Day 5 — What ObserveKit actually is, and why I built it

This week I built and documented ObserveKit end to end: a Flask app instrumented with structured logs and Prometheus metrics, deployed on AWS with Terraform, monitored through a Grafana dashboard that ships itself, alerting through a CloudWatch alarm that watches a real error *rate* (not a raw count), and deployed by a CI/CD pipeline with an actual health check gate.

None of the individual pieces are novel. What I wanted to prove to myself is that I could put them together correctly, end to end, and make the reasoning behind every decision explicit — why SSM instead of SSH, why the metrics port is walled off, why the alarm computes a ratio instead of a count, why the deploy doesn't get marked "successful" until the app proves it's actually healthy.

That's the gap between "I used Prometheus once" and being able to build the whole stack from a blank AWS account. If you're hiring for something in this space, or just want to see the whole thing, it's all here — code, infrastructure, dashboard, and pipeline:

`[repo link]`

#observability #aws #terraform #devops #opensource
