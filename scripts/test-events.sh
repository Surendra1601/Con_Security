#!/bin/bash
# Falco Security Event Test Generator
NS="security-test"
CYAN='\033[0;36m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log() { echo -e "${CYAN}[*]${NC} $1"; }

# Parse arguments
ALL=false
PRIV=false
FILE=false
SHELL=false
CLEANUP=false

while [[ $# -gt 0 ]]; do
  case $1 in
    --all) ALL=true; shift ;;
    --priv) PRIV=true; shift ;;
    --file) FILE=true; shift ;;
    --shell) SHELL=true; shift ;;
    --cleanup) CLEANUP=true; shift ;;
    *) echo "Unknown: $1"; exit 1 ;;
  esac
done

if [[ "$CLEANUP" == true ]]; then
  kubectl delete ns $NS --ignore-not-found
  echo "Cleaned up"
  exit 0
fi

kubectl create namespace $NS --dry-run=client -o yaml | kubectl apply -f - 2>/dev/null

[[ "$PRIV" == false && "$FILE" == false && "$SHELL" == false ]] && ALL=true

echo -e "\n${YELLOW}===== Generating Security Events =====${NC}\n"

# Privileged container
if [[ "$ALL" == true || "$PRIV" == true ]]; then
  log "Test: Privileged container"
  cat <<EOF | kubectl apply -f -
apiVersion: v1
kind: Pod
metadata: {name: priv-test, namespace: $NS}
spec: {containers: [{name: c, image: alpine, command: [sleep,"300"], securityContext: {privileged: true}}], restartPolicy: Never}
EOF
fi

# Shell test pod
if [[ "$ALL" == true || "$SHELL" == true || "$FILE" == true ]]; then
  log "Test: Shell pod"
  kubectl run shell-test --image=alpine -n $NS --restart=Never -- sleep 300 2>/dev/null || true
  sleep 5
  kubectl wait --for=condition=Ready pod/shell-test -n $NS --timeout=60s 2>/dev/null || true
  [[ "$ALL" == true || "$SHELL" == true ]] && { log "Spawning shell..."; kubectl exec -n $NS shell-test -- /bin/sh -c "whoami;id"; }
  [[ "$ALL" == true || "$FILE" == true ]] && { log "Reading sensitive file..."; kubectl exec -n $NS shell-test -- cat /etc/passwd | head -3; }
fi

# Root process
if [[ "$ALL" == true || "$PRIV" == true ]]; then
  log "Test: Root process"
  cat <<EOF | kubectl apply -f -
apiVersion: v1
kind: Pod
metadata: {name: root-test, namespace: $NS}
spec: {containers: [{name: c, image: alpine, command: [sleep,"300"], securityContext: {runAsUser: 0}}], restartPolicy: Never}
EOF
fi

echo -e "\n${GREEN}===== Events Generated =====${NC}\n"
kubectl get pods -n $NS
echo -e "\nMonitor: kubectl logs -l app.kubernetes.io/name=falco -n falco -f"
echo -e "Cleanup: ./test-events.sh --cleanup\n"
