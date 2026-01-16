# What Is Sherlock Logs?

This is a small, end‑to‑end observability stack you can use to **see what your servers and app are doing** in real time.
It gives you **metrics** (CPU, memory, requests), **logs** (errors, access), and **alerts** when something breaks.

Think of it as a dashboard for your infrastructure.

## The Big Picture

1) **App + web servers** run on the app VM  
2) **Exporters** expose metrics from VM + containers  
3) **Prometheus** scrapes metrics  
4) **Grafana** visualizes metrics + alerts  
5) **Filebeat → Logstash → Elasticsearch** moves + stores logs  
6) **Kibana** lets you search and analyze logs  

## What You Can Do With Each Tool

### Prometheus (metrics collector)
- Check if metrics are being scraped from each VM/container
- Run quick PromQL queries (e.g., CPU usage)
- Validate alert rules

### Grafana (metrics dashboards + alerts)
- See VM and container health at a glance
- Visualize app latency and error rate
- Configure alert rules

Quick PromQL examples:
- CPU %: `100 * (1 - avg by (instance) (rate(node_cpu_seconds_total{mode="idle"}[5m])))`
- RPS: `sum(rate(http_requests_total[5m]))`
- p95 latency: `histogram_quantile(0.95, sum by (le) (rate(http_request_duration_seconds_bucket[5m])))`

### Elasticsearch (log database)
- Stores logs so you can search and filter them later

### Logstash (log parser)
- Cleans and parses logs before sending to Elasticsearch
- Can trigger alerts on error patterns

### Kibana (log UI)
- Search logs by host, container, severity, time range
- Build log dashboards for troubleshooting

## Quick “What Should I Click” Guide

### Grafana
- Go to `http://<MONITORING_VM_IP>:3000`
- Login: `admin / admin`
- Open dashboards:
  - VM Performance
  - Docker Container
  - Application Performance

### Kibana
- Go to `http://<MONITORING_VM_IP>:5601`
- Open **Discover**
- Choose the `logstash-*` index
- Filter by:
  - `log_type : "system"`
  - `log_type : "app"`
  - `log_type : "docker"`

## What the Web Page Shows

The landing page is a **live view**:
- Load balancer health
- App server health
- Basic CPU/RAM metrics from `/api/metrics`

This confirms the web stack is working and gives a simple visual signal.

### Traffic Simulator

The page includes a **Traffic** button that fires requests to `/api/status`.
This creates a small, visible request stream so you can see:
- load balancer activity
- app metrics change
- request counters increase in Grafana

It runs in your browser only. No extra server config needed.

## Common Questions

**Why isn’t Kibana working immediately?**  
It may be initializing or waiting for Elasticsearch. Give it a few minutes after startup.

**Why are dashboards empty?**  
Prometheus/Elasticsearch might not have enough data yet. Refresh after a minute.

**What if I see connection timeouts?**  
Check the monitoring VM firewall (ports 3000, 5601, 9090, 9093, 9200).

## Key URLs (Example)

App VM:
- `http://35.228.120.205:8080`

Monitoring VM:
- Grafana: `http://35.228.210.6:3000`
- Kibana: `http://35.228.210.6:5601`

## Why This Matters

This stack is the difference between:
- “Something is down”  
and  
- “We know which service failed, why it failed, and when it started.”

