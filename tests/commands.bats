#!/usr/bin/env bats
# O despachante e as faces da documentação: a ajuda e os comandos.

load helper

commands_from_usage() {
  local list
  list="$(dev_cmd help | awk '/^    [a-z]/ { print $1 }' | sort -u)"
  [[ -n "$list" ]] || { echo "a ajuda não listou comando nenhum" >&2; return 1; }
  printf '%s\n' "$list"
}

commands_from_case() {
  sed -n '/^case "\$subcommand" in/,/^esac/p' "$ROOT/dev" \
    | grep -oE '^  [a-z0-9|]+\)' | tr -d ' )' | tr '|' '\n' \
    | grep -vxE 'help' | sort -u
}

@test "help roda num sandbox vazio" {
  run dev_cmd help
  [[ "$status" -eq 0 ]]
  [[ "$output" == *"PROJETO"* ]]
  [[ "$output" == *"PLUGINS"* ]]
}

@test "--version roda num sandbox vazio" {
  run dev_cmd --version
  [[ "$status" -eq 0 ]]
  [[ "$output" == dev* ]]
}

@test "comando desconhecido diz como ver a lista" {
  run dev_cmd nao-existe
  [[ "$status" -eq 1 ]]
  [[ "$output" == *"comando desconhecido: nao-existe"* ]]
  [[ "$output" == *"dev help"* ]]
}

@test "todo comando da ajuda existe no despachante" {
  local help missing
  help="$(commands_from_usage)"
  missing="$(comm -23 <(printf '%s\n' "$help") <(commands_from_case))"
  [[ -z "$missing" ]] || { echo "na ajuda, sem entrada no case: $missing"; false; }
}

@test "todo comando do despachante aparece na ajuda" {
  local help missing
  help="$(commands_from_usage)"
  missing="$(comm -13 <(printf '%s\n' "$help") <(commands_from_case))"
  [[ -z "$missing" ]] || { echo "no case, sem linha no usage(): $missing"; false; }
}

@test "todo comando da ajuda aparece no README" {
  local block c missing=""
  block="$(awk '/^## Comandos/ { section = 1; next }
                section && /^```/ { if (inside) exit; inside = 1; next }
                inside' "$ROOT/README.md")"
  [[ -n "$block" ]] || { echo "não achei o bloco de \"## Comandos\" no README"; false; }
  local help
  help="$(commands_from_usage)"
  for c in $help; do
    grep -qw -- "$c" <<<"$block" || missing+=" $c"
  done
  [[ -z "$missing" ]] || { echo "sem linha no README:$missing"; false; }
}

@test "todo comando da ajuda aparece no guia" {
  local help c missing=""
  help="$(commands_from_usage)"
  for c in $help; do
    grep -qE "<code>(dev )?$c[ <]|dev $c\b" "$ROOT/USERGUIDE.html" || missing+=" $c"
  done
  [[ -z "$missing" ]] || { echo "sem menção no USERGUIDE.html:$missing"; false; }
}

@test "a ajuda não tem crase nem variável solta" {
  run dev_cmd help
  [[ "$output" != *"command not found"* ]]
  [[ "$output" != *"unbound variable"* ]]
}

@test "o terminal do guia preserva as quebras de linha" {
  grep -q 'white-space:\s*pre-wrap' "$ROOT/USERGUIDE.html" \
    || { echo "o bloco .term perdeu o white-space:pre-wrap"; false; }
  grep -q 'class="in"' "$ROOT/USERGUIDE.html" \
    || { echo "as linhas digitadas perderam a classe .in"; false; }
}

@test "a ajuda do dev pr mostra o setup, os modos e o login do Azure DevOps" {
  run dev_cmd pr --help
  [[ "$status" -eq 0 ]]
  [[ "$output" == *"pr setup"* ]]
  [[ "$output" == *"draft"*"ready"*"auto"* ]]
  [[ "$output" == *"az login --use-device-code --allow-no-subscriptions"* ]]
  [[ "$output" == *"pr doctor"*"--fix"* ]]
  run dev_cmd help
  [[ "$output" == *"pr setup"* ]]
  [[ "$output" == *"pr doctor [--fix]"* ]]
  run dev_cmd claude help
  [[ "$output" == *"opcionais (impeccable rtk caveman context7 az)"* ]]
  [[ "$output" == *"--all"* ]]
}

@test "o dev sai na linha do despacho: mudar o arquivo durante um comando não muda o fim dele" {
  [ "$(tail -n 1 "$ROOT/dev")" = 'esac; exit "$?"' ]
  # Uma cópia do dev que, no meio do comando, ganha um texto inválido no fim,
  # como num git pull do dev durante um Behat.
  local copy="$BATS_TEST_TMPDIR/devcopy"
  mkdir -p "$copy/plugins"
  cp -r "$ROOT/lib" "$ROOT/versions.sh" "$ROOT/dev" "$copy/"
  if [[ -f "$ROOT/runtimes/manifest.sh" ]]; then
    mkdir -p "$copy/runtimes" && cp "$ROOT/runtimes/manifest.sh" "$copy/runtimes/"
  fi
  awk '{ print } /^  plugin\)$/ { print "    printf \"quebrado'"'"' \\n\" >> \"$DEV_ROOT/dev\"" }' "$ROOT/dev" > "$copy/dev"
  chmod +x "$copy/dev"
  grep -q "quebrado" "$copy/dev"
  run "$copy/dev" plugin list
  [ "$status" -eq 0 ]
  [[ "$output" != *"quebrado"* ]]
  [[ "$output" != *"EOF"* ]]
  [[ "$output" != *"command not found"* ]]
}
