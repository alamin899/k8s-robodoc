#!/usr/bin/env bash
# Applies the Innovation Kit site. The image must already be in the registry
# and `regcred` must exist in the namespace (robodoc-frontend-k8s-production/regcred.sh).
set -e

NAMESPACE="robodoc"

kubectl apply -f secret.yaml
kubectl apply -f configmap.yaml
kubectl apply -f deployment.yaml
kubectl apply -f service.yaml
kubectl apply -f hpa.yaml
kubectl apply -f route.yaml

kubectl -n "${NAMESPACE}" rollout status deployment/innovationkit-web --timeout=180s
kubectl -n "${NAMESPACE}" get pods,svc,hpa,httproute -l app=innovationkit-web
kubectl -n "${NAMESPACE}" get hpa innovationkit-web
kubectl -n "${NAMESPACE}" get httproute innovationkit-web-route
