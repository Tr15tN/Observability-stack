# Sherlock Logs — Observability Guide

This guide covers the explanations and operational steps required for the project evaluation.

## Monitoring Models (Push vs Pull)

**Push-based** systems send metrics to a central collector (agents push on schedule).  
**Pull-based** systems expose metrics endpoints and the collector scrapes them.

**Why Prometheus uses pull:**
- Scrape timing is controlled centrally and consistent.
- Targets can be discovered and scraped dynamically.
- Pulling enables easy debugging (`curl /metrics`).
- Prometheus can detect target health via scrape status (`up`).

## Prometheus vs Nagios/Zabbix

**Prometheus advantages:**
- Native time-series DB with PromQL for rich queries.
- Pull model + service discovery works well in dynamic environments.
- Strong ecosystem (exporters, client libs, Alertmanager).

**Prometheus disadvantages:**
- Not ideal for long-term retention without remote storage.
- Single-node by default (federation/remote-write needed for scale).

**Nagios/Zabbix advantages:**
- Mature, agent-based approach for legacy environments.
- Strong host/service checks and templating.

**Nagios/Zabbix disadvantages:**
- Less flexible time-series querying.
- Heavier configuration for dynamic environments.

## ELK Stack Architecture

- **Elasticsearch**: storage + indexing for search and analytics.
- **Logstash**: ingestion + parsing + routing.
- **Kibana**: visualization and exploration UI.

Flow: `Filebeat → Logstash → Elasticsearch → Kibana`

## Grafana vs Kibana/Datadog

- **Grafana**: best-in-class dashboards for metrics (Prometheus, etc.).
- **Kibana**: best for log search & analysis over Elasticsearch.
- **Datadog**: managed SaaS, faster time-to-value but higher cost.

## Scrape Interval

Prometheus scrapes every 15s by default:
```
global:
  scrape_interval: 15s
```

Change it in `ansible/playbooks/templates/observability/prometheus.yml.j2`.

## Grafana: PromQL Queries You Can Use

Use these in Grafana's query editor (Prometheus data source):

**VM CPU usage %**
```
100 * (1 - avg by (instance) (rate(node_cpu_seconds_total{mode="idle"}[5m])))
```

**VM memory usage %**
```
100 * (1 - (node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes))
```

**Disk read/write bytes per second**
```
rate(node_disk_read_bytes_total[5m])
rate(node_disk_written_bytes_total[5m])
```

**Container CPU (cores)**
```
sum by (container) (rate(container_cpu_usage_seconds_total{container!=""}[5m]))
```

**Container memory (bytes)**
```
container_memory_working_set_bytes{container!=""}
```

**App requests per second**
```
sum(rate(http_requests_total[5m]))
```

**App error rate (5xx)**
```
sum(rate(http_requests_total{status_code=~"5.."}[5m])) / sum(rate(http_requests_total[5m]))
```

**App p95 latency**
```
histogram_quantile(0.95, sum by (le) (rate(http_request_duration_seconds_bucket[5m])))
```

## Exporters (Node Exporter, cAdvisor)

Common issues:
- **Firewall** blocks ports (`9100`, `8089`).
- **Wrong target IP** (use internal IPs).
- **Container permissions** (cAdvisor needs privileged access).

## Application Metrics

The app exposes Prometheus metrics via `prom-client` at `/metrics`.  
Custom metric example: `app_active_requests` (gauge).

## Logging & Parsing

App logs are JSON (Pino). Logstash parses JSON when the message looks like `{...}`.  
When log format is inconsistent:
- Use `json` filter + tag failures.
- Route parse failures to a separate index.

Current Logstash config handles both raw and JSON logs.

## Dashboards

**Grafana dashboards** (Prometheus):
- VM Performance
- Docker Container
- Application Performance

**Kibana dashboards** (Elasticsearch):
- System Logs
- Application Logs
- Docker Logs

## Real-Time & Retention

**Real-time**: Prometheus scrapes frequently and dashboards refresh.  
**Retention**: Prometheus retention set to 7d:
```
--storage.tsdb.retention.time=7d
```

**Logs**: Use Elasticsearch ILM for long-term retention (example policy):
```
PUT _ilm/policy/logs-policy
{
  "policy": {
    "phases": {
      "hot": { "actions": {} },
      "delete": { "min_age": "14d", "actions": { "delete": {} } }
    }
  }
}
```

## CI/CD & Dynamic Agent Config

CI/CD runs Ansible with inventory generated from Terraform outputs.  
Dynamic configuration uses:
- inventory host vars
- environment variables
- playbook variables (e.g., webhook URLs)

## Alerts

**Prometheus/Alertmanager**: threshold + trend alerts in `alerts.yml.j2`.  
**Grafana alerts**: provisioned rule for CPU threshold.  
**Logstash alerts**: log pattern notifications via webhook.

### Avoiding alert fatigue
- Use reasonable `for:` durations.
- Group alerts by instance.
- Add severity labels and route only critical alerts.

## Simulation Commands

CPU > 80%:
```
stress-ng --cpu 8 --timeout 360s
```

Disk < 20%:
```
fallocate -l 10G large_file.img
```

Memory > 90%:
```
stress-ng --vm 2 --vm-bytes 80% --timeout 360s
```

Container restarts:
```
docker run --restart=always --name test_container ubuntu /bin/bash -c "sleep 10; exit 1"
```

Container memory > 80%:
```
docker run -m 512m --name memory_test ubuntu /bin/bash -c "stress-ng --vm 1 --vm-bytes 450M --timeout 360s"
```

VM unreachable:
```
sudo ifconfig eth0 down
```

Elasticsearch health yellow/red:
```
docker stop elasticsearch
```
