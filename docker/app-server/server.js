import express from 'express';
import fs from 'fs';
import os from 'os';
import path from 'path';
import osu from 'os-utils';
import pino from 'pino';
import promClient from 'prom-client';

const app = express();
const port = process.env.PORT || 3000;

const logFile = process.env.LOG_FILE || '/var/log/sherlock-logs/app-server.log';
const logDir = path.dirname(logFile);
let fileStream = null;
try {
  fs.mkdirSync(logDir, { recursive: true });
  fileStream = pino.destination({ dest: logFile, sync: false });
} catch (err) {
  // Fall back to stdout-only logging if file setup fails
  // eslint-disable-next-line no-console
  console.warn(`Failed to enable file logging: ${String(err)}`);
}

const logStreams = [{ stream: process.stdout }];
if (fileStream) {
  logStreams.push({ stream: fileStream });
}
const logger = pino(
  {
    level: process.env.LOG_LEVEL || 'info',
    base: { service: 'app-server' }
  },
  pino.multistream(logStreams)
);

const registry = new promClient.Registry();
promClient.collectDefaultMetrics({ register: registry });

const httpRequestDurationSeconds = new promClient.Histogram({
  name: 'http_request_duration_seconds',
  help: 'HTTP request duration in seconds',
  labelNames: ['method', 'route', 'status_code'],
  buckets: [0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5],
  registers: [registry]
});

const httpRequestsTotal = new promClient.Counter({
  name: 'http_requests_total',
  help: 'Total number of HTTP requests',
  labelNames: ['method', 'route', 'status_code'],
  registers: [registry]
});

const appActiveRequests = new promClient.Gauge({
  name: 'app_active_requests',
  help: 'Number of in-flight HTTP requests',
  registers: [registry]
});

const appInfo = new promClient.Gauge({
  name: 'app_build_info',
  help: 'Application build information',
  labelNames: ['version', 'node_version'],
  registers: [registry]
});
appInfo.set(
  { version: process.env.APP_VERSION || 'dev', node_version: process.version },
  1
);

app.use((req, res, next) => {
  const start = process.hrtime.bigint();
  let finished = false;
  appActiveRequests.inc();

  const finalize = () => {
    if (finished) return;
    finished = true;
    appActiveRequests.dec();

    const durationSeconds = Number(process.hrtime.bigint() - start) / 1e9;
    const route = req.route?.path || req.path || 'unknown';
    const labels = {
      method: req.method,
      route,
      status_code: String(res.statusCode)
    };

    httpRequestDurationSeconds.observe(labels, durationSeconds);
    httpRequestsTotal.inc(labels);

    logger.info(
      {
        method: req.method,
        path: req.originalUrl,
        statusCode: res.statusCode,
        durationMs: Math.round(durationSeconds * 1000),
        ip: req.ip
      },
      'request'
    );
  };

  res.on('finish', finalize);
  res.on('close', finalize);
  next();
});

app.get('/health', (req, res) => {
  res.status(200).json({ status: 'ok' });
});

app.get('/api/status', (req, res) => {
  res.json({ status: 'ok', time: new Date().toISOString() });
});

app.get('/api/metrics', async (req, res) => {
  try {
    const hostname = os.hostname();
    const platform = os.platform();
    const arch = os.arch();
    const release = os.release();
    const cpus = os.cpus();
    const totalMem = os.totalmem();
    const freeMem = os.freemem();
    const loadAvg = os.loadavg();

    const cpuPercent = await new Promise((resolve, reject) => {
      let settled = false;
      const t = setTimeout(() => {
        if (settled) return;
        settled = true;
        // Timeout: return null to avoid hanging the request
        resolve(null);
      }, 1500);
      try {
        osu.cpuUsage((val) => {
          if (settled) return;
          settled = true;
          clearTimeout(t);
          resolve(typeof val === 'number' ? val : null);
        });
      } catch (e) {
        if (settled) return;
        settled = true;
        clearTimeout(t);
        reject(e);
      }
    }).catch(() => null);

    const metrics = {
      server: 'app-server',
      hostname,
      os: { platform, arch, release },
      cpu: {
        cores: cpus.length,
        model: cpus[0]?.model,
        speedMHz: cpus[0]?.speed,
        usagePercent: cpuPercent == null ? null : Math.round(cpuPercent * 10000) / 100,
        loadAverage: { '1m': loadAvg[0], '5m': loadAvg[1], '15m': loadAvg[2] }
      },
      memory: {
        totalBytes: totalMem,
        freeBytes: freeMem,
        usedBytes: totalMem - freeMem,
        usedPercent: Math.round(((totalMem - freeMem) / totalMem) * 10000) / 100
      },
      network: {
        interfaces: Object.fromEntries(Object.entries(os.networkInterfaces() || {}))
      },
      timestamp: new Date().toISOString()
    };
    res.json(metrics);
  } catch (err) {
    logger.error({ err }, 'metrics_collection_failed');
    res.status(500).json({ error: 'failed_to_collect_metrics', message: String(err) });
  }
});

app.get('/metrics', async (req, res) => {
  try {
    res.set('Content-Type', registry.contentType);
    res.end(await registry.metrics());
  } catch (err) {
    logger.error({ err }, 'prometheus_metrics_failed');
    res.status(500).send('failed_to_collect_metrics');
  }
});

app.listen(port, () => {
  logger.info({ port }, 'app_server_started');
});
