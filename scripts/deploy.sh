#!/bin/bash
# Container Security Monitoring - Linux Deployment Script
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
SKIP_MINIKUBE=false
CLEAN_INSTALL=false
DRIVER="docker"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

log() { echo -e "${CYAN}[*]${NC} $1"; }
ok() { echo -e "${GREEN}[+]${NC} $1"; }
err() { echo -e "${RED}[-]${NC} $1"; exit 1; }

# Parse arguments
while [[ $# -gt 0 ]]; do
  case $1 in
    --skip-minikube) SKIP_MINIKUBE=true; shift ;;
    --clean) CLEAN_INSTALL=true; shift ;;
    --driver) DRIVER="$2"; shift 2 ;;
    *) echo "Unknown option: $1"; exit 1 ;;
  esac
done

echo -e "\n${YELLOW}===== Container Security Deployer =====${NC}\n"

# Prerequisites
log "Checking prerequisites..."
command -v minikube >/dev/null 2>&1 && ok "Minikube: $(minikube version --short 2>/dev/null)" || err "Install minikube"
command -v kubectl >/dev/null 2>&1 && ok "kubectl: $(kubectl version --client --short 2>/dev/null | head -n1)" || err "Install kubectl"
command -v helm >/dev/null 2>&1 && ok "Helm: $(helm version --short 2>/dev/null)" || err "Install helm"
if [[ "$DRIVER" == "docker" ]]; then
  docker info >/dev/null 2>&1 && ok "Docker running" || err "Start Docker"
fi

# Minikube
if [[ "$SKIP_MINIKUBE" == false ]]; then
  log "Starting Minikube..."
  [[ "$CLEAN_INSTALL" == true ]] && minikube delete 2>/dev/null || true
  STATUS=$(minikube status --format='{{.Host}}' 2>/dev/null || echo "NotRunning")
  if [[ "$STATUS" != "Running" ]]; then
    minikube start --driver=$DRIVER --cpus=4 --memory=6144 --disk-size=40g || err "Minikube failed"
  fi
  ok "Minikube ready"
  minikube addons enable metrics-server 2>/dev/null || true
fi

# Helm repos
log "Adding Helm repos..."
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts 2>/dev/null || true
helm repo add falcosecurity https://falcosecurity.github.io/charts 2>/dev/null || true
helm repo update >/dev/null
ok "Repos updated"

# Namespaces & ConfigMaps
log "Creating resources..."
for ns in monitoring falco; do
  kubectl create namespace $ns --dry-run=client -o yaml | kubectl apply -f - 2>/dev/null
done
if [[ -f "$PROJECT_ROOT/rules/custom-rules.yaml" ]]; then
  kubectl create configmap falco-custom-rules --from-file=custom-rules.yaml=$PROJECT_ROOT/rules/custom-rules.yaml -n falco --dry-run=client -o yaml | kubectl apply -f - >/dev/null
fi
if [[ -f "$PROJECT_ROOT/dashboards/falco-dashboard.json" ]]; then
  kubectl create configmap falco-grafana-dashboard --from-file=falco-dashboard.json=$PROJECT_ROOT/dashboards/falco-dashboard.json -n monitoring --dry-run=client -o yaml | kubectl apply -f - >/dev/null
  kubectl label configmap falco-grafana-dashboard grafana_dashboard=1 -n monitoring --overwrite 2>/dev/null || true
fi
ok "Resources created"

# Deploy Prometheus
log "Deploying Prometheus (5-10min)..."
helm upgrade --install prometheus prometheus-community/kube-prometheus-stack \
  -n monitoring --values "$PROJECT_ROOT/helm/prometheus-values.yaml" --wait --timeout 10m || err "Prometheus failed"
ok "Prometheus deployed"

# Deploy Falco
log "Deploying Falco..."
helm upgrade --install falco falcosecurity/falco \
  -n falco --values "$PROJECT_ROOT/helm/falco-values.yaml" --wait --timeout 10m
ok "Falco deployed"

# Alerting rules
if [[ -f "$PROJECT_ROOT/alerting/prometheus-rules.yaml" ]]; then
  kubectl apply -f "$PROJECT_ROOT/alerting/prometheus-rules.yaml" >/dev/null
  ok "Alert rules applied"
fi

# Status
echo -e "\n${GREEN}===== DEPLOYMENT COMPLETE =====${NC}\n"
kubectl get pods -n monitoring --no-headers | while read line; do echo "  $line"; done
kubectl get pods -n falco --no-headers | while read line; do echo "  $line"; done
echo -e "\n${YELLOW}ACCESS:${NC}"
cat <<EOF
  Grafana:     kubectl port-forward svc/prometheus-grafana 3000:80 -n monitoring     → localhost:3000 (admin/admin123)
  Sidekick UI: kubectl port-forward svc/falco-falcosidekick-ui 2802:2802 -n falco   → localhost:2802 (admin/admin)
  Prometheus:  kubectl port-forward svc/prometheus-kube-prometheus-prometheus 9090:9090 -n monitoring
  Test events: ./scripts/test-events.sh
EOF
