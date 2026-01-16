# Sherlock Logs 🔎

Sherlock Logs is a focused observability stack for GCP VMs and Docker workloads. It delivers real-time metrics, centralized logs, and alerting with minimal setup using Terraform, Ansible, and Docker.

## What you get

- Prometheus + Grafana for metrics and dashboards
- ELK stack (Elasticsearch, Logstash, Kibana) for centralized logs
- Filebeat for log shipping
- Alertmanager with external webhook notifications

## Quick start (WSL / Linux / Mac)

```bash
./scripts/deploy.sh
```

Optional flags:
```bash
./scripts/deploy.sh --skip-terraform
./scripts/deploy.sh --skip-ansible
./scripts/deploy.sh --destroy
```

Verify everything (auto-detects VM IPs via gcloud):
```bash
./scripts/verify.sh
```

## Prerequisites

- Terraform v1.5+
- gcloud CLI (authenticated)
- Ansible
- GCP project + SSH key

## Configuration

Edit `terraform/terraform.tfvars`:

```hcl
project_id = "your-gcp-project-id"
region     = "europe-north1"
zone       = "europe-north1-a"
vm_count   = 1
monitoring_vm_enabled      = true
monitoring_vm_machine_type = "e2-small"
monitoring_vm_disk_size    = 30
monitoring_vm_tags         = ["monitoring"]
```

Tip: ELK is heavy on `e2-micro`. Use `e2-small` (or larger) for the monitoring VM if you see high CPU or SSH hangs.

## Access

- Grafana: `http://<MONITORING_VM_IP>:3000` (admin / admin)
- Prometheus: `http://<MONITORING_VM_IP>:9090`
- Alertmanager: `http://<MONITORING_VM_IP>:9093`
- Kibana: `http://<MONITORING_VM_IP>:5601`
- Elasticsearch: `http://<MONITORING_VM_IP>:9200`

## Dashboards & Alerts

- Grafana dashboards: VM Performance, Docker Containers, App Performance
- Kibana dashboards: System Logs, Application Logs, Docker Logs
- Alert rules: `ansible/playbooks/templates/observability/alerts.yml.j2`
- External notifications: set `alertmanager_webhook_url` in `ansible/playbooks/observability.yml`

## Testing

```bash
./tests/code-quality.sh
./tests/security-scan.sh
BASE_URL=http://<APP_VM_IP>:8080 VM_IP=<APP_VM_IP> ./tests/integration-test.sh
TARGET_URL=http://<APP_VM_IP>:8080 ./tests/performance-test.sh
```

## Docs

- Setup: `docs/GCP_BEGINNER_SETUP.md`
- Install: `docs/INSTALLATION_GUIDE.md`
- Decisions: `docs/what-and-why/ARCHITECTURE_DECISIONS.md`
- Progress: `docs/what-and-why/PROJECT_PROGRESS.md`

## Cleanup

```bash
cd terraform
terraform destroy
```
