# syntax=docker/dockerfile:1
# Versões com defeito de propósito, para provar que a entrega as recusa.
ARG BASE
FROM ${BASE} AS erro
# As probes continuam boas; só o tráfego real mostra o defeito.
COPY <<'PHP' /app/public/index.php
<?php
if ($_SERVER['REQUEST_URI'] === '/health') {
    echo 'ok';
    return;
}
http_response_code(500);
PHP
ENV APP_VERSION=erro

FROM ${BASE} AS quebrada
COPY <<'PHP' /app/public/index.php
<?php erro de sintaxe
PHP
ENV APP_VERSION=quebrada
