# Container Security Monitoring - Deployment Script
param([switch]$SkipMinikube, [switch]$CleanInstall, [string]$Driver = "docker")
$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
function Log($m, $c = "Cyan") { Write-Host "[*] $m" -ForegroundColor $c }
function Ok($m) { Write-Host "[+] $m" -ForegroundColor Green }
function Err($m) { Write-Host "[-] $m" -ForegroundColor Red; exit 1 }

Write-Host "`n===== Container Security Deployer =====`n" -ForegroundColor Magenta

# Prerequisites
Log "Checking prerequisites..."
try { $v = minikube version --short 2>$null; Ok "Minikube: $v" }catch { Err "Install minikube" }
try { $v = kubectl version --client --short 2>$null; Ok "kubectl: $v" }catch { Err "Install kubectl" }
try { $v = helm version --short 2>$null; Ok "Helm: $v" }catch { Err "Install helm" }
if ($Driver -eq "docker") { try { docker info 2>$null | Out-Null; Ok "Docker running" }catch { Err "Start Docker Desktop" } }

# Minikube
if (-not $SkipMinikube) {
    Log "Starting Minikube..."
    if ($CleanInstall) { minikube delete 2>$null }
    $s = minikube status --format='{{.Host}}' 2>$null
    if ($s -ne "Running") { minikube start --driver=$Driver --cpus=4 --memory=6144 --disk-size=40g; if ($LASTEXITCODE -ne 0) { Err "Minikube failed" } }
    Ok "Minikube ready"
    minikube addons enable metrics-server 2>$null
}

# Helm repos
Log "Adding Helm repos..."
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts 2>$null
helm repo add falcosecurity https://falcosecurity.github.io/charts 2>$null
helm repo update | Out-Null
Ok "Repos updated"

# Namespaces & ConfigMaps
Log "Creating resources..."
"monitoring", "falco" | ForEach-Object { kubectl create ns $_ --dry-run=client -o yaml | kubectl apply -f - 2>$null }
$r = "$ProjectRoot\rules\custom-rules.yaml"; if (Test-Path $r) { kubectl create cm falco-custom-rules --from-file=custom-rules.yaml=$r -n falco --dry-run=client -o yaml | kubectl apply -f - }
$d = "$ProjectRoot\dashboards\falco-dashboard.json"; if (Test-Path $d) { kubectl create cm falco-grafana-dashboard --from-file=falco-dashboard.json=$d -n monitoring --dry-run=client -o yaml | kubectl apply -f -; kubectl label cm falco-grafana-dashboard grafana_dashboard=1 -n monitoring --overwrite 2>$null }
Ok "Resources created"

# Deploy stacks
Log "Deploying Prometheus (5-10min)..."
helm upgrade --install prometheus prometheus-community/kube-prometheus-stack -n monitoring --values "$ProjectRoot\helm\prometheus-values.yaml" --wait --timeout 10m
if ($LASTEXITCODE -ne 0) { Err "Prometheus failed" }
Ok "Prometheus deployed"

Log "Deploying Falco..."
helm upgrade --install falco falcosecurity/falco -n falco --values "$ProjectRoot\helm\falco-values.yaml" --wait --timeout 10m
Ok "Falco deployed"

# Alerting rules
$pr = "$ProjectRoot\alerting\prometheus-rules.yaml"; if (Test-Path $pr) { kubectl apply -f $pr; Ok "Alert rules applied" }

# Status
Write-Host "`n===== DEPLOYMENT COMPLETE =====`n" -ForegroundColor Green
kubectl get pods -n monitoring --no-headers | ForEach-Object { Write-Host "  $_" }
kubectl get pods -n falco --no-headers | ForEach-Object { Write-Host "  $_" }
Write-Host "`nACCESS:" -ForegroundColor Yellow
@"
  Grafana:     kubectl port-forward svc/prometheus-grafana 3000:80 -n monitoring     → localhost:3000 (admin/admin123)
  Sidekick UI: kubectl port-forward svc/falco-falcosidekick-ui 2802:2802 -n falco   → localhost:2802 (admin/admin)
  Prometheus:  kubectl port-forward svc/prometheus-kube-prometheus-prometheus 9090:9090 -n monitoring
  Test events: .\scripts\test-events.ps1
"@
