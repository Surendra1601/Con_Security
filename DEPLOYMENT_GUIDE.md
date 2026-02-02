# Deployment Guide - Container Security Monitoring

## Sharing the Project

### Option 1: ZIP Archive (Easiest)
```bash
# Create archive
zip -r container-security.zip Cont_Seccurity/

# Share via email, cloud storage, or USB
```

### Option 2: Git Repository (Recommended)
```bash
cd Cont_Seccurity
git init
git add .
git commit -m "Container Security Monitoring initial commit"

# Push to GitHub/GitLab
git remote add origin <your-repo-url>
git push -u origin main
```

### Option 3: Transfer via SCP/RSYNC
```bash
# To remote Linux machine
scp -r Cont_Seccurity/ user@remote-host:/path/to/destination/
# or
rsync -avz Cont_Seccurity/ user@remote-host:/path/to/destination/
```

---

## Linux Deployment Steps

### Prerequisites

#### Ubuntu/Debian
```bash
# Update system
sudo apt update && sudo apt upgrade -y

# Install Docker
curl -fsSL https://get.docker.com -o get-docker.sh
sudo sh get-docker.sh
sudo usermod -aG docker $USER
newgrp docker

# Install kubectl
curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl"
sudo install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl

# Install Helm
curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash

# Install Minikube
curl -LO https://storage.googleapis.com/minikube/releases/latest/minikube-linux-amd64
sudo install minikube-linux-amd64 /usr/local/bin/minikube
```

#### RHEL/CentOS/Fedora
```bash
# Install Docker
sudo yum install -y yum-utils
sudo yum-config-manager --add-repo https://download.docker.com/linux/centos/docker-ce.repo
sudo yum install -y docker-ce docker-ce-cli containerd.io
sudo systemctl start docker
sudo usermod -aG docker $USER

# Install kubectl
curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl"
sudo install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl

# Install Helm
curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash

# Install Minikube
curl -LO https://storage.googleapis.com/minikube/releases/latest/minikube-linux-amd64
sudo install minikube-linux-amd64 /usr/local/bin/minikube
```

### Deploy the Stack

```bash
# Navigate to project
cd Cont_Seccurity

# Make scripts executable
chmod +x scripts/*.sh

# Deploy everything
./scripts/deploy.sh

# Options:
# ./scripts/deploy.sh --clean              # Delete existing cluster first
# ./scripts/deploy.sh --skip-minikube      # Skip Minikube start
# ./scripts/deploy.sh --driver=podman      # Use podman instead of docker
```

### Generate Test Security Events

```bash
# Run all tests
./scripts/test-events.sh --all

# Run specific tests
./scripts/test-events.sh --priv    # Privileged containers
./scripts/test-events.sh --shell   # Shell spawning
./scripts/test-events.sh --file    # Sensitive file access

# Cleanup test resources
./scripts/test-events.sh --cleanup
```

### Access Services

```bash
# Terminal 1: Grafana
kubectl port-forward svc/prometheus-grafana 3000:80 -n monitoring
# Open: http://localhost:3000 (admin/admin123)

# Terminal 2: Falcosidekick UI
kubectl port-forward svc/falco-falcosidekick-ui 2802:2802 -n falco
# Open: http://localhost:2802 (admin/admin)

# Terminal 3: Prometheus
kubectl port-forward svc/prometheus-kube-prometheus-prometheus 9090:9090 -n monitoring
# Open: http://localhost:9090

# Monitor Falco logs
kubectl logs -l app.kubernetes.io/name=falco -n falco -f
```

---

## Windows Deployment Steps

### Prerequisites
```powershell
# Install via winget
winget install Kubernetes.minikube
winget install Helm.Helm
winget install Kubernetes.kubectl

# Or install Docker Desktop (includes kubectl)
# https://www.docker.com/products/docker-desktop
```

### Deploy
```powershell
cd Cont_Seccurity
.\scripts\deploy.ps1

# Options:
# .\scripts\deploy.ps1 -CleanInstall    # Delete existing cluster
# .\scripts\deploy.ps1 -SkipMinikube    # Skip Minikube start
```

### Test Events
```powershell
.\scripts\test-events.ps1              # Run all tests
.\scripts\test-events.ps1 -Priv        # Privileged only
.\scripts\test-events.ps1 -Cleanup     # Clean up
```

---

## Troubleshooting

### Minikube won't start
```bash
# Check Docker is running
docker ps

# Delete and recreate
minikube delete
minikube start --driver=docker --cpus=4 --memory=6144

# Use different driver
minikube start --driver=podman  # or kvm2, virtualbox
```

### Pods stuck in Pending
```bash
# Check node resources
kubectl top nodes
kubectl describe pod <pod-name> -n <namespace>

# Increase Minikube resources
minikube stop
minikube start --cpus=6 --memory=8192
```

### Falco not detecting events
```bash
# Check Falco is running
kubectl get pods -n falco

# Check logs
kubectl logs -l app.kubernetes.io/name=falco -n falco

# Verify eBPF driver
kubectl exec -n falco falco-xxxxx -- falco --version
```

### Can't access Grafana/Services
```bash
# Check services are running
kubectl get svc -n monitoring
kubectl get svc -n falco

# Verify port-forward
kubectl port-forward svc/prometheus-grafana 3000:80 -n monitoring

# Check firewall
sudo ufw allow 3000,2802,9090/tcp  # Ubuntu
sudo firewall-cmd --add-port={3000,2802,9090}/tcp  # RHEL
```

---

## Cleanup

```bash
# Delete test namespace
kubectl delete namespace security-test

# Uninstall everything
helm uninstall prometheus -n monitoring
helm uninstall falco -n falco
kubectl delete namespace monitoring falco

# Stop Minikube
minikube stop

# Delete cluster
minikube delete
```
