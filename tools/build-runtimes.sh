#!/usr/bin/env bash
#
# build-runtimes.sh — compila runtimes estáticos do dev a partir do código-fonte oficial.
#
# Uso:
#   tools/build-runtimes.sh php [versão]     # compila PHP CLI e FPM estáticos
#   tools/build-runtimes.sh nginx            # compila nginx estático
#   tools/build-runtimes.sh all [versão]     # compila ambos e atualiza manifesto
#   tools/build-runtimes.sh check-deps       # verifica ferramentas de compilação
#   tools/build-runtimes.sh --help           # exibe esta ajuda
#
# Requisitos do sistema:
#   gcc g++ make autoconf automake libtool bison re2c flex autopoint cmake pkg-config xz-utils bzip2
#
# Contrato do repositório:
#   Nomes em inglês, prosa em português.

set -euo pipefail

DEV_ROOT="${DEV_ROOT:-$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)}"
export DEV_ROOT

BUILD_DIR="${WDEV_BUILD_DIR:-/var/tmp/wdev-runtimes}"
SPC_VERSION="2.8.5"

if [[ -f "$DEV_ROOT/lib/common.sh" ]]; then
  # shellcheck source=lib/common.sh
  source "$DEV_ROOT/lib/common.sh"
fi

if [[ -f "$DEV_ROOT/lib/runtime.sh" ]]; then
  # shellcheck source=lib/runtime.sh
  source "$DEV_ROOT/lib/runtime.sh"
fi

if [[ -f "$DEV_ROOT/runtimes/manifest.sh" ]]; then
  # shellcheck source=runtimes/manifest.sh
  source "$DEV_ROOT/runtimes/manifest.sh"
fi

# O nginx e as bibliotecas que vão estáticas dentro dele, cada fonte conferida
# pelo sha256. O nginx publica só a assinatura PGP: o hash abaixo é o do
# tarball cuja assinatura foi conferida com as chaves de nginx.org/en/pgp_keys.html.
NGINX_SOURCE_VERSION="1.30.8"     # linha estável; https://nginx.org/en/security_advisories.html
NGINX_SOURCE_SHA256="f867314ada32e717b949930859656c48a72dc6657aec598db58af2f98a40e1c1"
NGINX_OPENSSL_VERSION="3.5.9"     # linha LTS; https://openssl-library.org/source/
NGINX_OPENSSL_SHA256="603f5602e2eef00d77fbd429d34dcd5822bb301757a1bc9cdb24c670f1eb859a"
NGINX_PCRE2_VERSION="10.49"       # https://github.com/PCRE2Project/pcre2/releases
NGINX_PCRE2_SHA256="929f0b20e62879252a15886b06c89f1edef61a363cbd5826fb041080a5e557ae"
NGINX_ZLIB_VERSION="1.4"          # https://zlib.net/
NGINX_ZLIB_SHA256="02dd159783677a749c04adbdd02b55b8a2bcc7e054f51b76b549199a916ad584"

PHP_STANDARD_EXTENSIONS="bcmath bz2 calendar core ctype curl date dom exif fileinfo filter ftp gd hash iconv intl json lexbor libxml mbstring mysqli mysqlnd opcache openssl pcntl pcre pdo pdo_mysql phar posix random readline reflection session simplexml soap sockets sodium spl standard tokenizer uri xml xmlreader xmlwriter xsl zip zlib"

# Cores e estilização consistentes com lib/common.sh
C_RESET=$'\033[0m'
C_BOLD=$'\033[1m'
C_DIM=$'\033[2m'
C_RED=$'\033[31m'
C_GREEN=$'\033[32m'
C_YELLOW=$'\033[33m'
C_BLUE=$'\033[34m'
C_CYAN=$'\033[36m'

if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
  :
else
  C_RESET="" C_BOLD="" C_DIM="" C_RED="" C_GREEN="" C_YELLOW="" C_BLUE="" C_CYAN=""
fi

info() { printf '  %s▸%s  %s\n' "$C_BLUE" "$C_RESET" "$*"; }
ok()   { printf '  %s✔%s  %s\n' "$C_GREEN" "$C_RESET" "$*"; }
warn() { printf '  %s▲%s  %s\n' "$C_YELLOW" "$C_RESET" "$*"; }
bad()  { printf '  %s✘%s  %s\n' "$C_RED" "$C_RESET" "$*"; }
hint() { printf '     %s%s%s\n' "$C_DIM" "$*" "$C_RESET"; }
step() { printf '\n%s══ %s ══%s\n\n' "$C_BOLD" "$*" "$C_RESET"; }
die()  { bad "$*"; exit 1; }

usage() {
  cat <<'TXT'

  build-runtimes.sh — construtor de runtimes estáticos do dev

  COMANDOS
    php [versão]        compila PHP CLI e FPM estáticos (ex: 8.4, 8.5)
    nginx               compila o nginx estático
    all [versão]        compila PHP e nginx e atualiza o manifesto
    check-deps          verifica se as ferramentas de compilação estão presentes

  OPÇÕES
    --plan, --dry-run   simula o processo sem executar a compilação
    --force             ignora checagens de ferramentas ausentes
    -h, --help          exibe esta mensagem

  REQUISITOS
    gcc g++ make autoconf automake libtool bison re2c flex autopoint cmake pkg-config xz-utils bzip2

TXT
}

# As séries do runtime e a correção que cada uma fixa. A 8.5 é a padrão do dev;
# a 8.4 é a mais alta que o Moodle aceita. A 8.6 espera o static-php-cli 3: o
# 2.8.5 fixado abaixo não sabe compilá-la.
PHP_DEFAULT_SERIES="8.5"

resolve_php_version() {
  local requested="${1:-$PHP_DEFAULT_SERIES}"
  case "$requested" in
    8.4) printf '8.4.28\n' ;;
    8.5) printf '8.5.13\n' ;;
    *)   printf '%s\n' "$requested" ;;
  esac
}

spc_binary() {
  local spc_dir="$BUILD_DIR/spc-bin"
  local spc_bin="$spc_dir/spc"
  if [[ -x "$spc_bin" ]]; then
    printf '%s\n' "$spc_bin"
    return 0
  fi

  if command -v spc >/dev/null 2>&1; then
    command -v spc
    return 0
  fi

  local cache_dir="${DEV_CACHE:-${HOME}/.cache/dev}/spc"
  if [[ -x "$cache_dir/spc" ]] && "$cache_dir/spc" --version >/dev/null 2>&1; then
    printf '%s\n' "$cache_dir/spc"
    return 0
  fi

  mkdir -p "$cache_dir"
  local spc_url="https://github.com/crazywhalecc/static-php-cli/releases/download/$SPC_VERSION/spc-linux-x86_64.tar.gz"
  info "baixando static-php-cli $SPC_VERSION para compilação local" >&2
  if ! command -v curl >/dev/null 2>&1; then
    return 1
  fi

  local tmp_dir tmp_tar
  tmp_dir="$(mktemp -d)"
  tmp_tar="$tmp_dir/spc.tar.gz"

  if ! curl -fsSL -o "$tmp_tar" "$spc_url"; then
    rm -rf "$tmp_dir"
    return 1
  fi

  if ! tar --no-same-owner -xzf "$tmp_tar" -C "$tmp_dir"; then
    rm -rf "$tmp_dir"
    return 1
  fi

  if [[ ! -f "$tmp_dir/spc" ]]; then
    rm -rf "$tmp_dir"
    return 1
  fi

  chmod +x "$tmp_dir/spc"
  mv -f "$tmp_dir/spc" "$cache_dir/spc"
  rm -rf "$tmp_dir"

  if ! "$cache_dir/spc" --version >/dev/null 2>&1; then
    rm -f "$cache_dir/spc"
    return 1
  fi

  printf '%s\n' "$cache_dir/spc"
}

update_manifest() {
  local version="$1" file="$2" sha256="$3"
  local manifest="$DEV_ROOT/runtimes/manifest.sh"
  local shafile="$DEV_ROOT/runtimes/SHA256SUMS"

  mkdir -p "$DEV_ROOT/runtimes"
  if [[ -f "$shafile" ]]; then
    local tmp_sha
    tmp_sha="$(mktemp)"
    grep -v "${file##*/}" "$shafile" > "$tmp_sha" 2>/dev/null || true
    printf '%s  %s\n' "$sha256" "$file" >> "$tmp_sha"
    sort -u "$tmp_sha" > "$shafile"
    rm -f "$tmp_sha"
  else
    printf '%s  %s\n' "$sha256" "$file" > "$shafile"
  fi

  local series="${version%.*}"
  if [[ "$series" == "$PHP_DEFAULT_SERIES" && -f "$manifest" ]]; then
    sed -i "s|^PHP_RUNTIME_VERSION=.*|PHP_RUNTIME_VERSION=\"$version\"|" "$manifest"
    sed -i "s|^PHP_RUNTIME_FILE=.*|PHP_RUNTIME_FILE=\"$file\"|" "$manifest"
    sed -i "s|^PHP_RUNTIME_SHA256=.*|PHP_RUNTIME_SHA256=\"$sha256\"|" "$manifest"
  fi
  ok "manifesto e SHA256SUMS atualizados para PHP $version"
}

package_php_runtime() {
  local version="$1" src_dir="$2"
  local php_bin=""
  if [[ -x "$src_dir/bin/php" ]]; then
    php_bin="$src_dir/bin/php"
  elif [[ -x "$src_dir/php" ]]; then
    php_bin="$src_dir/php"
  fi

  # Versão fixada e binário têm de coincidir: renomear um build antigo é o que
  # faz um tarball prometer uma correção de segurança que não traz.
  local detected_ver=""
  if [[ -n "$php_bin" ]]; then
    detected_ver="$("$php_bin" -n -r 'echo PHP_VERSION;' 2>/dev/null || true)"
  fi
  [[ "$detected_ver" == "$version" ]] \
    || die "o binário compilado informa PHP ${detected_ver:-desconhecido}, mas o alvo é $version — nada foi empacotado"

  # A exigência de glibc do manifesto vale para todos os tarballs. Um build feito
  # em distribuição mais nova não roda em quem o manifesto promete atender.
  local glibc_floor="${PHP_RUNTIME_GLIBC:-}" required_glibc=""
  [[ -z "$glibc_floor" ]] || required_glibc="$(binary_required_glibc "$php_bin")"
  if [[ -n "$required_glibc" && "$(printf '%s\n%s\n' "$required_glibc" "$glibc_floor" | sort -V | tail -1 || true)" != "$glibc_floor" ]]; then
    die "o binário exige glibc $required_glibc, acima da $glibc_floor do manifesto — compile numa distribuição mais antiga"
  fi

  local target_dir="$DEV_ROOT/runtimes/php"
  local filename="php-$version-linux-x86_64.tar.xz"
  local target_archive="$target_dir/$filename"

  mkdir -p "$target_dir"
  info "empacotando runtime em $target_archive"

  local tmp_pack
  tmp_pack="$(mktemp -d)"

  mkdir -p "$tmp_pack/bin" "$tmp_pack/sbin"
  if [[ -f "$src_dir/bin/php" ]]; then
    cp -p "$src_dir/bin/php" "$tmp_pack/bin/php"
  elif [[ -f "$src_dir/php" ]]; then
    cp -p "$src_dir/php" "$tmp_pack/bin/php"
  fi

  if [[ -f "$src_dir/bin/php-fpm" ]]; then
    cp -p "$src_dir/bin/php-fpm" "$tmp_pack/sbin/php-fpm"
  elif [[ -f "$src_dir/sbin/php-fpm" ]]; then
    cp -p "$src_dir/sbin/php-fpm" "$tmp_pack/sbin/php-fpm"
  fi

  if [[ ! -x "$tmp_pack/bin/php" || ! -x "$tmp_pack/sbin/php-fpm" ]]; then
    rm -rf "$tmp_pack"
    die "binários do PHP ou PHP-FPM não encontrados em $src_dir para empacotamento"
  fi

  tar -cJf "$target_archive" -C "$tmp_pack" bin sbin
  rm -rf "$tmp_pack"

  local sha256
  sha256="$(sha256sum "$target_archive" | awk '{print $1}' || true)"
  [[ -n "$sha256" ]] || die "falha ao calcular sha256 de $target_archive"

  update_manifest "$version" "php/$filename" "$sha256"
  ok "runtime salvo em runtimes/php/$filename (sha256: ${sha256:0:16}...)"
}

filter_spc_extensions() {
  local raw="${1:-}"
  local tokens
  tokens="$(echo "$raw" | tr ',' ' ')"
  local filtered=()
  local item
  for item in $tokens; do
    [[ -n "$item" ]] || continue
    case "$item" in
      core|standard|date|lexbor|random|uri)
        continue
        ;;
      *)
        filtered+=("$item")
        ;;
    esac
  done
  local IFS=","
  printf '%s\n' "${filtered[*]}"
}

build_php_runtime() {
  local requested="${1:-$PHP_DEFAULT_SERIES}"
  local dry_run="${2:-0}"
  local force="${3:-${DEV_FORCE:-0}}"

  local version
  version="$(resolve_php_version "$requested")"
  local series="${version%.*}"

  step "COMPILAÇÃO DO PHP $version ($series)"
  info "série alvo: $series (versão resolvida: $version)"
  info "extensões incluídas: $PHP_STANDARD_EXTENSIONS"

  if (( dry_run )); then
    ok "modo simulação (--plan):"
    hint "alvo: runtimes/php/php-$version-linux-x86_64.tar.xz"
    hint "compilador: static-php-cli com fonte oficial do PHP $version"
    hint "extensões prometidas: 47 (sem sqlite)"
    return 0
  fi

  if (( ! force )) && ! check_build_deps; then
    die "instale as dependências de compilação acima antes de prosseguir"
  fi

  local spc
  spc="$(spc_binary)" || die "não foi possível obter o utilitário static-php-cli"

  mkdir -p "$BUILD_DIR"
  local work_dir="$BUILD_DIR/php-$version"
  mkdir -p "$work_dir"

  local exts_comma
  exts_comma="$(filter_spc_extensions "$PHP_STANDARD_EXTENSIONS")"

  local prev_dir="$PWD"
  cd "$work_dir"

  export SPC_LIBC="glibc"

  info "provisionando ferramentas internas do static-php-cli (pkg-config)..."
  "$spc" install-pkg pkg-config >"$work_dir/pkg-config.log" 2>&1 || true

  info "baixando código-fonte oficial do PHP $version e dependências..."
  "$spc" download --with-php="$version" --for-extensions="$exts_comma" --prefer-pre-built >"$work_dir/download.log" 2>&1 || {
    "$spc" download --with-php="$version" php-src,openssl,curl,libxml2,zlib,libzip,bzip2,icu,oniguruma,libsodium,libpng,libjpeg,freetype >>"$work_dir/download.log" 2>&1 || true
  }

  local build_out="$work_dir/buildroot"
  rm -f "$build_out/bin/php" "$build_out/bin/php-fpm" "$build_out/sbin/php-fpm"

  info "iniciando compilação estática com glibc (isso pode levar alguns minutos)..."
  if ! "$spc" build --build-cli --build-fpm "$exts_comma" >"$work_dir/build.log" 2>&1; then
    die "a compilação do PHP $version falhou — consulte o log em $work_dir/build.log"
  fi

  cd "$prev_dir"

  if [[ -x "$build_out/bin/php" && (-x "$build_out/bin/php-fpm" || -x "$build_out/sbin/php-fpm") ]]; then
    package_php_runtime "$version" "$build_out"
    return 0
  fi

  die "a compilação do PHP $version não produziu os binários esperados em $build_out"
}

# Baixa uma fonte para o cache e confere o sha256 antes de devolver o caminho.
#   fetch_source <url> <sha256>
fetch_source() {
  local url="$1" sha="$2" cache="${DEV_CACHE:-$HOME/.cache/dev}/sources" file
  file="$cache/${url##*/}"
  mkdir -p "$cache"
  if [[ ! -f "$file" ]] || ! printf '%s  %s\n' "$sha" "$file" | sha256sum -c --status; then
    info "baixando ${url##*/}" >&2
    curl -fsSL --retry 3 -o "$file.part" "$url" || { rm -f "$file.part"; die "não consegui baixar $url"; }
    mv -f "$file.part" "$file"
  fi
  printf '%s  %s\n' "$sha" "$file" | sha256sum -c --status \
    || { rm -f "$file"; die "o sha256 de ${url##*/} não confere com o fixado no script"; }
  printf '%s\n' "$file"
}

update_nginx_manifest() {
  local version="$1" file="$2" sha256="$3"
  local manifest="$DEV_ROOT/runtimes/manifest.sh" shafile="$DEV_ROOT/runtimes/SHA256SUMS" tmp_sha
  tmp_sha="$(mktemp)"
  grep -v ' nginx/' "$shafile" > "$tmp_sha" 2>/dev/null || true
  printf '%s  %s\n' "$sha256" "$file" >> "$tmp_sha"
  sort -u "$tmp_sha" > "$shafile"
  rm -f "$tmp_sha"
  sed -i "s|^NGINX_RUNTIME_VERSION=.*|NGINX_RUNTIME_VERSION=\"$version\"|" "$manifest"
  sed -i "s|^NGINX_RUNTIME_FILE=.*|NGINX_RUNTIME_FILE=\"$file\"|" "$manifest"
  sed -i "s|^NGINX_RUNTIME_SHA256=.*|NGINX_RUNTIME_SHA256=\"$sha256\"|" "$manifest"
  ok "manifesto e SHA256SUMS atualizados para nginx $version"
}

# nginx estático em tudo, inclusive na glibc: OpenSSL, PCRE2 e zlib entram
# compilados junto. O tarball leva sbin/nginx, o conf/ da distribuição (menos o
# nginx.conf, que quem gera é o dev) e o logs/ vazio — veja runtimes/README.md.
build_nginx_runtime() {
  local dry_run="${1:-0}" force="${2:-0}" version="$NGINX_SOURCE_VERSION"
  step "COMPILAÇÃO DO NGINX $version"
  info "OpenSSL $NGINX_OPENSSL_VERSION, PCRE2 $NGINX_PCRE2_VERSION e zlib $NGINX_ZLIB_VERSION, estáticos"
  if (( dry_run )); then
    ok "modo simulação (--plan):"
    hint "alvo: runtimes/nginx/nginx-$version-linux-x86_64.tar.xz"
    return 0
  fi
  if (( ! force )) && ! check_build_deps; then
    die "instale as dependências de compilação acima antes de prosseguir"
  fi

  local work="$BUILD_DIR/nginx-$version" src tarball
  rm -rf "$work"
  mkdir -p "$work/src"
  for tarball in \
      "$(fetch_source "https://nginx.org/download/nginx-$version.tar.gz" "$NGINX_SOURCE_SHA256")" \
      "$(fetch_source "https://github.com/openssl/openssl/releases/download/openssl-$NGINX_OPENSSL_VERSION/openssl-$NGINX_OPENSSL_VERSION.tar.gz" "$NGINX_OPENSSL_SHA256")" \
      "$(fetch_source "https://github.com/PCRE2Project/pcre2/releases/download/pcre2-$NGINX_PCRE2_VERSION/pcre2-$NGINX_PCRE2_VERSION.tar.gz" "$NGINX_PCRE2_SHA256")" \
      "$(fetch_source "https://zlib.net/zlib-$NGINX_ZLIB_VERSION.tar.gz" "$NGINX_ZLIB_SHA256")"; do
    tar --no-same-owner -xzf "$tarball" -C "$work/src" || die "não consegui extrair ${tarball##*/}"
  done
  src="$work/src/nginx-$version"

  info "compilando (isso leva alguns minutos)..."
  if ! ( cd "$src" && ./configure \
        --prefix=/usr/local/nginx \
        --with-cc-opt='-static -O2' --with-ld-opt=-static \
        --with-http_ssl_module --with-http_v2_module --with-http_realip_module \
        --with-http_gzip_static_module --with-http_stub_status_module \
        --without-http_uwsgi_module --without-http_scgi_module \
        --without-mail_pop3_module --without-mail_imap_module --without-mail_smtp_module \
        --with-openssl="$work/src/openssl-$NGINX_OPENSSL_VERSION" \
        --with-pcre="$work/src/pcre2-$NGINX_PCRE2_VERSION" --with-pcre-jit \
        --with-zlib="$work/src/zlib-$NGINX_ZLIB_VERSION" \
      && make -j "$(nproc)" ) >"$work/build.log" 2>&1; then
    die "a compilação do nginx $version falhou — consulte o log em $work/build.log"
  fi

  local bin="$src/objs/nginx" detected
  detected="$("$bin" -v 2>&1 | sed -n 's|.*nginx/||p' || true)"
  [[ "$detected" == "$version" ]] \
    || die "o binário compilado informa nginx ${detected:-desconhecido}, mas o alvo é $version — nada foi empacotado"
  if ldd "$bin" >/dev/null 2>&1; then
    die "o nginx compilado não saiu estático — nada foi empacotado"
  fi

  local pack="$work/pack" target_dir="$DEV_ROOT/runtimes/nginx"
  local filename="nginx-$version-linux-x86_64.tar.xz"
  mkdir -p "$pack/sbin" "$pack/conf" "$pack/logs" "$target_dir"
  cp -p "$bin" "$pack/sbin/nginx"
  strip "$pack/sbin/nginx" 2>/dev/null || true
  cp -p "$src"/conf/* "$pack/conf/"
  rm -f "$pack/conf/nginx.conf"
  tar -cJf "$target_dir/$filename" -C "$pack" sbin conf logs

  local sha256
  sha256="$(sha256sum "$target_dir/$filename" | awk '{print $1}' || true)"
  [[ -n "$sha256" ]] || die "falha ao calcular sha256 de $filename"
  update_nginx_manifest "$version" "nginx/$filename" "$sha256"
  ok "runtime salvo em runtimes/nginx/$filename (sha256: ${sha256:0:16}...)"
}

cmd_main() {
  local cmd="${1:-}"
  local dry_run=0
  local force=0
  local version=""

  if [[ $# -eq 0 ]]; then
    usage
    return 0
  fi

  shift || true
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --plan|--dry-run) dry_run=1 ;;
      --force)          force=1 ;;
      -h|--help)        usage; return 0 ;;
      *)
        if [[ -z "$version" ]]; then
          version="$1"
        fi
        ;;
    esac
    shift
  done

  case "$cmd" in
    php)
      build_php_runtime "${version:-$PHP_DEFAULT_SERIES}" "$dry_run" "$force"
      ;;
    check-deps)
      check_build_deps
      ;;
    nginx)
      build_nginx_runtime "$dry_run" "$force"
      ;;
    all)
      build_php_runtime "${version:-$PHP_DEFAULT_SERIES}" "$dry_run" "$force"
      build_nginx_runtime "$dry_run" "$force"
      ;;
    -h|--help)
      usage
      ;;
    *)
      bad "comando desconhecido: $cmd"
      usage
      return 1
      ;;
  esac
}

# Se executado diretamente como script
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  cmd_main "${@:-}"
fi
