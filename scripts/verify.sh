#!/bin/bash
# Sherlock Logs verification script (WSL/Linux/Mac)

set -u

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

APP_VM_IP="${APP_VM_IP:-}"
MONITORING_VM_IP="${MONITORING_VM_IP:-}"

log_ok() { echo -e "${GREEN}✅ $1${NC}"; }
log_warn() { echo -e "${YELLOW}⚠️  $1${NC}"; }
log_fail() { echo -e "${RED}❌ $1${NC}"; }

get_ip_from_gcloud() {
  local name="$1"
  gcloud compute instances list \
    --filter="name=($name)" \
    --format="value(EXTERNAL_IP)" 2>/dev/null | head -n 1
}

if [ -z "$APP_VM_IP" ]; then
  APP_VM_IP="$(get_ip_from_gcloud sherlock-logs)"
fi

if [ -z "$MONITORING_VM_IP" ]; then
  MONITORING_VM_IP="$(get_ip_from_gcloud monitoring-logging)"
fi

if [ -z "$APP_VM_IP" ]; then
  log_warn "APP_VM_IP not set and could not resolve via gcloud."
  log_warn "Set it manually: APP_VM_IP=<ip> ./scripts/verify.sh"
fi

if [ -z "$MONITORING_VM_IP" ]; then
  log_warn "MONITORING_VM_IP not set and could not resolve via gcloud."
  log_warn "Set it manually: MONITORING_VM_IP=<ip> ./scripts/verify.sh"
fi

fail_count=0

check_url() {
  local name="$1"
  local url="$2"
  if curl -fsS --max-time 8 "$url" >/dev/null; then
    log_ok "$name ($url)"
  else
    log_fail "$name ($url)"
    fail_count=$((fail_count + 1))
  fi
}

echo "== App checks =="
if [ -n "$APP_VM_IP" ]; then
  check_url "Load balancer" "http://${APP_VM_IP}:8080"
  check_url "App health" "http://${APP_VM_IP}:3000/health"
  check_url "Web server 1 health" "http://${APP_VM_IP}:8081/health"
  check_url "Web server 2 health" "http://${APP_VM_IP}:8082/health"
  check_url "Prometheus metrics (app)" "http://${APP_VM_IP}:3000/metrics"
else
  log_warn "Skipping app checks (APP_VM_IP missing)."
fi

echo ""
echo "== Monitoring checks =="
if [ -n "$MONITORING_VM_IP" ]; then
  check_url "Grafana" "http://${MONITORING_VM_IP}:3000/login"
  check_url "Prometheus" "http://${MONITORING_VM_IP}:9090/-/ready"
  check_url "Alertmanager" "http://${MONITORING_VM_IP}:9093/-/ready"
  check_url "Kibana" "http://${MONITORING_VM_IP}:5601/api/status"
  check_url "Elasticsearch" "http://${MONITORING_VM_IP}:9200"
else
  log_warn "Skipping monitoring checks (MONITORING_VM_IP missing)."
fi

echo ""
if [ "$fail_count" -eq 0 ]; then
  log_ok "All checks passed."
  exit 0
else
  log_fail "$fail_count check(s) failed."
  exit 1
fi
