# Container Security Monitoring

Runtime security for Kubernetes using **Falco**, **Prometheus**, and **Grafana** on Minikube.

## Quick Start
```powershell
.\scripts\deploy.ps1          # Deploy everything
.\scripts\test-events.ps1     # Generate test security events
.\scripts\test-events.ps1 -Cleanup  # Clean test resources
```

## Access Services
| Service | Command | URL |
|---------|---------|-----|
| Grafana | `kubectl port-forward svc/prometheus-grafana 3000:80 -n monitoring` | localhost:3000 (admin/admin123) |
| Sidekick UI | `kubectl port-forward svc/falco-falcosidekick-ui 2802:2802 -n falco` | localhost:2802 (admin/admin) |
| Prometheus | `kubectl port-forward svc/prometheus-kube-prometheus-prometheus 9090:9090 -n monitoring` | localhost:9090 |

## Project Structure
```
├── helm/
│   ├── falco-values.yaml       # Falco config (eBPF, Sidekick, metrics)
│   └── prometheus-values.yaml  # Prometheus + Grafana + Alertmanager
├── rules/custom-rules.yaml     # 15 security detection rules
├── alerting/
│   ├── prometheus-rules.yaml   # PrometheusRule CRDs
│   └── alertmanager-config.yaml
├── dashboards/falco-dashboard.json
└── scripts/
    ├── deploy.ps1              # Full deployment
    └── test-events.ps1         # Event generator
```

## Detection Rules
- **Privilege Escalation**: setuid, privileged containers, dangerous capabilities
- **Sensitive Files**: /etc/shadow, /etc/passwd, Docker socket, K8s secrets
- **Network**: Reverse shells, crypto mining, unexpected connections
- **Container Escape**: nsenter, kernel modules, debugfs
- **Suspicious**: Shell spawning, package managers

## Prerequisites
- Minikube, kubectl, Helm 3.x, Docker Desktop
