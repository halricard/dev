#!/usr/bin/env bats
# Testes do dev lint: os linters que a receita reconhece no projeto, com saída curta.

load helper

setup() {
  export HOME="$BATS_TEST_TMPDIR/home"
  export DEV_HOME="$BATS_TEST_TMPDIR/sandbox"
  export DEV_CACHE="$BATS_TEST_TMPDIR/cache"
  export NO_COLOR=1
  unset DEV_YES FAKE_LINT_RC FAKE_NO_LINT
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  TEST_PROJECT="$BATS_TEST_TMPDIR/project"
  mkdir -p "$HOME" "$DEV_HOME/etc" "$TEST_PROJECT"
  STUBS_BIN="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$STUBS_BIN"
  export PATH="$STUBS_BIN:$PATH"

  local php_dir="$DEV_HOME/runtime/php/8.5.13"
  mkdir -p "$php_dir/bin" "$php_dir/sbin"
  printf '#!/bin/sh\necho "PHP mock $*"\n' > "$php_dir/bin/php"
  chmod +x "$php_dir/bin/php"
  source "$ROOT/lib/common.sh"
  config_set DEFAULT_PHP "8.5.13"
  fake_app
  project_conf APP=fakeapp PHP=8.5.13
}

# Um plugin de mentira com um linter.
fake_app() {
  local dir="$DEV_HOME/plugins/installed/fakeapp"
  mkdir -p "$dir"
  cat > "$dir/recipe.sh" <<'RECIPE'
recipe_title() { printf 'Fake\n'; }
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

@test "dev lint --changed sem nada alterado não chama o linter" {
  feature_repo
  git add -A && git commit -q -m c
  run dev_cmd lint --changed
  [ "$status" -eq 0 ]
  [[ "$output" == *"nenhum arquivo PHP alterado"* ]]
  [[ "$(calls)" != *"lint "* ]]
}

@test "dev lint sem linter configurado avisa e passa" {
  cd "$TEST_PROJECT"
  FAKE_NO_LINT=1 run dev_cmd lint
  [ "$status" -eq 0 ]
  [[ "$output" == *"nenhum linter configurado"*"instale o fakelint"* ]]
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

@test "o resumo reconhece PHP_CodeSniffer e Pint" {
  local log="$BATS_TEST_TMPDIR/log"
  summary_of() {
    printf 'ruído\n%s\nfim\n' "$1" > "$log"
    libraries 'source "$DEV_ROOT/lib/lint.sh"; lint_summary "'"$log"'"'
  }
  [ "$(summary_of '  PASS   42 files')" = "PASS 42 files" ]
  [ "$(summary_of 'FOUND 2 ERRORS AFFECTING 1 LINE')" = "FOUND 2 ERRORS AFFECTING 1 LINE" ]
  [ -z "$(summary_of 'nada que pareça um resumo')" ]
}

@test "dev help lista o lint e não traz mais o gate nem o agente" {
  run dev_cmd help
  [[ "$output" == *"lint [alvo]"* ]]
  [[ "$output" != *"gate"* ]]
  [[ "$output" != *"agent"* ]]
  [[ "$output" != *"context7"* ]]
  # A IA voltou como dev claude, global por máquina, não como o antigo dev agent.
  [[ "$output" == *"claude install"* ]]
}

@test "os comandos de IA não existem mais" {
  local cmd
  for cmd in agent gate context7; do
    run dev_cmd "$cmd"
    [ "$status" -ne 0 ]
    [[ "$output" == *"comando desconhecido: $cmd"* ]]
  done
}

@test "a saída completa do linter fica em ~/.dev/lint/<projeto>" {
  cd "$TEST_PROJECT"
  FAKE_LINT_RC=1 run dev_cmd lint
  [ "$status" -ne 0 ]
  [ -f "$DEV_HOME/lint/test-site/lint-fakelint.log" ]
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

@test "o lint recusa um plugin instalado anterior a ele" {
  local dir="$DEV_HOME/plugins/installed/moodle"
  mkdir -p "$dir"
  printf 'recipe_title() { printf "Moodle\\n"; }\n' > "$dir/recipe.sh"
  touch "$dir/.installed"
  project_conf APP=moodle PHP=8.5.13
  cd "$TEST_PROJECT"
  run dev_cmd lint
  [ "$status" -ne 0 ]
  [[ "$output" == *"anterior ao dev lint"*"dev plugin update moodle"* ]]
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
