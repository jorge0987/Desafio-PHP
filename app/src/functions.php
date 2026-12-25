<?php

declare(strict_types=1);

/** @param array<string, mixed> $body */
function respond(array $body, int $status = 200): void
{
    http_response_code($status);
    header('Content-Type: application/json');
    header('Cache-Control: no-store');
    echo json_encode($body, JSON_THROW_ON_ERROR | JSON_UNESCAPED_SLASHES);
}

function env(string $name, string $default): string
{
    $value = getenv($name);

    return $value === false || $value === '' ? $default : $value;
}

/** Métricas no formato do Prometheus. Só há dados de processo quando o PHP roda no FPM. */
function metrics(): string
{
    $labels = sprintf('version="%s",php_version="%s"', addcslashes(env('APP_VERSION', 'dev'), "\\\"\n"), PHP_VERSION);
    $lines = ['# HELP app_info Versao da aplicacao e do PHP.', '# TYPE app_info gauge', "app_info{{$labels}} 1"];

    $fpm = function_exists('fpm_get_status') ? fpm_get_status() : false;
    if ($fpm !== false) {
        $series = [
            ['phpfpm_active_processes', 'gauge', 'Processos ocupados.', 'active-processes'],
            ['phpfpm_idle_processes', 'gauge', 'Processos livres.', 'idle-processes'],
            ['phpfpm_listen_queue', 'gauge', 'Pedidos na fila.', 'listen-queue'],
            ['phpfpm_accepted_connections_total', 'counter', 'Pedidos aceitos.', 'accepted-conn'],
            ['phpfpm_max_children_reached_total', 'counter', 'Vezes no limite de processos.', 'max-children-reached'],
            ['phpfpm_slow_requests_total', 'counter', 'Pedidos lentos.', 'slow-requests'],
        ];
        foreach ($series as [$name, $type, $help, $key]) {
            array_push($lines, "# HELP $name $help", "# TYPE $name $type", "$name {$fpm[$key]}");
        }
    }

    return implode("\n", $lines) . "\n";
}

/** Ocupa CPU de propósito, para exercitar o autoscaling. */
function burnCpu(float $seconds): void
{
    $end = microtime(true) + $seconds;
    while (microtime(true) < $end) {
        hash('sha256', random_bytes(1024));
    }
}
