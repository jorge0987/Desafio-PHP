<?php

declare(strict_types=1);

require __DIR__ . '/../functions.php';

$path = parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH);

if (!in_array($_SERVER['REQUEST_METHOD'], ['GET', 'HEAD'], true)) {
    header('Allow: GET, HEAD');
    respond(['error' => 'Method Not Allowed'], 405);
    return;
}

switch ($path) {
    case '/':
        respond([
            'service' => 'desafio-php',
            'version' => env('APP_VERSION', 'dev'),
            'php' => PHP_VERSION,
            'pod' => env('POD_NAME', (string) gethostname()),
        ]);
        break;

    case '/health':
        respond(['status' => 'healthy']);
        break;

    case '/metrics':
        header('Content-Type: text/plain; version=0.0.4; charset=utf-8');
        echo metrics();
        break;

    case '/stress':
        // Desligada por padrão: qualquer pessoa poderia usá-la para derrubar o serviço.
        if (env('STRESS_ENABLED', 'false') !== 'true') {
            respond(['error' => 'Not Found'], 404);
            break;
        }
        $ms = max(1, min((int) ($_GET['ms'] ?? 100), 5000));
        burnCpu($ms / 1000);
        respond(['burned_ms' => $ms]);
        break;

    default:
        respond(['error' => 'Not Found'], 404);
}
