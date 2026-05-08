# Skybyte DevOps Challenge Audit

1. Resource Limits Were Missing:
The first thing I ran into was the deployment silently failing. Helm reported success, but the pods never came up. I ran kubectl get events and saw FailedCreate errors — the namespace had a ResourceQuota enforcing memory limits, and my chart had none defined.
Once I spotted that, the fix was straightforward: I added proper requests and limits blocks to both values.yaml and deployment.yaml. After that, the pods scheduled cleanly. I confirmed the app was actually working by port-forwarding and hitting / and /healthz with curl.

2. API Token Was Hardcoded in values.yaml:
While reviewing the chart, I noticed the API token sitting in plain text inside values.yaml — committed to source control. That's an immediate security risk regardless of environment.
I moved it into a Kubernetes Secret, provisioned through Terraform. The deployment then pulls the token via secretKeyRef instead of a hardcoded string. Running kubectl describe pod afterwards showed:
API_TOKEN: <set to the key 'token' in secret 'api-token'>
That's the correct behaviour — the actual value never surfaces in pod descriptions or manifests.

3. Health Probes Were Hitting the Wrong Endpoint
The pods kept cycling into an unhealthy state during rollout. I checked kubectl describe pod and saw readiness probe failures with connection refused errors — the probe was hitting /, which wasn't the health endpoint.
The app exposes /healthz for health checks, not the root path. I updated both the readiness and liveness probes to use /healthz, and added initialDelaySeconds and periodSeconds to give the app a moment to come up before Kubernetes started checking.
After that, pods came up Ready and stayed there.

4. Security Hardening + Non-Root Container
I added a standard set of security controls to the deployment:

runAsNonRoot: true
readOnlyRootFilesystem: true
allowPrivilegeEscalation: false
seccompProfile: RuntimeDefault
Dropped all Linux capabilities

The deployment immediately failed — Kubernetes rejected the pod because the container image itself ran as root. That's exactly the right behaviour; the enforcement worked. The image just needed to catch up.
I updated the Dockerfile to create a dedicated non-root user with a numeric UID (10001) instead of a named user — Kubernetes needs a numeric UID to verify non-root execution. Rebuilt as skybyte/app:1.0.0, updated the Helm chart to reference that image, and redeployed.
This time it came up cleanly with all security controls active.

5. No Metrics Exposure
The application had no observability out of the box — no way to know what it was doing at runtime without digging into logs manually.
I added prometheus-flask-exporter to requirements.txt and wired it into main.py. This exposes a /metrics endpoint that outputs Prometheus-formatted metrics: HTTP request counts, latency histograms, and Python runtime stats.
I verified it by port-forwarding to the service and running curl http://localhost:9090/metrics — output looked exactly as expected and is ready for a Prometheus scrape config.

6. Image Tag Was latest
The deployment was using latest as the image tag. That means every deploy could pull a different image, rollbacks become unreliable, and there's no traceability between what's running and what was built.
I replaced it with the explicit version tag 1.0.0 across the Helm chart. Straightforward change, but it makes the deployment reproducible and auditable.

Final State
After working through all of this, the application is in a solid state:

Pods schedule and stay healthy
Secrets are managed properly, nothing sensitive in source control
Health probes are correctly configured
The container runs as a non-root user with restricted privileges
Metrics are exposed and ready for monitoring
Deployments are versioned and reproducible
