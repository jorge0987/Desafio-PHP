import http from 'k6/http';
import { check } from 'k6';

export let options = {
  vus: 1, // Single user
  duration: '30s', // Quick smoke test
  thresholds: {
    'http_req_duration': ['p(95)<100'], // Strict thresholds for smoke test
    'checks': ['rate==1'],
    'http_req_failed': ['rate<0.001'], // Very low error tolerance
  },
};

const BASE_URL = __ENV.BASE_URL || 'http://localhost:8080';

// Confere a resposta e, se falhar, mostra o que chegou.
function expect(path, name, condition) {
  const response = http.get(`${BASE_URL}${path}`);

  if (!check(response, { [name]: condition })) {
    console.error(
      `FAILED "${name}": status=${response.status} error="${response.error}" ` +
      `time=${response.timings.duration.toFixed(1)}ms body=${JSON.stringify(String(response.body).slice(0, 200))}`
    );
  }
}

function isHealthy(response) {
  return response.status === 200 && String(response.body).includes('"status":"healthy"');
}

export default function() {
  expect('/health', '/health returns 200 and healthy', isHealthy);
  expect('/ready', '/ready returns 200 and healthy', isHealthy);

  for (const path of ['/ping', '/info', '/metrics']) {
    expect(path, `${path} returns 200`, (r) => r.status === 200);
  }
}

export function handleSummary(data) {
  let passed = data.metrics.checks.values.passes;
  let failed = data.metrics.checks.values.fails;
  let success_rate = (passed / (passed + failed)) * 100;
  
  console.log(`Smoke Test Results:`);
  console.log(`- Checks Passed: ${passed}`);
  console.log(`- Checks Failed: ${failed}`);
  console.log(`- Success Rate: ${success_rate.toFixed(2)}%`);
  
  return {
    'benchmarks/results/smoke-test-summary.json': JSON.stringify({
      test_type: 'smoke',
      timestamp: new Date().toISOString(),
      success_rate: success_rate,
      total_checks: passed + failed,
      passed_checks: passed,
      failed_checks: failed,
      average_response_time: data.metrics.http_req_duration.values.avg,
    }, null, 2),
  };
}
