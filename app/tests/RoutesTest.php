<?php

declare(strict_types=1);

namespace Tests;

use PHPUnit\Framework\Attributes\DataProvider;
use PHPUnit\Framework\TestCase;

/** Sobe o index.php no servidor embutido do PHP e confere as rotas por HTTP. */
final class RoutesTest extends TestCase
{
    /** @var array<string, resource> */
    private static array $servers = [];

    private const DEFAULT = '127.0.0.1:18080';
    private const STRESS = '127.0.0.1:18081';

    public static function setUpBeforeClass(): void
    {
        self::start(self::DEFAULT, ['APP_VERSION' => '1.2.3"x']);
        self::start(self::STRESS, ['STRESS_ENABLED' => 'true']);
    }

    /** @param array<string, string> $env */
    private static function start(string $address, array $env): void
    {
        $log = ['file', '/dev/null', 'w'];
        $command = [PHP_BINARY, '-S', $address, __DIR__ . '/../src/public/index.php'];
        $server = proc_open($command, [1 => $log, 2 => $log], $pipes, null, $env + getenv());
        self::assertIsResource($server);
        self::$servers[$address] = $server;

        for ($i = 0; $i < 50; $i++) {
            $socket = @stream_socket_client("tcp://$address");
            if ($socket !== false) {
                fclose($socket);
                return;
            }
            usleep(100_000);
        }
        self::fail("O servidor de teste não respondeu em $address.");
    }

    public static function tearDownAfterClass(): void
    {
        foreach (self::$servers as $server) {
            proc_terminate($server);
            proc_close($server);
        }
    }

    /** @return array{int, string} */
    private static function request(string $path, string $method = 'GET', string $address = self::DEFAULT): array
    {
        $context = stream_context_create(['http' => ['method' => $method, 'ignore_errors' => true]]);
        $body = file_get_contents("http://$address$path", false, $context);
        preg_match('#^HTTP/\S+ (\d+)#', (http_get_last_response_headers() ?? [])[0] ?? '', $match);

        return [(int) ($match[1] ?? 0), (string) $body];
    }

    public function testHealthAnswersFromPhp(): void
    {
        self::assertSame([200, '{"status":"healthy"}'], self::request('/health'));
    }

    public function testRootReportsVersionAndPhp(): void
    {
        [$status, $body] = self::request('/?a=1');
        $json = json_decode($body, true);

        self::assertSame(200, $status);
        self::assertSame('1.2.3"x', $json['version']);
        self::assertSame(PHP_VERSION, $json['php']);
    }

    public function testMetricsUseThePrometheusFormat(): void
    {
        [$status, $body] = self::request('/metrics');

        self::assertSame(200, $status);
        self::assertStringContainsString('version="1.2.3\"x"', $body);
        foreach (explode("\n", trim($body)) as $line) {
            self::assertMatchesRegularExpression('/^(# (HELP|TYPE) \S+ .+|[a-z_]+(\{.*\})? \d+)$/', $line);
        }
    }

    public function testStressIsOffByDefault(): void
    {
        self::assertSame(404, self::request('/stress')[0]);
    }

    /** @return array<string, array{string, int}> */
    public static function stressLimits(): array
    {
        return ['negativo' => ['-5', 1], 'texto' => ['abc', 1], 'normal' => ['50', 50], 'acima' => ['99999', 5000]];
    }

    #[DataProvider('stressLimits')]
    public function testStressIsLimited(string $ms, int $expected): void
    {
        [$status, $body] = self::request("/stress?ms=$ms", address: self::STRESS);

        self::assertSame(200, $status);
        self::assertSame($expected, json_decode($body, true)['burned_ms']);
    }

    public function testUnknownRouteAndMethodAreRejected(): void
    {
        self::assertSame(404, self::request('/nao-existe')[0]);
        self::assertSame(405, self::request('/health', 'POST')[0]);
    }
}
