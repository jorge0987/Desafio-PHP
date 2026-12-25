# Versões com defeito de propósito, para provar que a entrega as recusa.
ARG BASE
FROM ${BASE} AS erro
# As probes continuam boas; só o tráfego real mostra o defeito.
RUN printf '%s\n' '<?php' \
    'if ($_SERVER["REQUEST_URI"] === "/health") { echo "ok"; return; }' \
    'http_response_code(500);' > /app/public/index.php
ENV APP_VERSION=erro

FROM ${BASE} AS quebrada
RUN echo '<?php erro de sintaxe' > /app/public/index.php
ENV APP_VERSION=quebrada
