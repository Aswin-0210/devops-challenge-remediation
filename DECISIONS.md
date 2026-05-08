# Engineering Decisions

1.Moving the API Token into a Kubernetes Secret
The token was sitting hardcoded in values.yaml, which meant anyone with repo access could read it. That needed to change.
I considered a few options — leaving it in place (obviously not), pulling it from an external secret manager like Vault, or managing it as a Kubernetes Secret through Terraform. I went with Terraform since the project was already using it. Adding the secret there meant I could remove the hardcoded value without changing the overall deployment flow or introducing a new dependency mid-challenge.
The tradeoff I'm accepting: the secret lives inside the cluster and isn't backed by a proper external secrets platform. In a production setup I'd push further — likely Vault or a cloud-native secrets manager — but for this scope, Terraform-managed Kubernetes Secrets was the right call.

2.Enforcing Non-Root Container Execution
The original image ran as root with no runtime restrictions. Once I enabled runAsNonRoot, Kubernetes immediately rejected the pod — which is actually the correct behaviour, it just exposed that the image itself needed fixing.
My first attempt used a named user (appuser), but Kubernetes couldn't verify non-root execution from a username alone. Switching to a numeric UID (10001) resolved it. Kubernetes can validate a numeric UID against runAsNonRoot directly, whereas a named user requires the image to also set the UID internally in a way Kubernetes can inspect.
The Dockerfile got a bit stricter as a result, which can occasionally cause permission issues during development. Worth it for the security posture improvement.

3.Choosing python:3.9-slim as the Base Image
The original image was bloated and had no hardening. I weighed three options: the full python:3.9 image, the slim variant, and a distroless Python image.
Distroless would have been the most secure and minimal option, but it makes local debugging painful — no shell, no package manager, harder to inspect when something goes wrong. For a challenge environment where I still needed to iterate quickly, python:3.9-slim hit the right balance: meaningfully smaller than the full image, still debuggable.
If this were going to production, distroless would be the next step.

4.Replacing the latest Image Tag
latest is convenient but it's a footgun in practice. Between two deployments using the same tag, the underlying image can change, rollbacks become ambiguous, and it's harder to tie a running pod back to a specific build.
I versioned the image as 1.0.0 and updated the Helm chart to match. It's a small change but it makes the deployment deterministic — you know exactly what's running and you can reproduce it.
The version is still manually managed right now. A proper CI setup would generate this automatically on each build. That's the natural next step.

5.Adding Resource Requests and Limits
The deployment was failing at the scheduling stage because the namespace had a ResourceQuota enforcing memory limits, and the chart defined none.
I didn't want to remove the quota — that would just paper over the problem. Instead I added conservative CPU and memory values that were appropriate for a lightweight Flask app and satisfied the quota.
These values came from observation during testing, not formal load testing. For a real workload I'd run proper profiling before locking in limits. But for this app, the numbers were reasonable and the pods scheduled and stayed stable.

6.Using /healthz for Health Probes
The probes were failing because they were pointed at /, the main application route. A dedicated health endpoint exists for a reason — it isolates health check behaviour from application logic, so a slow response on the main route doesn't trigger a false probe failure.
I updated both readiness and liveness probes to target /healthz and added initialDelaySeconds and periodSeconds to give the app time to initialise before Kubernetes starts checking.
The current health check is intentionally simple — it just confirms the app is alive. It doesn't validate downstream dependencies. That's an acceptable limitation here, but in production you'd want health checks that cover database connectivity and any critical external calls.

7.Using prometheus-flask-exporter for Metrics
The app exposed no metrics at all, which made it a black box at runtime. I needed to fix that without rewriting the Flask app from scratch.
prometheus-flask-exporter gave me request count and latency histograms with a few lines of code. It wires directly into Flask and exposes a /metrics endpoint in the format Prometheus expects. For what I needed here, it was the right tool.
The metrics setup is basic — it's not heavily instrumented or customised. There's no alerting, no custom business metrics. That would be the next layer of work.

8.Keeping the Observability Setup Lightweight
The environment I was working in didn't include Prometheus Operator components, so there was no point setting up ServiceMonitor resources that had nothing to scrape them.
Instead I focused on just exposing a standard /metrics endpoint correctly. That's the portable baseline — any Prometheus-compatible scraper can consume it regardless of how the monitoring stack is structured. It also keeps the setup simple enough to validate locally without additional infrastructure.
A production setup would need the full stack: Prometheus Operator, ServiceMonitors, alerting rules, and dashboards. This was the foundation, not the finished product.