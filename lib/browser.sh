#!/usr/bin/env bash
# Navegador gerenciado pelo dev: Chrome for Testing e chromedriver. Atende as
# suítes de teste de navegador (Behat, Dusk).
#
# Tudo é opcional e fica em ~/.dev/runtime; nada vai para o projeto.

# shellcheck source=lib/project.sh
source "$DEV_ROOT/lib/project.sh"

# Bibliotecas que o Chrome pede (lista do deb.deps do próprio Chrome for Testing,
# sem as que o core já instala).
BROWSER_APT_DEPS=(
  fonts-liberation libasound2 libatk-bridge2.0-0 libatk1.0-0 libatspi2.0-0
  libcairo2 libcups2 libdbus-1-3 libgbm1 libglib2.0-0 libgtk-3-0 libnspr4
  libnss3 libpango-1.0-0 libxcomposite1 libxdamage1 libxkbcommon0 libxrandr2
)

cmd_browser() {
  local subcmd="${1:-status}"; shift || true
  case "$subcmd" in
    status)     browser_status ;;
    install)    browser_install_all ;;
    remove|rm)  browser_remove ;;
    *)          die "uso: ${DEV_COMMAND:-$DEV browser} [status|install|remove]" ;;
  esac
}

browser_prefix()        { printf '%s\n' "$DEV_RUNTIME/chrome/$CHROME_VERSION"; }
chrome_bin()            { printf '%s\n' "$(browser_prefix)/chrome-linux64/chrome"; }
chromedriver_bin()      { printf '%s\n' "$(browser_prefix)/chromedriver-linux64/chromedriver"; }

browser_installed() { [[ -x "$(chrome_bin)" && -x "$(chromedriver_bin)" ]]; }

# O sandbox do Chrome depende de namespaces de usuário. Onde o sistema os
# bloqueia, BROWSER_NO_SANDBOX=1 em ~/.dev/config desliga o sandbox.
browser_no_sandbox() { [[ "$(config_get BROWSER_NO_SANDBOX)" == "1" ]]; }

# Argumentos do Chrome nos testes, um por linha.
chrome_test_args() {
  printf '%s\n' --headless=new --disable-gpu --window-size=1366,900 --disable-dev-shm-usage
  browser_no_sandbox && printf '%s\n' --no-sandbox
  return 0
}

# ------------------------------------------------------------------ instalação
# Pacotes do apt que o Chrome pede e faltam. No Ubuntu 24.04 em diante várias
# bibliotecas ganharam o sufixo t64; qualquer uma das duas serve.
browser_apt_missing() {
  local package
  for package in "${BROWSER_APT_DEPS[@]}"; do
    dpkg -s "$package" >/dev/null 2>&1 && continue
    dpkg -s "${package}t64" >/dev/null 2>&1 && continue
    if apt-cache show "${package}t64" >/dev/null 2>&1; then
      printf '%s\n' "${package}t64"
    else
      printf '%s\n' "$package"
    fi
  done
}

browser_install_deps() {
  local missing=()
  mapfile -t missing < <(browser_apt_missing)
  if [[ ${#missing[@]} -eq 0 || -z "${missing[0]:-}" ]]; then
    ok "bibliotecas do navegador  já instaladas"
    return 0
  fi
  warn "o Chrome precisa de ${#missing[@]} pacote(s) do sistema"
  hint "sudo apt install ${missing[*]}"
  if ! confirm "instalar no sistema?" s; then
    warn "sem esses pacotes o Chrome não abre"
    return 1
  fi
  sudo apt-get update && sudo apt-get install -y "${missing[@]}"
}

install_browser() {
  if browser_installed; then
    ok "Chrome for Testing $CHROME_VERSION  já instalado"
    return 0
  fi
  require_command unzip
  local prefix component zip sha
  prefix="$(browser_prefix)"
  mkdir -p "$prefix"
  for component in chrome chromedriver; do
    sha="CHROME_SHA256"
    [[ "$component" == chromedriver ]] && sha="CHROMEDRIVER_SHA256"
    zip="$(download "$(url_for "$component")" "$(cache_name "$component")" "${!sha}")"
    if ! unzip -q -o "$zip" -d "$prefix"; then
      rm -rf "$prefix"
      die "não consegui extrair $component"
    fi
  done
  ok "Chrome for Testing $CHROME_VERSION  com chromedriver"
}

# Garante o navegador antes de uma suíte de teste; pergunta antes de baixar.
ensure_browser() {
  browser_installed && return 0
  info "esta suíte usa o navegador do dev (Chrome for Testing $CHROME_VERSION, ~200 MB)"
  confirm "baixar e instalar agora?" s \
    || die "sem navegador não dá para rodar — instale com: $DEV browser install"
  install_browser
  browser_install_deps || die "faltam bibliotecas do sistema para o Chrome"
}

browser_install_all() {
  ensure_tree
  step "NAVEGADOR DO DEV"
  install_browser
  browser_install_deps || true
  blank
  hint "suítes de navegador: $DEV test"
  blank
}

browser_remove() {
  step "REMOVENDO O NAVEGADOR DO DEV"
  stop_chromedriver
  rm -rf "$DEV_RUNTIME/chrome" "$DEV_CACHE/browser"
  ok "Chrome for Testing removido"
  blank
}

browser_status() {
  step "NAVEGADOR DO DEV"
  local mark
  if browser_installed; then mark="${C_GREEN}✔${C_RESET}"; else mark="${C_DIM}○${C_RESET}"; fi
  printf '  %b  %-16s %s\n' "$mark" "Chrome" "for Testing $CHROME_VERSION"
  printf '  %b  %-16s %s\n' "$mark" "chromedriver" "porta $CHROMEDRIVER_PORT, só durante os testes"
  blank
  if ! browser_installed; then
    hint "instale com: $DEV browser install"
  else
    local missing=()
    mapfile -t missing < <(browser_apt_missing)
    if [[ ${#missing[@]} -gt 0 && -n "${missing[0]:-}" ]]; then
      warn "faltam bibliotecas do sistema: ${missing[*]}"
      hint "$DEV browser install   oferece instalar"
    fi
  fi
  blank
}

# ---------------------------------------------------------------- chromedriver
chromedriver_pid_file() { printf '%s\n' "$DEV_RUN/chromedriver.pid"; }

chromedriver_url() { printf 'http://127.0.0.1:%s\n' "$CHROMEDRIVER_PORT"; }

chromedriver_running() {
  local pid
  pid="$(cat "$(chromedriver_pid_file)" 2>/dev/null || true)"
  [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null
}

start_chromedriver() {
  chromedriver_running && return 0
  browser_installed || die "o navegador não está instalado — rode: $DEV browser install"
  mkdir -p "$DEV_RUN" "$DEV_LOG"
  nohup "$(chromedriver_bin)" --port="$CHROMEDRIVER_PORT" \
    >"$DEV_LOG/chromedriver.log" 2>&1 &
  echo $! > "$(chromedriver_pid_file)"
  local i=0
  while (( i < 100 )); do
    curl -fs --max-time 1 "$(chromedriver_url)/status" >/dev/null 2>&1 && return 0
    chromedriver_running || break
    sleep 0.1
    i=$(( i + 1 ))
  done
  stop_chromedriver
  die "o chromedriver não subiu na porta $CHROMEDRIVER_PORT — veja $DEV_LOG/chromedriver.log"
}

stop_chromedriver() {
  local file pid
  file="$(chromedriver_pid_file)"
  pid="$(cat "$file" 2>/dev/null || true)"
  [[ -n "$pid" ]] && kill "$pid" 2>/dev/null || true
  rm -f "$file"
}
