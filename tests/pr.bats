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
  unset DEV_YES AZURE_DEVOPS_EXT_PAT FAKE_GH_AUTH FAKE_AZ_AUTH SSH_AUTH_SOCK SSH_AGENT_PID GIT_SSH_COMMAND
  export CALLS="$BATS_TEST_TMPDIR/calls"
  TEST_PROJECT="$BATS_TEST_TMPDIR/project"
  STUBS_BIN="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$HOME" "$DEV_HOME" "$TEST_PROJECT" "$STUBS_BIN"
  export PATH="$STUBS_BIN:/usr/bin:/bin"
  export DEV_PR_SETTLE=0 DEV_PR_POLL=0
  unset FAKE_GH_CHECKS FAKE_GH_MERGE_FAIL FAKE_AZ_POLICIES FAKE_AZ_CREATE_FAIL
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  fake_gh
  fake_az
  project_conf
  git -C "$TEST_PROJECT" init -q -b main
  git -C "$TEST_PROJECT" add dev.conf
  git -C "$TEST_PROJECT" commit -q -m inicial
}

# Agentes SSH que o teste ou o --fix subiram no HOME do teste.
teardown() {
  pkill -f -- "-a $HOME/.ssh/agent.sock" 2>/dev/null || true
}

# Merge falso no remoto local: o base avança até o branch da feature.
fake_merge_lib() {
  cat > "$FAKE/merge.sh" <<'SH'
fake_merge() {
  local bare
  for bare in "$BATS_TMP"/remote-*.git; do
    git --git-dir="$bare" update-ref refs/heads/main refs/heads/feat/x 2>/dev/null || true
  done
}
SH
}

# gh falso: o PR aberto é o arquivo $FAKE/gh-open.
fake_gh() {
  export FAKE="$BATS_TEST_TMPDIR/fake" BATS_TMP="$BATS_TEST_TMPDIR"
  mkdir -p "$FAKE"
  fake_merge_lib
  cat > "$STUBS_BIN/gh" <<'SH'
#!/usr/bin/env bash
source "$FAKE/merge.sh"
printf 'gh %s\n' "$*" >> "$CALLS"
case "$1 $2" in
  "auth status") [[ -f "$FAKE/gh-login" ]] && exit 0; exit "${FAKE_GH_AUTH:-0}" ;;
  "auth login") touch "$FAKE/gh-login" ;;
  "auth git-credential")
    cat >/dev/null
    printf 'protocol=https\nhost=github.com\nusername=x-access-token\npassword=ghtok\n' ;;
  "pr list") [[ -f "$FAKE/gh-open" ]] && cat "$FAKE/gh-open"; exit 0 ;;
  "pr create")
    echo "https://github.com/acme/app/pull/7" > "$FAKE/gh-open"
    echo "Creating pull request"; cat "$FAKE/gh-open" ;;
  "pr checks")
    case "${FAKE_GH_CHECKS:-pass}" in
      pass) echo "All checks were successful" ;;
      none) echo "no checks reported on the 'feat/x' branch"; exit 1 ;;
      fail) echo "X build  fail"; exit 1 ;;
    esac ;;
  "pr merge")
    if [[ -n "${FAKE_GH_MERGE_FAIL:-}" ]]; then
      echo "X Pull request acme/app#7 is not mergeable: the base branch policy prohibits the merge."
      exit 1
    fi
    fake_merge ;;
esac
SH
  chmod +x "$STUBS_BIN/gh"
}

# az falso: o PR aberto é o arquivo $FAKE/az-open; a descrição fica em
# $FAKE/az-description.
fake_az() {
  cat > "$STUBS_BIN/az" <<'SH'
#!/usr/bin/env bash
source "$FAKE/merge.sh"
printf 'az %s\n' "$*" >> "$CALLS"
case "$1 $2 $3" in
  "extension show "*) exit 0 ;;
  "account show "*) exit 0 ;;
  "account get-access-token "*)
    [[ -f "$FAKE/az-login" || "${FAKE_AZ_AUTH:-0}" == 0 ]] || exit "$FAKE_AZ_AUTH"
    [[ "$*" == *accessToken* ]] && echo aztok
    exit 0 ;;
  "login --use-device-code "*) touch "$FAKE/az-login" ;;
  "repos pr list") [[ -f "$FAKE/az-open" ]] && cat "$FAKE/az-open"; exit 0 ;;
  "repos pr create")
    if [[ -n "${FAKE_AZ_CREATE_FAIL:-}" ]]; then
      echo "ERROR: AADSTS50173: The provided grant has expired due to it being revoked." >&2
      exit 1
    fi
    while [[ $# -gt 0 ]]; do
      [[ "$1" == --description ]] && printf '%s' "$2" > "$FAKE/az-description"
      shift
    done
    echo 42 > "$FAKE/az-open"; echo 42 ;;
  "repos pr policy") printf '%b' "${FAKE_AZ_POLICIES:-}" ;;
  "repos pr update") fake_merge; echo completed ;;
  "repos pr show") printf 'completed\tsucceeded\n' ;;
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

@test "login do az revogado, com a conta ainda guardada: doctor e dev pr param antes do push" {
  pushable_remote origin https://dev.azure.com/org/proj/_git/app
  run pr setup --provider azure --remote origin --base main --mode draft
  git -C "$TEST_PROJECT" commit -qam "chore: pr"
  feature_branch
  FAKE_AZ_AUTH=1 run pr doctor
  [ "$status" -ne 0 ]
  [[ "$output" == *"login    o az está sem login ou com o login expirado"*"az login --use-device-code --allow-no-subscriptions"* ]]
  FAKE_AZ_AUTH=1 run open_pr
  [ "$status" -ne 0 ]
  [[ "$output" == *"dev pr doctor --fix"* ]]
  ! remote_has origin feat/x
}

@test "falha do az ao abrir o PR mostra a causa, o login e o doctor" {
  pushable_remote origin https://dev.azure.com/org/proj/_git/app
  run pr setup --provider azure --remote origin --base main --mode draft
  git -C "$TEST_PROJECT" commit -qam "chore: pr"
  feature_branch
  FAKE_AZ_CREATE_FAIL=1 run open_pr
  [ "$status" -ne 0 ]
  [[ "$output" == *"az: ERROR: AADSTS50173: The provided grant has expired due to it being revoked."* ]]
  [[ "$output" == *"o login do az expirou ou foi revogado"*"az login --use-device-code --allow-no-subscriptions"* ]]
  [[ "$output" == *"dev pr doctor --fix"* ]]
  [[ "$output" == *"o push de feat/x já foi feito"* ]]
}

# Remoto SSH do Azure DevOps num repositório local: o ssh do git é um falso que
# só aceita quando o agente do shell tem uma chave carregada.
denied_remote() {
  local url="${1:-git@ssh.dev.azure.com:v3/org/proj/app}" host
  export BARE="$BATS_TEST_TMPDIR/remote-origin.git"
  export DENIED_MSG="${2:-Permission denied (password,publickey).}"
  git init -q --bare "$BARE"
  remote origin "$url"
  host="${url%%:*}"; host="${host#*@}"
  cat > "$STUBS_BIN/fake-ssh" <<'SSH'
#!/usr/bin/env bash
printf 'ssh %s\n' "$*" >> "$CALLS"
if ! ssh-add -l >/dev/null 2>&1; then
  echo "${*: -2:1}: $DENIED_MSG" >&2
  exit 255
fi
case "${*: -1}" in
  *receive-pack*) exec git receive-pack "$BARE" ;;
  *)              exec git upload-pack "$BARE" ;;
esac
SSH
  chmod +x "$STUBS_BIN/fake-ssh"
  export GIT_SSH_COMMAND="$STUBS_BIN/fake-ssh"
  mkdir -p "$HOME/.ssh"
  printf 'Host %s\n    IdentityFile ~/.ssh/id_test\n    IdentitiesOnly yes\n' "$host" > "$HOME/.ssh/config"
  fake_https_git
}

# git falso para o HTTPS de reserva: com GIT_CONFIG_* no ambiente, registra a
# configuração e a credencial que o git real tira dela, e manda a URL HTTPS para
# o repositório local; com FAKE_HTTPS_DENIED, o HTTPS recusa o login.
fake_https_git() {
  cat > "$STUBS_BIN/git" <<'SH'
#!/usr/bin/env bash
n="${GIT_CONFIG_COUNT:-0}"
(( n > 0 )) || exec /usr/bin/git "$@"
https=""
for (( i = 0; i < n; i++ )); do
  key="GIT_CONFIG_KEY_$i"; value="GIT_CONFIG_VALUE_$i"
  printf 'gitenv %s=%s\n' "${!key}" "${!value}" >> "$CALLS"
  if [[ "${!key}" == url.https://*.insteadOf ]]; then
    https="${!key#url.}"; https="${https%.insteadOf}"
    export "$key=url.$BARE.insteadOf"
  fi
done
printf 'git %s\n' "$*" >> "$CALLS"
if [[ "$https" == https://github.com/* ]]; then
  password="$(printf 'protocol=https\nhost=github.com\n\n' | /usr/bin/git credential fill 2>/dev/null | grep '^password=' || true)"
  printf 'gitcred %s\n' "$password" >> "$CALLS"
fi
if [[ -n "${FAKE_HTTPS_DENIED:-}" && -n "$https" && " $* " =~ \ (push|fetch|ls-remote)\  ]]; then
  echo "fatal: Authentication failed for '$https/'" >&2
  exit 128
fi
exec /usr/bin/git "$@"
SH
  chmod +x "$STUBS_BIN/git"
}

# Impressão da configuração do git da máquina.
git_config_sum() { cat "$HOME/.gitconfig" 2>/dev/null | sha256sum; }

# O base já publicado no remoto local.
publish_base() { git -C "$TEST_PROJECT" push -q "$BATS_TEST_TMPDIR/remote-origin.git" main; }

@test "SSH recusado no Azure DevOps: push por HTTPS com o token do az, sem mudar o git" {
  denied_remote
  ssh-keygen -q -t ed25519 -N segredo -f "$HOME/.ssh/id_test"
  run pr setup --provider azure --remote origin --base main --mode draft
  git -C "$TEST_PROJECT" commit -qam "chore: pr"
  feature_branch
  before="$(git_config_sum)"
  SSH_AUTH_SOCK= run open_pr
  [ "$status" -eq 0 ]
  [[ "$output" == *"o SSH recusou a chave: push por HTTPS, com o login do az"* ]]
  [[ "$output" == *"tem senha e não há agente SSH"* ]]
  [[ "$output" == *"pull request aberto: https://dev.azure.com/org/proj/_git/app/pullrequest/42"* ]]
  git --git-dir="$BARE" rev-parse --verify -q refs/heads/feat/x
  grep -q 'gitenv url.https://dev.azure.com/org/proj/_git/app.insteadOf=git@ssh.dev.azure.com:v3/org/proj/app' "$CALLS"
  grep -q 'gitenv http.https://dev.azure.com/org/.extraheader=Authorization: Bearer aztok' "$CALLS"
  grep -q '^ssh .*BatchMode=yes' "$CALLS"
  ! grep '^git \|^ssh \|^az ' "$CALLS" | grep -q aztok || false
  [ "$(git_config_sum)" == "$before" ]
  ! grep -qiE 'insteadof|extraheader|helper|aztok' "$TEST_PROJECT/.git/config" || false
  [ "$(git -C "$TEST_PROJECT" remote get-url origin)" == git@ssh.dev.azure.com:v3/org/proj/app ]
}

@test "SSH recusado no Azure DevOps com AZURE_DEVOPS_EXT_PAT: o HTTPS usa o PAT" {
  denied_remote
  ssh-keygen -q -t ed25519 -N "" -f "$HOME/.ssh/id_test"
  run pr setup --provider azure --remote origin --base main --mode draft
  git -C "$TEST_PROJECT" commit -qam "chore: pr"
  feature_branch
  AZURE_DEVOPS_EXT_PAT=segredo run open_pr
  [ "$status" -eq 0 ]
  [[ "$output" == *"recusou a chave ~/.ssh/id_test"*"~/.ssh/id_test.pub está cadastrada no azure"* ]]
  grep -q "gitenv http.https://dev.azure.com/org/.extraheader=Authorization: Basic $(printf ':segredo' | base64 -w0)" "$CALLS"
  ! grep -q 'accessToken' "$CALLS" || false
}

@test "SSH recusado no GitHub: push por HTTPS com o helper do gh, sem os helpers do sistema" {
  denied_remote git@github.com:acme/app.git "Permission denied (publickey)."
  git config --global credential.helper '!f() { echo password=sistema; }; f'
  run pr setup --provider github --remote origin --base main --mode draft
  git -C "$TEST_PROJECT" commit -qam "chore: pr"
  feature_branch
  run open_pr
  [ "$status" -eq 0 ]
  [[ "$output" == *"o SSH recusou a chave: push por HTTPS, com o login do gh"* ]]
  [[ "$output" == *"nenhuma chave SSH para github.com"* ]]
  git --git-dir="$BARE" rev-parse --verify -q refs/heads/feat/x
  grep -q 'gitenv url.https://github.com/acme/app.git.insteadOf=git@github.com:acme/app.git' "$CALLS"
  grep -q 'gitenv credential.https://github.com.helper=!gh auth git-credential' "$CALLS"
  grep -q 'gitcred password=ghtok' "$CALLS"
  [ "$(git -C "$TEST_PROJECT" rev-parse --abbrev-ref feat/x@{upstream})" == origin/feat/x ]
}

@test "SSH e HTTPS recusados: para antes do PR, com as duas causas e o doctor" {
  denied_remote
  ssh-keygen -q -t ed25519 -N segredo -f "$HOME/.ssh/id_test"
  run pr setup --provider azure --remote origin --base main --mode auto
  git -C "$TEST_PROJECT" commit -qam "chore: pr"
  feature_branch
  SSH_AUTH_SOCK= FAKE_HTTPS_DENIED=1 run open_pr
  [ "$status" -ne 0 ]
  [[ "$output" == *"tem senha e não há agente SSH"*'eval "$(ssh-agent)" && ssh-add ~/.ssh/id_test'* ]]
  [[ "$output" == *"git: fatal: Authentication failed for 'https://dev.azure.com/org/proj/_git/app/'"* ]]
  [[ "$output" == *"nada foi enviado e o PR não foi aberto"* ]]
  [[ "$output" == *"dev pr doctor --fix"* ]]
  ! grep -q 'az repos pr create' "$CALLS" || false
  ! git --git-dir="$BARE" rev-parse --verify -q refs/heads/feat/x || false
}

@test "auto por HTTPS: renova o token, apaga o branch remoto e atualiza o base pelo HTTPS" {
  denied_remote
  ssh-keygen -q -t ed25519 -N segredo -f "$HOME/.ssh/id_test"
  run pr setup --provider azure --remote origin --base main --mode auto
  git -C "$TEST_PROJECT" commit -qam "chore: pr"
  git -C "$TEST_PROJECT" push -q "$BARE" main
  feature_branch
  SSH_AUTH_SOCK= run open_pr
  [ "$status" -eq 0 ]
  [[ "$output" == *"merge de feat/x em main"* ]]
  [[ "$output" == *"no main, atualizado com origin"* ]]
  ! git --git-dir="$BARE" rev-parse --verify -q refs/heads/feat/x || false
  [ "$(git -C "$TEST_PROJECT" branch --show-current)" == main ]
  grep -q '^git .*push origin --delete feat/x' "$CALLS"
  grep -q '^git .*fetch -q origin main' "$CALLS"
  [ "$(grep -c 'get-access-token .*accessToken' "$CALLS")" -ge 2 ]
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

# --------------------------------------------------------------------- auto

auto_github() {
  pushable_remote origin git@github.com:acme/app.git
  git -C "$TEST_PROJECT" push -q origin main
  run pr setup --provider github --remote origin --base main --mode auto
  git -C "$TEST_PROJECT" commit -qam "chore: pr"
  git -C "$TEST_PROJECT" push -q origin main
  feature_branch
}

@test "auto no GitHub: espera o CI, merge commit, apaga o branch e deixa o main local atualizado" {
  auto_github
  run open_pr
  [ "$status" -eq 0 ]
  grep -q 'gh pr checks 7 --repo acme/app --watch --fail-fast' "$CALLS"
  grep -q 'gh pr merge 7 --repo acme/app --merge' "$CALLS"
  ! grep -q -- '--admin' "$CALLS"
  ! grep -q -- '--draft' "$CALLS"
  [ "$(git -C "$TEST_PROJECT" branch --show-current)" == main ]
  [ -f "$TEST_PROJECT/x.txt" ]
  ! git -C "$TEST_PROJECT" rev-parse --verify -q refs/heads/feat/x
  ! remote_has origin feat/x
  [[ "$output" == *"apagado no remoto e no local"* ]]
}

@test "auto sem CI configurado faz o merge" {
  auto_github
  FAKE_GH_CHECKS=none run open_pr
  [ "$status" -eq 0 ]
  grep -q 'gh pr merge' "$CALLS"
}

@test "auto com CI falhando ou merge recusado para, com o PR aberto e o branch local" {
  auto_github
  FAKE_GH_CHECKS=fail run open_pr
  [ "$status" -ne 0 ]
  [[ "$output" == *"o CI não passou"* ]]
  [[ "$output" == *"https://github.com/acme/app/pull/7"* ]]
  ! grep -q 'gh pr merge' "$CALLS"
  FAKE_GH_MERGE_FAIL=1 run open_pr
  [ "$status" -ne 0 ]
  [[ "$output" == *"recusou o merge"* ]]
  [[ "$output" == *"base branch policy prohibits the merge"* ]]
  [ "$(git -C "$TEST_PROJECT" branch --show-current)" == feat/x ]
  remote_has origin feat/x
}

auto_azure() {
  pushable_remote origin https://dev.azure.com/org/proj/_git/app
  run pr setup --provider azure --remote origin --base main --mode auto
  git -C "$TEST_PROJECT" commit -qam "chore: pr"
  git -C "$TEST_PROJECT" push -q origin main
  feature_branch
}

@test "auto no Azure DevOps: sem políticas, completa com merge commit e apaga o branch" {
  auto_azure
  run open_pr
  [ "$status" -eq 0 ]
  grep -q -- '--draft false' "$CALLS"
  grep -q 'az repos pr update --id 42 --status completed --squash false --delete-source-branch true' "$CALLS"
  ! grep -q -- '--bypass-policy' "$CALLS"
  [ "$(git -C "$TEST_PROJECT" branch --show-current)" == main ]
  [ -f "$TEST_PROJECT/x.txt" ]
}

@test "auto no Azure DevOps para quando a política exige revisor ou recusa o PR" {
  auto_azure
  FAKE_AZ_POLICIES='queued\tMinimum number of reviewers\tTrue\n' run open_pr
  [ "$status" -ne 0 ]
  [[ "$output" == *"exige a aprovação de alguém"* ]]
  ! grep -q 'repos pr update' "$CALLS"
  FAKE_AZ_POLICIES='rejected\tBuild\tTrue\n' run open_pr
  [ "$status" -ne 0 ]
  [[ "$output" == *"recusou o PR"* ]]
  FAKE_AZ_POLICIES='approved\tBuild\tTrue\nqueued\tComment requirements\tFalse\n' run open_pr
  [ "$status" -eq 0 ]
}

# ------------------------------------------------------------------- doctor

# ------------------------------------------------------------------- doctor
@test "dev pr doctor com tudo certo mostra cada item e sai sem erro" {
  pushable_remote origin git@github.com:acme/app.git
  run pr setup --provider github --remote origin --base main --mode draft
  git -C "$TEST_PROJECT" push -q origin main
  run pr doctor
  [ "$status" -eq 0 ]
  [[ "$output" == *"chaves   github · remoto origin · base main · modo draft"* ]]
  [[ "$output" == *"remoto   origin git@github.com:acme/app.git"* ]]
  [[ "$output" == *"gh       instalado"* ]]
  [[ "$output" == *"login    autenticado"* ]]
  [[ "$output" == *"acesso   origin responde; o base main existe"* ]]
  [[ "$output" == *"pronto para o dev pr"* ]]
}

@test "dev pr doctor aponta chaves faltando, login e base ausente, com o comando que resolve" {
  pushable_remote origin https://dev.azure.com/org/proj/_git/app
  run pr doctor
  [ "$status" -ne 0 ]
  [[ "$output" == *"faltam GIT_PROVIDER GIT_REMOTE GIT_BASE PR_MODE"*"dev pr setup"* ]]
  run pr setup --provider azure --remote origin --base main --mode draft
  FAKE_AZ_AUTH=1 run pr doctor
  [ "$status" -ne 0 ]
  [[ "$output" == *"az       instalado"* ]]
  [[ "$output" == *"login    o az está sem login"*"az login --use-device-code --allow-no-subscriptions"* ]]
  [[ "$output" == *"não tem o base main"* ]]
  [[ "$output" == *"para consertar: "*"dev pr doctor --fix"* ]]
}

@test "dev pr doctor com SSH recusado e HTTPS respondendo: pronto por HTTPS, com a causa do SSH" {
  denied_remote
  publish_base
  ssh-keygen -q -t ed25519 -N segredo -f "$HOME/.ssh/id_test"
  run pr setup --provider azure --remote origin --base main --mode draft
  run pr doctor
  [ "$status" -eq 0 ]
  [[ "$output" == *"acesso   origin responde por HTTPS, com o login do az; o base main existe"* ]]
  [[ "$output" == *"tem senha e não há agente SSH"*"ssh-add ~/.ssh/id_test"* ]]
  [[ "$output" == *"pronto para o dev pr"* ]]
}

@test "dev pr doctor com SSH e HTTPS recusados aponta as duas causas, sem pedir senha" {
  denied_remote
  ssh-keygen -q -t ed25519 -N segredo -f "$HOME/.ssh/id_test"
  run pr setup --provider azure --remote origin --base main --mode draft
  FAKE_HTTPS_DENIED=1 run pr doctor
  [ "$status" -ne 0 ]
  [[ "$output" == *"acesso   origin não responde — SSH: git@ssh.dev.azure.com: Permission denied (password,publickey).; HTTPS: fatal: Authentication failed"* ]]
  [[ "$output" == *"tem senha e não há agente SSH"*"ssh-add ~/.ssh/id_test"* ]]
}

@test "dev pr doctor sem login no az não tenta o HTTPS" {
  denied_remote
  ssh-keygen -q -t ed25519 -N segredo -f "$HOME/.ssh/id_test"
  run pr setup --provider azure --remote origin --base main --mode draft
  FAKE_AZ_AUTH=1 run pr doctor
  [ "$status" -ne 0 ]
  [[ "$output" == *"acesso   origin não responde — git: git@ssh.dev.azure.com: Permission denied (password,publickey)."* ]]
  ! grep -q '^gitenv' "$CALLS" || false
}

@test "dev pr e dev pr doctor usam o agente de ~/.ssh/agent.sock quando o do shell não responde" {
  denied_remote
  publish_base
  ssh-keygen -q -t ed25519 -N "" -f "$HOME/.ssh/id_test"
  eval "$(ssh-agent -s -a "$HOME/.ssh/agent.sock")" >/dev/null
  ssh-add -q "$HOME/.ssh/id_test" 2>/dev/null
  unset SSH_AUTH_SOCK
  run pr setup --provider azure --remote origin --base main --mode draft
  git -C "$TEST_PROJECT" commit -qam "chore: pr"
  run pr doctor
  [ "$status" -eq 0 ]
  [[ "$output" == *"acesso   origin responde; o base main existe"* ]]
  feature_branch
  run open_pr
  [ "$status" -eq 0 ]
  git --git-dir="$BARE" rev-parse --verify -q refs/heads/feat/x
}

@test "dev pr doctor --fix sem terminal só confere e indica o terminal" {
  pushable_remote origin git@github.com:acme/app.git
  run pr setup --provider github --remote origin --base main --mode draft
  git -C "$TEST_PROJECT" push -q origin main
  FAKE_GH_AUTH=1 run pr doctor --fix
  [ "$status" -ne 0 ]
  [[ "$output" == *"precisa de um terminal"* ]]
  [[ "$output" == *"! "*"dev pr doctor --fix"* ]]
  ! grep -q 'gh auth login' "$CALLS"
  [ ! -f "$FAKE/gh-login" ]
}

@test "dev pr doctor --fix no terminal grava as chaves, faz o login, sobe o agente, carrega a chave e confere de novo" {
  denied_remote
  publish_base
  ssh-keygen -q -t ed25519 -N segredo -f "$HOME/.ssh/id_test"
  # O ssh-add descarta o que foi digitado antes da pergunta: a senha vem de um askpass.
  printf '#!/usr/bin/env bash\necho segredo\n' > "$STUBS_BIN/askpass"
  chmod +x "$STUBS_BIN/askpass"
  FAKE_AZ_AUTH=1 SSH_ASKPASS="$STUBS_BIN/askpass" SSH_ASKPASS_REQUIRE=force run pr_tty '1\n\n1\n' doctor --fix
  [[ "$output" == *"conserto: "*"dev pr setup"* ]]
  [[ "$output" == *"conserto: az login --use-device-code --allow-no-subscriptions"* ]]
  [[ "$output" == *"agente SSH em ~/.ssh/agent.sock"* ]]
  [[ "$output" == *"CONFERÊNCIA DEPOIS DO --fix"* ]]
  [[ "$output" == *"pronto para o dev pr"* ]]
  [ "$status" -eq 0 ]
  [ "$(conf GIT_PROVIDER)" == 'GIT_PROVIDER="azure"' ]
  [ -f "$FAKE/az-login" ]
  [ -S "$HOME/.ssh/agent.sock" ]
}

@test "dev doctor não confere pull requests: cada doctor no seu contexto" {
  mkdir -p "$DEV_HOME/runtime"
  pushable_remote origin https://dev.azure.com/org/proj/_git/app
  run pr setup --provider azure --remote origin --base main --mode draft
  cd "$TEST_PROJECT"
  FAKE_AZ_AUTH=1 run dev_cmd doctor
  [[ "$output" != *"PULL REQUESTS"* ]]
  [[ "$output" != *"az login"* ]]
}

@test "setup azure marca o az instalado nas ferramentas do dev, uma vez, como um az que já existia" {
  remote origin https://dev.azure.com/org/proj/_git/app
  run pr setup
  [ "$status" -eq 0 ]
  [[ "$output" == *"az marcado nas ferramentas do dev"* ]]
  grep -qx az "$DEV_HOME/claude/selection"
  grep -qx 'preexisting=1' "$DEV_HOME/claude/state/az"
  run pr setup
  [[ "$output" != *"az marcado"* ]]
}

@test "setup github não mexe na seleção do az" {
  remote origin git@github.com:acme/app.git
  run pr setup
  [ "$status" -eq 0 ]
  [ ! -f "$DEV_HOME/claude/state/az" ]
  ! grep -qsx az "$DEV_HOME/claude/selection"
}
