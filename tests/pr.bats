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

# gh falso: o PR aberto é o arquivo $FAKE/gh-open.
fake_gh() {
  export FAKE="$BATS_TEST_TMPDIR/fake"
  mkdir -p "$FAKE"
  cat > "$STUBS_BIN/gh" <<'SH'
#!/usr/bin/env bash
printf 'gh %s\n' "$*" >> "$CALLS"
case "$1 $2" in
  "auth status") exit "${FAKE_GH_AUTH:-0}" ;;
  "pr list") [[ -f "$FAKE/gh-open" ]] && cat "$FAKE/gh-open"; exit 0 ;;
  "pr create")
    echo "https://github.com/acme/app/pull/7" > "$FAKE/gh-open"
    echo "Creating pull request"; cat "$FAKE/gh-open" ;;
esac
SH
  chmod +x "$STUBS_BIN/gh"
}

# az falso: o PR aberto é o arquivo $FAKE/az-open; a descrição fica em
# $FAKE/az-description.
fake_az() {
  cat > "$STUBS_BIN/az" <<'SH'
#!/usr/bin/env bash
printf 'az %s\n' "$*" >> "$CALLS"
case "$1 $2 $3" in
  "extension show "*) exit 0 ;;
  "account show "*) exit "${FAKE_AZ_AUTH:-0}" ;;
  "repos pr list") [[ -f "$FAKE/az-open" ]] && cat "$FAKE/az-open"; exit 0 ;;
  "repos pr create")
    while [[ $# -gt 0 ]]; do
      [[ "$1" == --description ]] && printf '%s' "$2" > "$FAKE/az-description"
      shift
    done
    echo 42 > "$FAKE/az-open"; echo 42 ;;
esac
SH
  chmod +x "$STUBS_BIN/az"
}

# Remoto com URL do provedor que, no push, vai para um repositório local.
pushable_remote() {
  local name="$1" url="$2" bare="$BATS_TEST_TMPDIR/remote-$1.git"
  git init -q --bare "$bare"
  git config --global url."$bare".insteadOf "$url"
  remote "$name" "$url"
}

feature_branch() {
  git -C "$TEST_PROJECT" switch -q -c feat/x
  echo x > "$TEST_PROJECT/x.txt"
  git -C "$TEST_PROJECT" add x.txt
  git -C "$TEST_PROJECT" commit -q -m "feat: x"
  printf '## Objetivo\nX.\n' > "$BATS_TEST_TMPDIR/body.md"
}

remote_has() { git --git-dir="$BATS_TEST_TMPDIR/remote-$1.git" rev-parse --verify -q "refs/heads/$2" >/dev/null; }

open_pr() { pr --title "feat: x" --body-file "$BATS_TEST_TMPDIR/body.md"; }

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

# ------------------------------------------------------------------- create

@test "draft no GitHub: push do branch e PR em rascunho para o base, com a URL" {
  pushable_remote origin git@github.com:acme/app.git
  run pr setup --provider github --remote origin --base main --mode draft
  git -C "$TEST_PROJECT" commit -qam "chore: pr"
  feature_branch
  run open_pr
  [ "$status" -eq 0 ]
  remote_has origin feat/x
  grep -q -- 'gh pr create --repo acme/app --base main --head feat/x --title feat: x --body-file .* --draft' "$CALLS"
  [[ "$output" == *"pull request aberto: https://github.com/acme/app/pull/7"* ]]
}

@test "ready no GitHub abre sem rascunho; PR já aberto não abre outro" {
  pushable_remote origin https://github.com/acme/app.git
  run pr setup --provider github --remote origin --base main --mode ready
  git -C "$TEST_PROJECT" commit -qam "chore: pr"
  feature_branch
  run open_pr
  [ "$status" -eq 0 ]
  ! grep -q -- '--draft' "$CALLS"
  run open_pr
  [ "$status" -eq 0 ]
  [[ "$output" == *"já estava aberto: https://github.com/acme/app/pull/7"* ]]
  [ "$(grep -c 'gh pr create' "$CALLS")" -eq 1 ]
}

@test "draft no Azure DevOps: organização, projeto e repositório do remoto, e a URL do PR" {
  pushable_remote origin git@ssh.dev.azure.com:v3/org/Meu%20Projeto/app
  run pr setup --provider azure --remote origin --base main --mode draft
  git -C "$TEST_PROJECT" commit -qam "chore: pr"
  feature_branch
  run open_pr
  [ "$status" -eq 0 ]
  remote_has origin feat/x
  grep -q -- 'az repos pr create --project Meu Projeto --repository app --source-branch feat/x --target-branch main --title feat: x --description ' "$CALLS"
  grep -q -- '--draft true --query pullRequestId' "$CALLS"
  grep -q -- '--org https://dev.azure.com/org' "$CALLS"
  [[ "$output" == *"https://dev.azure.com/org/Meu%20Projeto/_git/app/pullrequest/42"* ]]
  [ "$(cat "$FAKE/az-description")" == "$(cat "$BATS_TEST_TMPDIR/body.md")" ]
}

@test "corpo acima do limite do Azure DevOps é cortado com aviso" {
  pushable_remote origin https://dev.azure.com/org/proj/_git/app
  run pr setup --provider azure --remote origin --base main --mode ready
  git -C "$TEST_PROJECT" commit -qam "chore: pr"
  feature_branch
  head -c 5000 /dev/zero | tr '\0' a > "$BATS_TEST_TMPDIR/body.md"
  run open_pr
  [ "$status" -eq 0 ]
  [[ "$output" == *"foi cortado"* ]]
  [ "$(wc -c < "$FAKE/az-description")" -eq 4000 ]
  grep -q -- '--draft false' "$CALLS"
}

@test "no branch base, com mudança sem commit ou sem login, o dev pr para antes do push" {
  pushable_remote origin git@github.com:acme/app.git
  run pr setup --provider github --remote origin --base main --mode draft
  git -C "$TEST_PROJECT" commit -qam "chore: pr"
  printf '## x\n' > "$BATS_TEST_TMPDIR/body.md"
  run open_pr
  [ "$status" -ne 0 ]
  [[ "$output" == *"você está no branch base (main)"* ]]
  feature_branch
  echo y > "$TEST_PROJECT/x.txt"
  run open_pr
  [ "$status" -ne 0 ]
  [[ "$output" == *"mudanças sem commit"* ]]
  git -C "$TEST_PROJECT" checkout -q -- x.txt
  FAKE_GH_AUTH=1 run open_pr
  [ "$status" -ne 0 ]
  [[ "$output" == *"gh auth login"* ]]
  ! remote_has origin feat/x
  ! grep -q 'gh pr create' "$CALLS"
}

@test "sem login no Azure DevOps, o dev pr indica o login com device code" {
  pushable_remote origin https://dev.azure.com/org/proj/_git/app
  run pr setup --provider azure --remote origin --base main --mode draft
  git -C "$TEST_PROJECT" commit -qam "chore: pr"
  feature_branch
  FAKE_AZ_AUTH=1 run open_pr
  [ "$status" -ne 0 ]
  [[ "$output" == *"az login --use-device-code --allow-no-subscriptions"* ]]
  ! remote_has origin feat/x
}

@test "sem as chaves no dev.conf nem na máquina, o dev pr indica o setup; com a da máquina, segue" {
  pushable_remote origin git@github.com:acme/app.git
  feature_branch
  run open_pr
  [ "$status" -ne 0 ]
  [[ "$output" == *"dev pr setup"* ]]
  printf 'GIT_PROVIDER=github\nGIT_REMOTE=origin\nGIT_BASE=main\nPR_MODE=ready\n' > "$DEV_HOME/config"
  run open_pr
  [ "$status" -eq 0 ]
  [[ "$output" == *"pull request aberto"* ]]
}
