#!/usr/bin/env bash
# dev gate: o portão de qualidade de cada nível do trabalho numa feature.
#
#   task     lint dos arquivos ainda fora de um commit e testes unitários
#            (filtrados com --filter)
#   phase    lint do que mudou no ramo e a suíte unitária inteira
#   feature  lint do que mudou no ramo, a suíte unitária inteira e o e2e
#            completo; o e2e só roda com o resto verde
#
# Além das funções do dev test e do dev lint, a receita diz o tipo de cada
# suíte e, se quiser, os argumentos que a restringem ao alvo:
#
#   recipe_test_kind <suíte>          "unit" ou "e2e"
#   recipe_gate_args <suíte> <alvo>   um argumento por linha; código 3 quando
#                                     não há testes dessa suíte no alvo
#
# A saída é curta: uma linha por passo e, na falha, só o fim do relatório.

# shellcheck source=lib/test.sh
source "$DEV_ROOT/lib/test.sh"
# shellcheck source=lib/lint.sh
source "$DEV_ROOT/lib/lint.sh"

GATE_LEVELS=(task phase feature)

gate_usage_line() {
  printf 'uso: %s <task|phase|feature> [alvo] [--filter <padrão>] [--base <ref>]\n' "${DEV_COMMAND:-$DEV gate}"
}

gate_usage() {
  cat <<TXT

  ${C_BOLD}dev gate${C_RESET}  ${C_DIM}portão de qualidade de uma tarefa, de uma fase ou da feature${C_RESET}

    gate task [alvo]      lint do que ainda não entrou num commit e testes unitários
    gate phase [alvo]     lint do que mudou no ramo e a suíte unitária inteira
    gate feature [alvo]   o mesmo da fase e o e2e completo, uma vez, na entrega
    --filter <padrão>     restringe os testes unitários da tarefa (PHPUnit e Pest)
    --base <ref>          o ramo de onde a feature saiu (padrão: o principal)

    O alvo é o diretório de um plugin ou tema; sem ele, o projeto inteiro.
    A saída completa de cada passo fica em ~/.dev/gate/<projeto>/.

TXT
}

# O tipo de uma suíte; sem a declaração da receita, pelo nome.
gate_kind() {
  if declare -F recipe_test_kind >/dev/null; then
    recipe_test_kind "$1"
    return 0
  fi
  case "$1" in
    behat|e2e|browser|dusk|playwright) printf 'e2e\n' ;;
    *)                                 printf 'unit\n' ;;
  esac
}

gate_suites_of() {
  local kind="$1" line name
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    name="${line%%|*}"
    [[ "$(gate_kind "$name")" == "$kind" ]] && printf '%s\n' "$name"
  done < <(test_suites)
  return 0
}

# Prepara e roda uma suíte num subshell: a receita pode mudar de diretório e
# registrar encerramentos (chromedriver, usuário do e2e), que rodam no fim dele.
gate_suite_exec() {
  local suite="$1"; shift
  (
    trap 'test_cleanup' EXIT
    if ! test_hook test_ready "$suite" >/dev/null 2>&1; then
      printf '→ preparando %s (primeira vez)\n' "$suite"
      test_hook test_init "$suite" || { printf 'a preparação de %s falhou\n' "$suite"; exit 1; }
    fi
    test_hook test_run "$suite" "$@"
  )
}

# Roda uma suíte no alvo. 0 passou, 1 falhou, 3 sem testes no alvo.
#   gate_suite <unit|e2e> <suíte> <alvo> [argumentos extras…]
gate_suite() {
  local kind="$1" suite="$2" target="$3" args=() err rc=0
  shift 3
  err="$(mktemp -p "${DEV_TMP:-/tmp}")"
  if declare -F recipe_gate_args >/dev/null; then
    mapfile -t args < <({ recipe_gate_args "$suite" "$target" && printf 'rc=0\n'; } 2>"$err" || printf 'rc=%s\n' "$?")
    rc="${args[-1]#rc=}"
    unset 'args[-1]'
  elif [[ "$target" != "$PROJECT_DIR" ]]; then
    args=("$target")
  fi
  if (( rc == 3 )); then
    local where="${target#"$PROJECT_DIR"}"
    where="${where#/}"
    if [[ -n "$where" ]]; then
      info "$kind $suite: nenhum teste em $where"
    else
      info "$kind $suite: nenhum teste no projeto"
    fi
    rm -f "$err"
    return 3
  fi
  if (( rc != 0 )); then
    bad "$kind $suite: $(cat "$err")"
    rm -f "$err"
    return 1
  fi
  rm -f "$err"
  GATE_EXPECT_TESTS=1 gate_quiet "$kind $suite" "$kind-$suite" gate_suite_exec "$suite" "${args[@]}" "$@"
}

cmd_gate() {
  local level="${1:-}" target="" filter="" base=""
  case "$level" in
    -h|--help|help|"") gate_usage; return 0 ;;
  esac
  [[ " ${GATE_LEVELS[*]} " == *" $level "* ]] || die "nível desconhecido: $level ($(gate_usage_line))"
  shift
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --filter)   filter="${2:-}"; [[ -n "$filter" ]] || die "$(gate_usage_line)"; shift ;;
      --filter=*) filter="${1#--filter=}" ;;
      --base)     base="${2:-}"; [[ -n "$base" ]] || die "$(gate_usage_line)"; shift ;;
      --base=*)   base="${1#--base=}" ;;
      -*)         die "opção desconhecida: $1 ($(gate_usage_line))" ;;
      *)          [[ -z "$target" ]] || die "$(gate_usage_line)"; target="$1" ;;
    esac
    shift
  done
  [[ -z "$filter" || "$level" == task ]] || die "--filter vale só no gate task: a fase e a feature rodam a suíte inteira"

  GATE_CALLER_DIR="$PWD"
  TEST_CALLER_DIR="$PWD"
  require_project
  [[ -n "$PROJECT_APP" ]] && load_recipe "$PROJECT_APP"
  gate_require_recipe recipe_lint_tools
  gate_require_recipe recipe_test_kind
  test_environment
  target="$(gate_resolve_target "$target")"

  step "GATE $level  $PROJECT_NAME"
  local failed=() suite found=0 rc

  # Lint: na tarefa, o que ainda não entrou num commit; na fase e na feature,
  # tudo o que mudou desde que o ramo saiu do principal.
  if [[ "$level" == task ]]; then
    lint_run "$target" changed || failed+=(lint)
  elif ! gate_git; then
    lint_run "$target" all || failed+=(lint)
  else
    [[ -n "$base" ]] || base="$(gate_base_branch || true)"
    if [[ -n "$base" ]]; then
      lint_run "$target" since "$base" || failed+=(lint)
    else
      info "lint: sem ramo principal para comparar; checando o alvo inteiro"
      lint_run "$target" all || failed+=(lint)
    fi
  fi

  while IFS= read -r suite; do
    [[ -n "$suite" ]] || continue
    found=1
    rc=0
    if [[ -n "$filter" ]]; then
      gate_suite unit "$suite" "$target" "--filter=$filter" || rc=$?
    else
      gate_suite unit "$suite" "$target" || rc=$?
    fi
    (( rc == 0 || rc == 3 )) || failed+=("unit $suite")
  done < <(gate_suites_of unit)
  (( found )) || warn "unit: ${PROJECT_APP:-este projeto} não declara suíte unitária"

  if [[ "$level" == feature ]]; then
    if (( ${#failed[@]} > 0 )); then
      info "e2e: não roda enquanto o lint ou os testes unitários falham"
    else
      found=0
      while IFS= read -r suite; do
        [[ -n "$suite" ]] || continue
        found=1
        rc=0
        gate_suite e2e "$suite" "$target" || rc=$?
        (( rc == 0 || rc == 3 )) || failed+=("e2e $suite")
      done < <(gate_suites_of e2e)
      (( found )) || warn "e2e: ${PROJECT_APP:-este projeto} não declara suíte e2e"
    fi
  fi

  blank
  if (( ${#failed[@]} > 0 )); then
    local list
    list="$(printf '%s, ' "${failed[@]}")"
    bad "gate $level falhou: ${list%, }"
    blank
    return 1
  fi
  ok "gate $level passou"
  blank
}
