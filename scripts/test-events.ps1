# Falco Security Event Test Generator
param([switch]$All, [switch]$Priv, [switch]$File, [switch]$Shell, [switch]$Net, [switch]$Cleanup)
$ns = "security-test"
function Log($m) { Write-Host "[*] $m" -ForegroundColor Cyan }

if ($Cleanup) { kubectl delete ns $ns --ignore-not-found; Write-Host "Cleaned up"; exit }
kubectl create ns $ns --dry-run=client -o yaml | kubectl apply -f - 2>$null

if (-not($Priv -or $File -or $Shell -or $Net)) { $All = $true }
Write-Host "`n===== Generating Security Events =====`n" -ForegroundColor Magenta

# Privileged container
if ($All -or $Priv) {
  Log "Test: Privileged container"
  @"
apiVersion: v1
kind: Pod
metadata: {name: priv-test, namespace: $ns}
spec: {containers: [{name: c, image: alpine, command: [sleep,"300"], securityContext: {privileged: true}}], restartPolicy: Never}
"@| kubectl apply -f -
}

# Shell test pod
if ($All -or $Shell -or $File) {
  Log "Test: Shell pod"
  kubectl run shell-test --image=alpine -n $ns --restart=Never -- sleep 300 2>$null
  Start-Sleep 5
  kubectl wait --for=condition=Ready pod/shell-test -n $ns --timeout=60s 2>$null
  if ($All -or $Shell) { Log "Spawning shell..."; kubectl exec -n $ns shell-test -- /bin/sh -c "whoami;id" }
  if ($All -or $File) { Log "Reading sensitive file..."; kubectl exec -n $ns shell-test -- cat /etc/passwd | Select-Object -First 3 }
}

# Root process
if ($All -or $Priv) {
  Log "Test: Root process"
  @"
apiVersion: v1
kind: Pod
metadata: {name: root-test, namespace: $ns}
spec: {containers: [{name: c, image: alpine, command: [sleep,"300"], securityContext: {runAsUser: 0}}], restartPolicy: Never}
"@| kubectl apply -f -
}

Write-Host "`n===== Events Generated =====`n" -ForegroundColor Green
kubectl get pods -n $ns
Write-Host "`nMonitor: kubectl logs -l app.kubernetes.io/name=falco -n falco -f"
Write-Host "Cleanup: .\test-events.ps1 -Cleanup`n"
