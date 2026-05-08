#!/bin/bash

set -e

NAMESPACE="devops-challenge"

echo "========================================="
echo "1. Checking running pods"
echo "========================================="

kubectl get pods -n $NAMESPACE

echo ""
echo "========================================="
echo "2. Checking container runtime user"
echo "========================================="

POD=$(kubectl get pods -n $NAMESPACE -o jsonpath="{.items[0].metadata.name}")

kubectl exec -n $NAMESPACE $POD -- id

echo ""
echo "========================================="
echo "3. Checking container capabilities"
echo "========================================="

kubectl exec -n $NAMESPACE $POD -- sh -c "grep CapEff /proc/1/status"

echo ""
echo "========================================="
echo "4. Starting port-forward"
echo "========================================="

kubectl port-forward svc/skybyte-app 9090:80 -n $NAMESPACE >/dev/null 2>&1 &

sleep 5

echo ""
echo "========================================="
echo "5. Testing application endpoint"
echo "========================================="

curl -s http://localhost:9090/

echo ""
echo ""
echo "========================================="
echo "6. Testing health endpoint"
echo "========================================="

curl -s http://localhost:9090/healthz

echo ""
echo ""
echo "========================================="
echo "7. Testing metrics endpoint"
echo "========================================="

curl -s http://localhost:9090/metrics | grep flask_http_request_total

echo ""
echo ""
echo "========================================="
echo "8. Testing pod recovery"
echo "========================================="

kubectl delete pod -n $NAMESPACE $POD

echo ""
echo "Waiting for replacement pod..."

kubectl wait --for=condition=ready pod -l app.kubernetes.io/name=skybyte-app -n $NAMESPACE --timeout=30s

echo ""
echo "========================================="
echo "9. Final pod status"
echo "========================================="

kubectl get pods -n $NAMESPACE

echo ""
echo "System checks completed successfully."