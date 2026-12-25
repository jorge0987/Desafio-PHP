# syntax=docker/dockerfile:1
# Só PHP-FPM. O nginx roda em outro contêiner do mesmo pod (helm/desafio-php).
FROM php:8.5.14-fpm-alpine@sha256:5773ad51c021843cfb14c27c52b65ac090eb246ff49e46431379dee1b4cefe9c

# Correções do Alpine que a imagem base ainda não trouxe. O CI constrói sem cache.
RUN apk upgrade --no-cache

# A imagem base traz configurações que escutam em todas as interfaces.
RUN rm /usr/local/etc/php-fpm.d/*.conf
COPY docker/php.ini /usr/local/etc/php/conf.d/app.ini
COPY docker/php-fpm.conf /usr/local/etc/php-fpm.d/app.conf
COPY src/ /app/

ENV FPM_MAX_CHILDREN=8
ARG VERSION=dev
ENV APP_VERSION=${VERSION}

WORKDIR /app
USER 82:82
EXPOSE 9000
