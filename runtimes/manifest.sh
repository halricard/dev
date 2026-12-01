#!/usr/bin/env bash
# Versões do runtime próprio. Gerado por tools/build-runtimes.sh — não edite à
# mão: o sha256 aqui é o que o install confere antes de extrair.

PHP_RUNTIME_VERSION="8.5.13"
PHP_RUNTIME_FILE="php/php-8.5.13-linux-x86_64.tar.xz"
PHP_RUNTIME_SHA256="685371433fcc6ab89f1bc65c4d22621be459d65640f2b9a1b872c6202f598387"
PHP_RUNTIME_URL=""
# A glibc com que o binário foi linkado. Ele é estático em tudo o mais — OpenSSL,
# ICU, curl, gd e companhia estão dentro —, então esta é a única exigência da
# distribuição, e o install a confere antes de extrair.
PHP_RUNTIME_GLIBC="2.38"
# Extensões que o binário promete trazer, na forma que o `php -m` devolve. O
# install confere uma a uma, e recusa o runtime que trouxer SQLite — o wdev não
# oferece SQLite. O OPcache fica de fora desta lista de propósito: o 8.5 o
# anuncia como "Zend OPcache", com espaço, e ele tem conferência própria pelo
# `php -v`.
PHP_RUNTIME_EXTENSIONS="bcmath bz2 calendar core ctype curl date dom exif fileinfo filter ftp gd hash iconv intl json lexbor libxml mbstring mysqli mysqlnd openssl pcntl pcre pdo pdo_mysql phar posix random readline reflection session simplexml soap sockets sodium spl standard tokenizer uri xml xmlreader xmlwriter xsl zip zlib"

NGINX_RUNTIME_VERSION="1.30.8"
NGINX_RUNTIME_FILE="nginx/nginx-1.30.8-linux-x86_64.tar.xz"
NGINX_RUNTIME_SHA256="99443ef621026cfd7efda0af6c9aadf5cb73a088a1140d53bb953ef85fa0625b"
NGINX_RUNTIME_URL=""
