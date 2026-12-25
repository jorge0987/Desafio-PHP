// Carga em ritmo fixo. O ritmo não cai quando o serviço fica lento, então a fila aparece.
// Uso: k6 run -e BASE_URL=... -e RATE=100 -e DURATION=60s -e MAX_ERROR_RATE=0 tests/k6/load.js
import http from 'k6/http';
import { Counter } from 'k6/metrics';

const BASE_URL = __ENV.BASE_URL || 'http://localhost:8080';
const PATH = __ENV.TARGET || '/';
const versions = new Counter('respostas_por_versao');

export const options = {
  scenarios: {
    carga: {
      executor: 'constant-arrival-rate',
      rate: Number(__ENV.RATE || 100),
      timeUnit: '1s',
      duration: __ENV.DURATION || '60s',
      preAllocatedVUs: 50,
      maxVUs: 500,
    },
  },
  thresholds: {
    http_req_failed: [`rate<=${__ENV.MAX_ERROR_RATE || 0}`],
    http_req_duration: [`p(95)<${__ENV.MAX_P95_MS || 500}`],
    dropped_iterations: ['count<=0'],
  },
  summaryTrendStats: ['med', 'p(95)', 'p(99)', 'max'],
};

export default function () {
  const response = http.get(`${BASE_URL}${PATH}`, { timeout: '10s' });
  if (response.status === 200 && PATH === '/') {
    versions.add(1, { version: response.json('version') });
  }
}

export function handleSummary(data) {
  const m = data.metrics;
  const line = {
    pedidos: m.http_reqs.values.count,
    erros: m.http_req_failed.values.passes,
    por_segundo: Math.round(m.http_reqs.values.rate),
    p95_ms: Number(m.http_req_duration.values['p(95)'].toFixed(1)),
    p99_ms: Number(m.http_req_duration.values['p(99)'].toFixed(1)),
    descartados: m.dropped_iterations ? m.dropped_iterations.values.count : 0,
  };
  return { stdout: `${JSON.stringify(line)}\n` };
}
