#!/usr/bin/env bash
# Diagnóstico de integridade do ambiente e serviços.

present() {
  local label="$1" file="$2" version="${3:-}"
  if [[ -n "$file" && -f "$file" ]]; then
    ok "$(printf '%-10s %s' "$label" "${version:+$version }presente")"
  else
    warn "$(printf '%-10s %s' "$label" "ausente")"
    problems=$(( problems + 1 ))
  fi
}

# A versão mais nova de um runtime instalado na máquina, opcionalmente só de uma
# série (8.4, 1.30). Vazia quando não há nenhuma.
runtime_installed_any() {
  local comp="$1" series="${2:-}" dir version
  for dir in "$DEV_RUNTIME/$comp"/*/; do
    [[ -f "$dir/.installed" ]] || continue
    version="$(basename "$dir")"
    [[ -z "$series" || "$version" == "$series".* ]] || continue
    printf '%s\n' "$version"
  done | sort -V | tail -1 || true
}

# Uma versão antiga continua servindo os sites até o dev install trazer a
# fixada; o doctor diz qual está e qual o dev fixa, em vez de "não instalado".
runtime_line() {
  local comp="$1" label="$2" series="${3:-}" pinned current
  pinned="$(runtime_version "$comp" "$series")"
  if runtime_installed "$comp" "$series"; then
    ok "$(printf '%-10s %s' "$label" "$pinned (instalado)")"
    return 0
  fi
  [[ "$comp" == php ]] && series="${pinned%.*}"
  current="$(runtime_installed_any "$comp" "$series")"
  if [[ -n "$current" ]]; then
    warn "$(printf '%-10s %s' "$label" "$current instalado; o dev fixa o $pinned")"
    hint "$DEV install   traz o $pinned (os sites seguem no $current até lá)"
  else
    warn "$(printf '%-10s %s' "$label" "não instalado")"
  fi
  problems=$(( problems + 1 ))
}

# Séries do PHP instaladas além da padrão (a 8.4 do Moodle, por exemplo).
runtime_extra_php_lines() {
  local default_series dir series seen=" "
  default_series="$(runtime_version php)"
  default_series="${default_series%.*}"
  for dir in "$DEV_RUNTIME/php"/*/; do
    [[ -f "$dir/.installed" ]] || continue
    series="$(basename "$dir")"
    series="${series%.*}"
    [[ "$series" == "$default_series" || "$seen" == *" $series "* ]] && continue
    seen+="$series "
    runtime_line php "PHP $series" "$series"
  done
  return 0
}

# Compilar PHP depende destas ferramentas mesmo antes do primeiro install. Com
# terminal, o doctor se oferece para instalá-las; sem terminal, só aponta a falta.
build_tools_line() {
  local missing=()
  mapfile -t missing < <(missing_build_deps || true)
  if [[ ${#missing[@]} -eq 0 || -z "${missing[0]:-}" ]]; then
    ok "$(printf '%-10s %s' "build-tools" "ferramentas de compilação presentes")"
  elif check_build_deps; then
    ok "$(printf '%-10s %s' "build-tools" "ferramentas de compilação instaladas")"
  else
    warn "$(printf '%-10s %s' "build-tools" "faltam ${#missing[@]} ferramenta(s) de compilação")"
    hint "$DEV doctor   num terminal, oferece a instalação"
    problems=$(( problems + 1 ))
  fi
}

# Num projeto com provedor de PR (dev.conf ou padrão da máquina), a ferramenta
# dele precisa estar instalada e com login antes do dev pr.
doctor_pr() {
  load_project || return 0
  # shellcheck source=lib/pr.sh
  source "$DEV_ROOT/lib/pr.sh"
  local provider problem
  provider="$(pr_conf GIT_PROVIDER)"
  [[ -n "$provider" ]] || return 0
  step "PULL REQUESTS"
  if problem="$(pr_tool_problem "$provider")"; then
    ok "$(printf '%-10s %s' "$provider" "pronto para o dev pr")"
    return 0
  fi
  warn "$(printf '%-10s %s' "$provider" "$problem")"
  return 1
}

cmd_doctor() {
  source "$DEV_ROOT/lib/config.sh"
  source "$DEV_ROOT/lib/services.sh"
  source "$DEV_ROOT/lib/runtime.sh"
  local problems=0 missing_command=0

  step "INSTALAÇÃO"
  if [[ -d "$DEV_RUNTIME" ]]; then
    ok "sandbox  $DEV_HOME  $(du -sh "$DEV_HOME" 2>/dev/null | cut -f1 || true)"
  else
    bad "nada instalado"; hint "$DEV install"
    build_tools_line
    return 1
  fi
  runtime_line php PHP
  runtime_extra_php_lines
  runtime_line nginx nginx
  if runtime_installed nginx; then
    local nginx_bin
    nginx_bin="$(nginx_prefix)/sbin/nginx"
    if (( HTTP_PORT < 1024 || HTTPS_PORT < 1024 )); then
      if has_net_bind_capability "$nginx_bin"; then
        ok "$(printf '%-10s %s' "portas" "permissão 80/443 ativa no nginx")"
      else
        warn "$(printf '%-10s %s' "portas" "nginx sem permissão para portas 80/443")"
        hint "$DEV fix   reaplica permissão no binário"
        hint "ou execute: sudo setcap 'cap_net_bind_service=+ep' $nginx_bin"
        problems=$(( problems + 1 ))
      fi
    fi
  fi
  present "MySQL"    "$(mysql_prefix)/bin/mysqld"            "$(config_get MYSQL_VERSION)"
  local mysql_cli_bin
  mysql_cli_bin="$(mysql_prefix)/bin/mysql"
  if [[ -f "$mysql_cli_bin" ]]; then
    sandbox_libs
    if "$mysql_cli_bin" --version >/dev/null 2>&1; then
      ok "$(printf '%-10s %s' "mysql-cli" "cliente operacional")"
    else
      warn "$(printf '%-10s %s' "mysql-cli" "cliente com bibliotecas ausentes")"
      hint "$DEV fix   repara links de compatibilidade em lib-compat"
      hint "ou instale: sudo apt install libncurses6"
      problems=$(( problems + 1 ))
    fi
  fi
  present "Node"     "$(node_bin 2>/dev/null || true)"       "$(config_get DEFAULT_NODE)"
  present "Mailpit"  "$DEV_RUNTIME/mailpit/bin/mailpit"     "$MAILPIT_VERSION"
  present "Adminer"  "$DEV_HOME/adminer/adminer.php"        "$ADMINER_VERSION"
  present "Composer" "$DEV_RUNTIME/composer/composer.phar"  "$COMPOSER_VERSION"

  build_tools_line

  if [[ "$DEV" == dev ]]; then
    ok "$(printf '%-10s %s' "comando" "dev no PATH")"
  else
    warn "$(printf '%-10s %s' "comando" "dev não está no PATH")"
    hint "$DEV install   põe o link de volta"
    missing_command=1
  fi

  step "SERVIÇOS"
  local services=(nginx mysql mailpit) php_runtime
  php_runtime="$(php_version "")"
  [[ -n "$php_runtime" ]] && services+=("php-fpm-$php_runtime")
  local service
  for service in "${services[@]}"; do
    if running "$service"; then ok "$service"
    else warn "$service parado"; problems=$(( problems + 1 )); fi
  done
  (( problems > 0 )) && hint "$DEV start"

  step "PORTAS"
  local port
  for port in "$HTTP_PORT" "$HTTPS_PORT" "$MYSQL_PORT" "$SMTP_PORT" "$MAILPIT_UI_PORT"; do
    if ! port_busy "$port"; then
      printf '  %s○%s  %-6s livre\n' "$C_DIM" "$C_RESET" "$port"
      continue
    fi
    port_owner "$port"
    case "$OWNER_CLASS" in
      own)
        ok "$(printf '%-6s %s' "$port" "${OWNER_SERVICE:-$OWNER_NAME}")" ;;
      stack)
        warn "$(printf '%-6s %s' "$port" "outra pilha ocupa a porta — $DEV start -f assume")" ;;
      *)
        bad "$(printf '%-6s %s' "$port" "ocupada por $(owner_description)")"
        [[ -n "$OWNER_REMEDY" ]] && hint "$OWNER_REMEDY"
        hint "$DEV fix   recupera o que for do dev"
        problems=$(( problems + 1 )) ;;
    esac
  done

  step "CERTIFICADO"
  if [[ -f "$LEAF_CRT" ]]; then
    local expires days
    expires="$(openssl x509 -in "$LEAF_CRT" -noout -enddate 2>/dev/null | cut -d= -f2 || true)"
    days=0
    [[ -n "$expires" ]] && days=$(( ( $(date -d "$expires" +%s) - $(date +%s) ) / 86400 ))
    if [[ -z "$expires" ]]; then
      warn "não consegui ler a validade"; hint "$DEV install"
    elif (( days < 0 )); then
      bad "vencido há $(( -days )) dias"; hint "$DEV start  reemite"
      problems=$(( problems + 1 ))
    else
      ok "certificado válido por mais $days dias"
    fi
  else
    warn "certificado de site ausente"; hint "$DEV install"
    problems=$(( problems + 1 ))
  fi

  doctor_pr || problems=$(( problems + 1 ))

  # O diagnóstico do Claude Code é à parte: consulta o claude e não o ambiente.
  if has claude; then
    blank
    hint "ferramentas de IA do Claude Code: $DEV claude status (diz o próximo passo)"
  fi

  blank
  problems=$(( problems + missing_command ))
  if (( problems == 0 )); then
    ok "tudo saudável"
  else
    warn "$problems problema(s) apontado(s)"
  fi
  blank
}
