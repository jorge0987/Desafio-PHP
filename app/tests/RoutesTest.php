<?php

declare(strict_types=1);

namespace Tests;

use PHPUnit\Framework\Attributes\DataProvider;
use PHPUnit\Framework\TestCase;

/**
 * Sobe o index.php no servidor embutido do PHP e confere as rotas por HTTP.
 */
final class RoutesTest extends TestCase
{
    private const ADDRESS = '127.0.0.1:18080';

    /** @var resource|null */
    private static $server = null;

    public static function setUpBeforeClass(): void
    {
        $command = [PHP_BINARY, '-S', self::ADDRESS, __DIR__ . '/../src/public/index.php'];
        $log = ['file', '/dev/null', 'w'];
        $server = proc_open($command, [1 => $log, 2 => $log], $pipes);
        self::assertIsResource($server);
        self::$server = $server;

        for ($i = 0; $i < 50; $i++) {
            if (@file_get_contents('http://' . self::ADDRESS . '/health') !== false) {
                return;
            }
            usleep(100_000);
        }
        self::fail('O servidor de teste não respondeu.');
    }

    public static function tearDownAfterClass(): void
    {
        if (self::$server !== null) {
            proc_terminate(self::$server);
            proc_close(self::$server);
        }
    }

    /** @return array{int, string} */
    private static function request(string $path, string $method = 'GET'): array
    {
        $context = stream_context_create(['http' => ['method' => $method, 'ignore_errors' => true]]);
        $body = file_get_contents('http://' . self::ADDRESS . $path, false, $context);
        preg_match('#^HTTP/\S+ (\d+)#', $http_response_header[0], $match);

        return [(int) $match[1], (string) $body];
    }

    /** @return array<string, array{string}> */
    public static function healthRoutes(): array
    {
        return ['health' => ['/health'], 'ready' => ['/ready']];
    }

    #[DataProvider('healthRoutes')]
    public function testHealthRoutesAnswerFromPhp(string $path): void
    {
        [$status, $body] = self::request($path);

        self::assertSame(200, $status);
        self::assertSame('healthy', json_decode($body, true)['status']);
    }

    public function testInfoReportsPhpVersion(): void
    {
        [$status, $body] = self::request('/info');

        self::assertSame(200, $status);
        self::assertSame(PHP_VERSION, json_decode($body, true)['php_version']);
    }

    public function testMetricsUseThePrometheusFormat(): void
    {
        [$status, $body] = self::request('/metrics');

        self::assertSame(200, $status);
        foreach (explode("\n", trim($body)) as $line) {
            self::assertMatchesRegularExpression('/^(# (HELP|TYPE) \S+ .+|[a-z_]+(\{.*\})? \d+)$/', $line);
        }
    }

    public function testStressIsLimitedToFiveSeconds(): void
    {
        [$status, $body] = self::request('/stress?duration=60');

        self::assertSame(200, $status);
        self::assertSame(5, json_decode($body, true)['duration_requested']);
    }

    public function testUnknownRouteReturns404(): void
    {
        self::assertSame(404, self::request('/nao-existe')[0]);
        self::assertSame(404, self::request('/health', 'POST')[0]);
    }
}
