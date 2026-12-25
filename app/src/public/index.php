<?php

// ==========================================
// Minimal Laravel Bootstrap - index.php
// ==========================================

// Basic autoloader (simples para demo)
require_once __DIR__ . '/../bootstrap.php';

// Routes handler
$uri = parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH);
$method = $_SERVER['REQUEST_METHOD'];

// Health check endpoints
if ($uri === '/ping' && $method === 'GET') {
    header('Content-Type: application/json');
    echo json_encode([
        'status' => 'pong',
        'server_type' => 'php-fpm',
        'php_version' => PHP_VERSION,
        'timestamp' => date('c')
    ]);
    exit;
}

if (in_array($uri, ['/health', '/ready'], true) && $method === 'GET') {
    header('Content-Type: application/json');

    $health = [
        'status' => 'healthy',
        'server_type' => 'php-fpm',
        'php_version' => PHP_VERSION,
        'timestamp' => date('c'),
        'checks' => [
            'opcache' => function_exists('opcache_get_status'),
            'redis' => extension_loaded('redis'),
            'pdo' => extension_loaded('pdo'),
        ]
    ];

    echo json_encode($health);
    exit;
}

if ($uri === '/metrics' && $method === 'GET') {
    header('Content-Type: text/plain; version=0.0.4; charset=utf-8');

    echo "# HELP app_info Versao da aplicacao e do PHP.\n# TYPE app_info gauge\n";
    echo 'app_info{version="1.0.0",php_version="' . PHP_VERSION . "\"} 1\n";

    // Só existe quando o PHP roda no FPM
    $fpm = function_exists('fpm_get_status') ? fpm_get_status() : false;
    $metrics = [
        ['phpfpm_active_processes', 'gauge', 'Processos ocupados.', 'active-processes'],
        ['phpfpm_idle_processes', 'gauge', 'Processos livres.', 'idle-processes'],
        ['phpfpm_listen_queue', 'gauge', 'Pedidos na fila.', 'listen-queue'],
        ['phpfpm_accepted_connections_total', 'counter', 'Pedidos aceitos.', 'accepted-conn'],
        ['phpfpm_max_children_reached_total', 'counter', 'Vezes no limite de processos.', 'max-children-reached'],
        ['phpfpm_slow_requests_total', 'counter', 'Pedidos lentos.', 'slow-requests'],
    ];
    foreach ($fpm ? $metrics : [] as [$name, $type, $help, $key]) {
        echo "# HELP $name $help\n# TYPE $name $type\n$name {$fpm[$key]}\n";
    }

    exit;
}

if ($uri === '/stress' && $method === 'GET') {
    header('Content-Type: application/json');

    $duration = min((int) ($_GET['duration'] ?? 1), 5); // Max 5 segundos
    $startTime = microtime(true);
    $startMemory = memory_get_usage(true);

    // CPU stress
    $endTime = $startTime + $duration;
    while (microtime(true) < $endTime) {
        hash('sha256', random_bytes(1024));
    }

    $actualDuration = microtime(true) - $startTime;
    $memoryUsed = memory_get_usage(true) - $startMemory;

    echo json_encode([
        'message' => 'Stress test completed',
        'server_type' => 'php-fpm',
        'duration_requested' => $duration,
        'duration_actual' => round($actualDuration, 2),
        'memory_used_mb' => round($memoryUsed / 1024 / 1024, 2),
        'timestamp' => date('c')
    ]);
    exit;
}

if ($uri === '/' || $uri === '/info') {
    header('Content-Type: application/json');
    echo json_encode([
        'message' => 'Laravel K8s Demo - Simple Version',
        'version' => '1.0.0',
        'server_type' => 'php-fpm',
        'php_version' => PHP_VERSION,
        'environment' => 'demo',
        'endpoints' => [
            'health' => [
                'ping' => '/ping',
                'health' => '/health',
                'ready' => '/ready',
            ],
            'monitoring' => [
                'metrics' => '/metrics',
            ],
            'testing' => [
                'stress' => '/stress?duration=2',
                'info' => '/info',
            ]
        ],
        'timestamp' => date('c')
    ]);
    exit;
}

// 404 for other routes
header('HTTP/1.0 404 Not Found');
header('Content-Type: application/json');
echo json_encode(['error' => 'Not Found', 'uri' => $uri]);
exit;
