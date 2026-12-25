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

/** Ocupa CPU de propósito, para exercitar o autoscaling. */
function burnCpu(float $seconds): void
{
    $end = microtime(true) + $seconds;
    while (microtime(true) < $end) {
        hash('sha256', random_bytes(1024));
    }
}
