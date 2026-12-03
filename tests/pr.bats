#!/usr/bin/env bats
# Testes do dev pr: chaves do PR no dev.conf (dev pr setup) e abertura do PR no
# GitHub (gh) e no Azure DevOps (az). O gh e o az são falsos; o remoto é um
# repositório git local, e nada sai para a rede.

load helper

setup() {
  export HOME="$BATS_TEST_TMPDIR/home"
  export DEV_HOME="$BATS_TEST_TMPDIR/sandbox"
  export DEV_CACHE="$BATS_TEST_TMPDIR/cache"
  export NO_COLOR=1
  unset DEV_YES AZURE_DEVOPS_EXT_PAT FAKE_GH_AUTH FAKE_AZ_AUTH
  export CALLS="$BATS_TEST_TMPDIR/calls"
  TEST_PROJECT="$BATS_TEST_TMPDIR/project"
  STUBS_BIN="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$HOME" "$DEV_HOME" "$TEST_PROJECT" "$STUBS_BIN"
  export PATH="$STUBS_BIN:/usr/bin:/bin"
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  fake_gh
  fake_az
  project_conf
  git -C "$TEST_PROJECT" init -q -b main
  git -C "$TEST_PROJECT" add dev.conf
  git -C "$TEST_PROJECT" commit -q -m inicial
}

fake_gh() {
  cat > "$STUBS_BIN/gh" <<'SH'
#!/usr/bin/env bash
printf 'gh %s\n' "$*" >> "$CALLS"
case "$1" in
  auth) exit "${FAKE_GH_AUTH:-0}" ;;
esac
SH
  chmod +x "$STUBS_BIN/gh"
}

fake_az() {
  cat > "$STUBS_BIN/az" <<'SH'
#!/usr/bin/env bash
printf 'az %s\n' "$*" >> "$CALLS"
case "$1 $2" in
  "extension show") exit 0 ;;
  "account show") exit "${FAKE_AZ_AUTH:-0}" ;;
esac
SH
  chmod +x "$STUBS_BIN/az"
}

remote() { git -C "$TEST_PROJECT" remote add "$1" "$2"; }

conf() { grep "^$1=" "$TEST_PROJECT/dev.conf"; }

pr() { cd "$TEST_PROJECT" && dev_cmd pr "$@"; }

pr_tty() {
  local answers="$1"; shift
  cd "$TEST_PROJECT" && printf '%b' "$answers" | PATH="$(guard_ports):$PATH" script -qec "$ROOT/dev pr $*" /dev/null
}

# -------------------------------------------------------------------- setup

@test "setup sem terminal grava o detectado: GitHub pelo remoto, base main, modo draft" {
  remote origin git@github.com:acme/app.git
  run pr setup
  [ "$status" -eq 0 ]
  [ "$(conf GIT_PROVIDER)" == 'GIT_PROVIDER="github"' ]
  [ "$(conf GIT_REMOTE)" == 'GIT_REMOTE="origin"' ]
  [ "$(conf GIT_BASE)" == 'GIT_BASE="main"' ]
  [ "$(conf PR_MODE)" == 'PR_MODE="draft"' ]
  grep -q '^PROJECT="test-site"' "$TEST_PROJECT/dev.conf"
}

@test "setup reconhece as três formas de remoto do Azure DevOps" {
  for url in https://dev.azure.com/org/proj/_git/app git@ssh.dev.azure.com:v3/org/proj/app \
             https://org.visualstudio.com/proj/_git/app; do
    git -C "$TEST_PROJECT" remote remove origin 2>/dev/null || true
    remote origin "$url"
    run pr setup
    [ "$status" -eq 0 ]
    [ "$(conf GIT_PROVIDER)" == 'GIT_PROVIDER="azure"' ]
  done
}

@test "setup com os dois provedores usa o padrão da máquina e o remoto dele" {
  remote origin git@github.com:acme/app.git
  remote azure git@ssh.dev.azure.com:v3/org/proj/app
  printf 'GIT_PROVIDER=azure\nGIT_BASE=develop\nPR_MODE=auto\n' > "$DEV_HOME/config"
  run pr setup
  [ "$status" -eq 0 ]
  [ "$(conf GIT_PROVIDER)" == 'GIT_PROVIDER="azure"' ]
  [ "$(conf GIT_REMOTE)" == 'GIT_REMOTE="azure"' ]
  [ "$(conf GIT_BASE)" == 'GIT_BASE="develop"' ]
  [ "$(conf PR_MODE)" == 'PR_MODE="auto"' ]
}

@test "setup com flags grava sem perguntar e troca o que já estava" {
  remote origin git@github.com:acme/app.git
  remote azure https://dev.azure.com/org/proj/_git/app
  run pr setup --provider github --remote origin --base main --mode ready
  [ "$status" -eq 0 ]
  run pr setup --provider azure --remote azure --base release --mode auto
  [ "$status" -eq 0 ]
  [ "$(grep -c '^GIT_PROVIDER=' "$TEST_PROJECT/dev.conf")" -eq 1 ]
  [ "$(conf GIT_PROVIDER)" == 'GIT_PROVIDER="azure"' ]
  [ "$(conf GIT_BASE)" == 'GIT_BASE="release"' ]
  [ "$(conf PR_MODE)" == 'PR_MODE="auto"' ]
}

@test "setup recusa remoto inexistente, de outro provedor, provedor e modo desconhecidos, sem gravar" {
  remote origin git@github.com:acme/app.git
  run pr setup --provider github --remote upstream
  [ "$status" -ne 0 ]
  [[ "$output" == *"o remoto 'upstream' não existe"* ]]
  run pr setup --provider azure --remote origin
  [ "$status" -ne 0 ]
  [[ "$output" == *"não é do azure"* ]]
  run pr setup --provider gitlab
  [ "$status" -ne 0 ]
  run pr setup --provider github --mode merge
  [ "$status" -ne 0 ]
  ! grep -q '^GIT_PROVIDER=' "$TEST_PROJECT/dev.conf"
}

@test "setup num terminal pergunta em menus, com o detectado como atual" {
  remote origin git@github.com:acme/app.git
  remote azure git@ssh.dev.azure.com:v3/org/proj/app
  run pr_tty '2\n1\n\n3\n' setup
  [ "$status" -eq 0 ]
  [[ "$output" == *"provedor dos pull requests"* ]]
  [[ "$output" == *"azure"*"git@ssh.dev.azure.com"* ]]
  [ "$(conf GIT_PROVIDER)" == 'GIT_PROVIDER="azure"' ]
  [ "$(conf GIT_REMOTE)" == 'GIT_REMOTE="azure"' ]
  [ "$(conf PR_MODE)" == 'PR_MODE="auto"' ]
}

@test "setup avisa a ferramenta do provedor sem login, com o comando do Azure DevOps" {
  remote origin https://dev.azure.com/org/proj/_git/app
  FAKE_AZ_AUTH=1 run pr setup
  [ "$status" -eq 0 ]
  [[ "$output" == *"az login --use-device-code --allow-no-subscriptions"* ]]
}

@test "sem dev.conf, setup e pr param com a mensagem de projeto ausente" {
  rm "$TEST_PROJECT/dev.conf"
  run pr setup --provider github
  [ "$status" -ne 0 ]
  [[ "$output" == *"não há dev.conf aqui nem acima"* ]]
  run pr --title t --body-file /dev/null
  [ "$status" -ne 0 ]
  [[ "$output" == *"não há dev.conf aqui nem acima"* ]]
}

@test "a chave do dev.conf prevalece sobre a da máquina" {
  printf 'GIT_PROVIDER=azure\nPR_MODE=auto\n' > "$DEV_HOME/config"
  printf 'GIT_PROVIDER="github"\n' >> "$TEST_PROJECT/dev.conf"
  run in_project 'source "$DEV_ROOT/lib/pr.sh"; load_project; printf "%s %s\n" "$(pr_conf GIT_PROVIDER)" "$(pr_conf PR_MODE)"'
  [ "$status" -eq 0 ]
  [ "$output" == "github auto" ]
}
