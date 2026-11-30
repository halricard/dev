#!/usr/bin/env bats
# Testes do dev lint e do dev gate: os linters da receita e o portão de
# qualidade de cada nível (task, phase, feature), com saída curta.

load helper

setup() {
  export HOME="$BATS_TEST_TMPDIR/home"
  export DEV_HOME="$BATS_TEST_TMPDIR/sandbox"
  export DEV_CACHE="$BATS_TEST_TMPDIR/cache"
  export NO_COLOR=1
  unset DEV_YES FAKE_UNIT_FAIL FAKE_UNIT_EMPTY FAKE_LINT_RC FAKE_NO_LINT FAKE_NO_E2E
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  TEST_PROJECT="$BATS_TEST_TMPDIR/project"
  mkdir -p "$HOME" "$DEV_HOME/etc" "$TEST_PROJECT"
  STUBS_BIN="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$STUBS_BIN"
  export PATH="$STUBS_BIN:$PATH"

  local php_dir="$DEV_HOME/runtime/php/8.5.11"
  mkdir -p "$php_dir/bin" "$php_dir/sbin"
  printf '#!/bin/sh\necho "PHP mock $*"\n' > "$php_dir/bin/php"
  chmod +x "$php_dir/bin/php"
  source "$ROOT/lib/common.sh"
  config_set DEFAULT_PHP "8.5.11"
  fake_app
  project_conf APP=fakeapp PHP=8.5.11
}

# Um plugin de mentira com uma suíte unitária, uma e2e e um linter.
fake_app() {
  local dir="$DEV_HOME/plugins/installed/fakeapp"
  mkdir -p "$dir"
  cat > "$dir/recipe.sh" <<'RECIPE'
recipe_title() { printf 'Fake\n'; }
recipe_test_suites() { printf '%s\n' "unit|unitários de mentira" "e2e|e2e de mentira"; }
recipe_test_ready() { return 0; }
recipe_test_init() { :; }
recipe_test_kind() { if [[ "$1" == e2e ]]; then echo e2e; else echo unit; fi; }
recipe_gate_args() { [[ "$1" == e2e && -n "${FAKE_NO_E2E:-}" ]] && return 3; return 0; }
recipe_test_run() {
  printf 'run %s\n' "$*" >> "$PROJECT_DIR/.calls"
  case "$1" in
    unit)
      if [[ -n "${FAKE_UNIT_EMPTY:-}" ]]; then
        printf 'PHPUnit 11.5.56 by Sebastian Bergmann and contributors.\n\nNo tests executed!\n'
        return 0
      fi
      if [[ -n "${FAKE_UNIT_FAIL:-}" ]]; then
        for i in $(seq 1 60); do echo "linha de ruído $i"; done
        echo "FAILURES!"
        echo "Tests: 3, Assertions: 5, Failures: 1."
        return 1
      fi
      echo "OK (3 tests, 5 assertions)" ;;
    e2e) echo "  2 passed (1.2s)" ;;
  esac
}
recipe_lint_tools() { [[ -n "${FAKE_NO_LINT:-}" ]] || echo fakelint; }
recipe_lint() { printf 'lint%s %s\n' "${LINT_FIX:+ fix}" "$*" >> "$PROJECT_DIR/.calls"; return "${FAKE_LINT_RC:-0}"; }
recipe_lint_hint() { echo "instale o fakelint"; }
RECIPE
}

calls() { cat "$TEST_PROJECT/.calls" 2>/dev/null || true; }

# Um repositório com main e um ramo de feature que mudou a.php e b.php; c.php
# ainda não entrou num commit.
feature_repo() {
  cd "$TEST_PROJECT"
  printf '.calls\n' > .gitignore
  git init -q -b main
  echo '<?php' > base.php
  git add -A && git commit -q -m base
  git checkout -q -b feature
  echo '<?php' > a.php; echo '<?php' > b.php; echo 'texto' > notes.md
  git add -A && git commit -q -m feature
  echo '<?php' > c.php
}

@test "dev gate sem nível mostra o uso sem exigir projeto" {
  cd "$BATS_TEST_TMPDIR"
  run dev_cmd gate
  [ "$status" -eq 0 ]
  [[ "$output" == *"gate feature"* ]]
}

@test "dev gate recusa nível desconhecido e --filter fora da tarefa" {
  cd "$TEST_PROJECT"
  run dev_cmd gate tudo
  [ "$status" -ne 0 ]
  [[ "$output" == *"nível desconhecido: tudo"* ]]
  run dev_cmd gate phase --filter=Foo
  [ "$status" -ne 0 ]
  [[ "$output" == *"--filter vale só no gate task"* ]]
}

@test "gate task checa só o que não entrou num commit e roda os unitários filtrados" {
  feature_repo
  run dev_cmd gate task --filter UserTest
  [ "$status" -eq 0 ]
  [[ "$output" == *"lint fakelint  (1 arquivo(s) alterado(s))"* ]]
  [[ "$output" == *"unit unit  OK (3 tests, 5 assertions)"* ]]
  [[ "$output" == *"gate task passou"* ]]
  [[ "$(calls)" == *"lint fakelint $TEST_PROJECT c.php"* ]]
  [[ "$(calls)" == *"run unit --filter=UserTest"* ]]
  [[ "$(calls)" != *"run e2e"* ]]
}

@test "gate phase checa o que mudou no ramo e roda a suíte unitária inteira, sem e2e" {
  feature_repo
  run dev_cmd gate phase
  [ "$status" -eq 0 ]
  [[ "$output" == *"3 arquivo(s) desde main"* ]]
  [[ "$(calls)" == *"lint fakelint $TEST_PROJECT a.php b.php c.php"* ]]
  [[ "$(calls)" != *"base.php"* && "$(calls)" != *"notes.md"* ]]
  grep -qx 'run unit' "$TEST_PROJECT/.calls"
  [[ "$(calls)" != *"run e2e"* ]]
}

@test "gate feature roda o e2e completo depois do lint e dos unitários" {
  feature_repo
  run dev_cmd gate feature
  [ "$status" -eq 0 ]
  [[ "$output" == *"unit unit"*"e2e e2e  2 passed (1.2s)"*"gate feature passou"* ]]
  [ "$(grep -c '^run ' "$TEST_PROJECT/.calls")" -eq 2 ]
}

@test "gate feature não roda o e2e com unitários falhando e mostra só o fim do relatório" {
  feature_repo
  FAKE_UNIT_FAIL=1 run dev_cmd gate feature
  [ "$status" -ne 0 ]
  [[ "$output" == *"unit unit falhou (código 1)  Tests: 3, Assertions: 5, Failures: 1."* ]]
  [[ "$output" == *"linha de ruído 60"* ]]
  [[ "$output" != *"linha de ruído 1"$'\n'* ]]
  [[ "$output" == *"saída completa em"*"gate/test-site/unit-unit.log"* ]]
  [[ "$output" == *"e2e: não roda enquanto"* ]]
  [[ "$output" == *"gate feature falhou: unit unit"* ]]
  [[ "$(calls)" != *"run e2e"* ]]
  grep -q 'linha de ruído 1$' "$DEV_HOME/gate/test-site/unit-unit.log"
}

@test "gate reúne as falhas de lint e de unitários numa linha" {
  feature_repo
  FAKE_LINT_RC=1 FAKE_UNIT_FAIL=1 run dev_cmd gate task
  [ "$status" -ne 0 ]
  [[ "$output" == *"gate task falhou: lint, unit unit"* ]]
}

@test "gate sem linter configurado avisa e segue" {
  feature_repo
  FAKE_NO_LINT=1 run dev_cmd gate task
  [ "$status" -eq 0 ]
  [[ "$output" == *"nenhum linter configurado"*"instale o fakelint"* ]]
  [[ "$output" == *"gate task passou"* ]]
}

@test "gate reprova a suíte que sai com sucesso sem executar teste" {
  feature_repo
  FAKE_UNIT_EMPTY=1 run dev_cmd gate task
  [ "$status" -ne 0 ]
  [[ "$output" == *"unit unit: nenhum teste executado"* ]]
  [[ "$output" == *"gate task falhou: unit unit"* ]]
}

@test "gate sem testes e2e no alvo informa e passa" {
  feature_repo
  FAKE_NO_E2E=1 run dev_cmd gate feature
  [ "$status" -eq 0 ]
  [[ "$output" == *"e2e e2e: nenhum teste no projeto"* ]]
  [[ "$output" == *"gate feature passou"* ]]
}

@test "dev lint --changed sem nada alterado não chama o linter" {
  feature_repo
  git add -A && git commit -q -m c
  run dev_cmd lint --changed
  [ "$status" -eq 0 ]
  [[ "$output" == *"nenhum arquivo PHP alterado"* ]]
  [[ "$(calls)" != *"lint "* ]]
}

@test "dev lint num alvo checa só os arquivos dele" {
  feature_repo
  mkdir -p plugin && echo '<?php' > plugin/p.php
  run dev_cmd lint --changed plugin
  [ "$status" -eq 0 ]
  [[ "$(calls)" == *"lint fakelint $TEST_PROJECT/plugin plugin/p.php"* ]]
  run dev_cmd lint fora-do-projeto
  [ "$status" -ne 0 ]
}

@test "dev lint fora de um repositório git checa o alvo inteiro" {
  cd "$TEST_PROJECT"
  run dev_cmd lint --changed
  [ "$status" -eq 0 ]
  [[ "$output" == *"não está num repositório git"* ]]
  [[ "$(calls)" == "lint fakelint $TEST_PROJECT" ]]
}

@test "o resumo reconhece PHPUnit, Pest, Playwright, Behat e Pint" {
  local log="$BATS_TEST_TMPDIR/log"
  summary_of() {
    printf 'ruído\n%s\nfim\n' "$1" > "$log"
    libraries 'source "$DEV_ROOT/lib/lint.sh"; gate_summary "'"$log"'"'
  }
  [ "$(summary_of 'OK (12 tests, 30 assertions)')" = "OK (12 tests, 30 assertions)" ]
  [ "$(summary_of '  Tests:    2 failed, 40 passed (118 assertions)')" = "Tests: 2 failed, 40 passed (118 assertions)" ]
  [ "$(summary_of '  14 passed (3.1s)')" = "14 passed (3.1s)" ]
  [ "$(summary_of '3 scenarios (3 passed)')" = "3 scenarios (3 passed)" ]
  [ "$(summary_of 'FOUND 2 ERRORS AFFECTING 1 LINE')" = "FOUND 2 ERRORS AFFECTING 1 LINE" ]
  [ -z "$(summary_of 'nada que pareça um resumo')" ]
}

@test "dev help lista lint e gate" {
  run dev_cmd help
  [[ "$output" == *"lint [alvo]"* ]]
  [[ "$output" == *"gate <nível>"* ]]
}

# ------------------------------------------------------------- receitas
@test "Laravel: unitários em tests/Unit e tests/Feature, e2e só com tests/Browser" {
  mkdir -p "$TEST_PROJECT/tests/Unit" "$TEST_PROJECT/tests/Feature"
  run in_project 'load_project; load_recipe laravel
    recipe_test_kind pest; recipe_test_kind browser
    recipe_gate_args pest "$PROJECT_DIR"
    recipe_gate_args browser "$PROJECT_DIR" || echo "rc=$?"'
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf 'unit\ne2e\ntests/Unit\ntests/Feature\nrc=3')" ]
}

@test "Laravel: Pint e PHPStan entram quando estão no projeto" {
  mkdir -p "$TEST_PROJECT/vendor/bin"
  printf '#!/bin/sh\n' > "$TEST_PROJECT/vendor/bin/pint"
  printf '#!/bin/sh\n' > "$TEST_PROJECT/vendor/bin/phpstan"
  chmod +x "$TEST_PROJECT/vendor/bin/"*
  run in_project 'load_project; load_recipe laravel; recipe_lint_tools'
  [ "$output" = "pint" ]
  touch "$TEST_PROJECT/phpstan.neon"
  run in_project 'load_project; load_recipe laravel; recipe_lint_tools'
  [ "$output" = "$(printf 'pint\nphpstan')" ]
}

@test "Moodle: o gate roda a suíte do plugin pelo componente e pede um plugin quando não há" {
  local plugin="$TEST_PROJECT/theme/foo"
  mkdir -p "$plugin/tests/behat"
  printf '<?php\n$plugin->version = 2026010100;\n$plugin->component = '"'theme_foo'"'; // Nome completo.\n' > "$plugin/version.php"
  touch "$plugin/tests/foo_test.php" "$plugin/tests/behat/foo.feature" "$TEST_PROJECT/version.php"
  run in_project 'load_project; load_recipe moodle; recipe_gate_args phpunit "'"$plugin"'"; recipe_gate_args behat "'"$plugin"'"'
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf -- '--testsuite\ntheme_foo_testsuite\n%s' "$plugin/tests/behat")" ]
  run in_project 'load_project; load_recipe moodle; recipe_gate_args phpunit "$PROJECT_DIR"'
  [ "$status" -ne 0 ]
  [[ "$output" == *"diga qual plugin checar"* ]]
  run in_project 'load_project; load_recipe moodle; TEST_CALLER_DIR="'"$plugin"'" recipe_gate_args phpunit "$PROJECT_DIR"'
  [ "$output" = "$(printf -- '--testsuite\ntheme_foo_testsuite')" ]
}

@test "Moodle: plugin sem *_test.php ou sem .feature não tem suíte; sem componente, o gate avisa" {
  local plugin="$TEST_PROJECT/local/foo"
  mkdir -p "$plugin/tests/behat" "$plugin/tests/fixtures"
  touch "$plugin/version.php" "$plugin/tests/fixtures/data_test.php" "$plugin/tests/behat/behat_local_foo.php"
  run in_project 'load_project; load_recipe moodle
    recipe_gate_args phpunit "'"$plugin"'" || echo "rc=$?"
    recipe_gate_args behat "'"$plugin"'" || echo "rc=$?"'
  [ "$output" = "$(printf 'rc=3\nrc=3')" ]
  touch "$plugin/tests/foo_test.php"
  run in_project 'load_project; load_recipe moodle; recipe_gate_args phpunit "'"$plugin"'"'
  [ "$status" -ne 0 ]
  [[ "$output" == *"local/foo/version.php não declara \$plugin->component"* ]]
}

@test "Moodle: refaz o phpunit.xml quando a suíte do plugin falta nele" {
  mkdir -p "$TEST_PROJECT/admin/tool/phpunit/cli"
  printf '<testsuite name="local_foo_testsuite">\n' > "$TEST_PROJECT/phpunit.xml"
  printf '#!/bin/sh\necho "php $*" >> "%s/.calls"\nprintf "<testsuite name=\\"theme_foo_testsuite\\">\\n" >> phpunit.xml\n' "$TEST_PROJECT" > "$STUBS_BIN/php"
  chmod +x "$STUBS_BIN/php"
  run in_project 'load_project; load_recipe moodle; moodle_phpunit_config --testsuite local_foo_testsuite --filter=x'
  [ "$status" -eq 0 ]
  [ ! -e "$TEST_PROJECT/.calls" ]
  run in_project 'load_project; load_recipe moodle; moodle_phpunit_config --testsuite=theme_foo_testsuite'
  [ "$status" -eq 0 ]
  [[ "$(cat "$TEST_PROJECT/.calls")" == "php admin/tool/phpunit/cli/util.php --buildconfig" ]]
  run in_project 'load_project; load_recipe moodle; moodle_phpunit_config --testsuite block_bar_testsuite'
  [ "$status" -ne 0 ]
  [[ "$output" == *"a suíte block_bar_testsuite não existe no phpunit.xml"* ]]
}

@test "WordPress: o gate usa o plugin com phpunit.xml e pula o e2e sem playwright.config" {
  local plugin="$TEST_PROJECT/wp-content/plugins/meu"
  mkdir -p "$plugin"
  touch "$plugin/phpunit.xml"
  run in_project 'load_project; load_recipe wordpress; recipe_gate_args phpunit "'"$plugin"'"; recipe_gate_args e2e "'"$plugin"'" || echo "rc=$?"'
  [ "$output" = "$(printf '%s\nrc=3' "$plugin")" ]
}

@test "lint e gate recusam um plugin instalado anterior a eles" {
  local dir="$DEV_HOME/plugins/installed/moodle"
  mkdir -p "$dir"
  printf 'recipe_title() { printf "Moodle\\n"; }\n' > "$dir/recipe.sh"
  touch "$dir/.installed"
  project_conf APP=moodle PHP=8.5.11
  cd "$TEST_PROJECT"
  run dev_cmd lint
  [ "$status" -ne 0 ]
  [[ "$output" == *"anterior ao dev lint"*"dev plugin update moodle"* ]]
  run dev_cmd gate task
  [ "$status" -ne 0 ]
  [[ "$output" == *"anterior ao dev gate"* ]]
}

@test "dev lint --fix pede à receita para corrigir" {
  feature_repo
  run dev_cmd lint --changed --fix
  [ "$status" -eq 0 ]
  [[ "$output" == *"lint fakelint --fix  (1 arquivo(s) alterado(s))"* ]]
  [[ "$(calls)" == *"lint fix fakelint $TEST_PROJECT c.php"* ]]
}

@test "o dev instala o padrão de código numa pasta própria, na versão fixada" {
  cat > "$STUBS_BIN/composer" <<'STUB'
#!/usr/bin/env bash
for a in "$@"; do [[ "$a" == --working-dir=* ]] && dir="${a#--working-dir=}"; done
printf '%s\n' "$*" >> "$BATS_TEST_TMPDIR/composer-args"
mkdir -p "$dir/vendor/bin" && printf '#!/bin/sh\n' > "$dir/vendor/bin/phpcs" && chmod +x "$dir/vendor/bin/phpcs"
STUB
  chmod +x "$STUBS_BIN/composer"
  run libraries 'source "$DEV_ROOT/lib/lint.sh"; lint_cs_install moodle; lint_cs_bin moodle; lint_cs_install moodle'
  [ "$status" -eq 0 ]
  local dir="$DEV_HOME/runtime/lint/moodle-cs-$MOODLE_CS_VERSION-phpcs-$PHPCS_VERSION"
  [[ "$output" == *"$dir/vendor/bin/phpcs"* ]]
  [ "$(wc -l < "$BATS_TEST_TMPDIR/composer-args")" -eq 1 ]
  grep -q "moodlehq/moodle-cs:$MOODLE_CS_VERSION squizlabs/php_codesniffer:$PHPCS_VERSION" "$BATS_TEST_TMPDIR/composer-args"
  grep -q 'dealerdirect/phpcodesniffer-composer-installer": true' "$dir/composer.json"
}

@test "uma instalação do padrão que falha não deixa pasta pela metade" {
  printf '#!/bin/sh\necho "sem rede"\nexit 1\n' > "$STUBS_BIN/composer"
  chmod +x "$STUBS_BIN/composer"
  run libraries 'source "$DEV_ROOT/lib/lint.sh"; lint_cs_install wordpress'
  [ "$status" -ne 0 ]
  [[ "$output" == *"sem rede"* ]]
  [ ! -e "$DEV_HOME/runtime/lint/wpcs-$WPCS_VERSION-phpcs-$PHPCS_VERSION" ]
}

@test "Moodle e WordPress: sem phpcs no projeto, o lint usa o do dev" {
  run in_project 'source "$DEV_ROOT/lib/lint.sh"; load_project; load_recipe moodle
    lint_cs_install() { echo "instala $1"; }
    recipe_lint_tools; recipe_lint_prepare phpcs "$PROJECT_DIR"; moodle_phpcs_bin'
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "phpcs" ]
  [ "${lines[1]}" = "instala moodle" ]
  [[ "${lines[2]}" == "$DEV_HOME/runtime/lint/moodle-cs-"*"/vendor/bin/phpcs" ]]

  local plugin="$TEST_PROJECT/wp-content/plugins/meu"
  mkdir -p "$plugin/vendor/bin"
  printf '#!/bin/sh\n' > "$plugin/vendor/bin/phpcs"; chmod +x "$plugin/vendor/bin/phpcs"
  run in_project 'source "$DEV_ROOT/lib/lint.sh"; load_project; load_recipe wordpress
    lint_cs_install() { echo "instala $1"; }
    recipe_lint_prepare phpcs "'"$plugin"'" && echo "usa o do plugin"
    recipe_lint_prepare phpcs "$PROJECT_DIR"'
  [ "${lines[0]}" = "usa o do plugin" ]
  [ "${lines[1]}" = "instala wordpress" ]
}

@test "WordPress sem phpcs.xml usa o padrão WordPress e não checa o núcleo" {
  local plugin="$TEST_PROJECT/wp-content/plugins/meu"
  mkdir -p "$plugin" "$BATS_TEST_TMPDIR/cs"
  printf '#!/bin/sh\necho "phpcs $*"\n' > "$BATS_TEST_TMPDIR/cs/phpcs"; chmod +x "$BATS_TEST_TMPDIR/cs/phpcs"
  run in_project 'source "$DEV_ROOT/lib/lint.sh"; load_project; load_recipe wordpress
    lint_cs_bin() { echo "'"$BATS_TEST_TMPDIR"'/cs/phpcs"; }
    recipe_lint phpcs "'"$plugin"'"
    recipe_lint phpcs "$PROJECT_DIR" || echo "rc=$?"'
  [[ "${lines[0]}" == "phpcs -q -s --no-colors --report=emacs,summary --runtime-set ignore_warnings_on_exit 1 --standard=WordPress $plugin" ]]
  [[ "$output" == *"diga qual plugin ou tema checar"* ]]
  [[ "$output" == *"rc=1"* ]]
}
