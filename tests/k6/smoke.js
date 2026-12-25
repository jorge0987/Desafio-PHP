// Confere as rotas uma a uma. Uso: k6 run -e BASE_URL=http://localhost:8080 tests/k6/smoke.js
import http from 'k6/http';
import { check } from 'k6';

const BASE_URL = __ENV.BASE_URL || 'http://localhost:8080';

http.setResponseCallback(http.expectedStatuses({ min: 200, max: 499 }));

export const options = {
  vus: 1,
  iterations: 20,
  thresholds: { checks: ['rate==1'] },
};

export default function () {
  const root = http.get(`${BASE_URL}/`);
  check(root, {
    '/ responde pelo PHP': (r) => r.status === 200 && r.json('service') === 'desafio-php',
    '/ traz o id do pedido': (r) => r.headers['X-Request-Id'] !== undefined,
    '/ não mostra a versão do servidor': (r) => !/\d/.test(r.headers['Server'] || ''),
  });
  check(http.get(`${BASE_URL}/health`), { '/health responde 200': (r) => r.status === 200 });
  check(http.get(`${BASE_URL}/metrics`), { '/metrics não é pública': (r) => r.status === 404 });
  check(http.get(`${BASE_URL}/ready`), { '/ready não é pública': (r) => r.status === 404 });
  check(http.get(`${BASE_URL}/nao-existe`), { 'rota desconhecida dá 404': (r) => r.status === 404 });
  check(http.post(`${BASE_URL}/`, 'x'), { 'POST é recusado': (r) => r.status === 405 });
}
