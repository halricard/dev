# Tarefas: fluxo amarrado do /dev:spec até o pull request
**Status**: concluída (2026-12-03) · aprovada (2026-12-03) - "Aprovar"

- [x] T1 Menu de marcação `choose_many` em `lib/common.sh` e seleção gravada (`CLAUDE_REQUIRED`, `CLAUDE_OPTIONAL`, `~/.dev/claude/selection`, migração pelo estado, `--all`, `--component` no install e no uninstall) · critérios C2, C4, C5 · depende de: - · gate: `./tools/test.sh tests/claude.bats`
- [x] T2 Install com o menu dos opcionais; `status`, `doctor` e `update` com "não selecionado" fora do próximo passo · critérios C1, C3 · depende de: T1 · gate: `./tools/test.sh tests/claude.bats`
- [x] T3 Bloco do `CLAUDE.md` gerado pela seleção · critérios C6 · depende de: T1 · gate: `./tools/test.sh tests/claude.bats`
- [x] T4 Componente `az` (`lib/claude/az.sh`): install, check com extensão e login, update, remove · critérios C7, C8, C9 · depende de: T1 · gate: `./tools/test.sh tests/claude.bats`
- [x] T5 Padrão do PR da máquina no install (`~/.dev/config`), `azure` seleciona o `az` · critérios C10, C11 · depende de: T2, T4 · gate: `./tools/test.sh tests/claude.bats`
- [x] T6 `lib/pr.sh` e `dev pr setup`: resolução das chaves, detecção pelos remotos, menus, flags, validação · critérios C12, C13, C14, C15, C17 · depende de: - · gate: `./tools/test.sh tests/pr.bats`
- [x] T7 `dev pr` em `draft` e `ready` no GitHub e no Azure: checagens antes do push, PR existente, corpo cortado no Azure · critérios C16, C18, C19, C20, C23 · depende de: T6 · gate: `./tools/test.sh tests/pr.bats`
- [x] T8 Modo `auto`: espera do CI (`PR_WAIT`), merge commit, branch apagado, base atualizado, paradas sem bypass · critérios C21, C22 · depende de: T7 · gate: `./tools/test.sh tests/pr.bats`
- [x] T9 `dev doctor` do projeto confere a ferramenta do provedor · critérios C24 · depende de: T7 · gate: `./tools/test.sh tests/pr.bats`
- [x] T10 Agente `reviewer` do plugin, skill `spec` (allowed-tools, menus, branch, review, PR, retomada, sem `dev.conf`), `plugin.json` 0.3.0; conferir a regra do `allowed-tools` com a reescrita do RTK · critérios C25, C26, C27, C28, C29, C30, C31 · depende de: T7 · gate: `./tools/test.sh tests/claude.bats`
- [x] T11 Ajudas (`dev help`, `dev pr --help`, `dev claude help`, `commands/help.md`), `README.md`, `USERGUIDE.html` e `CLAUDE.md` com a seleção, o `dev pr` e o login do Azure DevOps · critérios C32, C33 · depende de: T1–T10 · gate: `./tools/check.sh`
- [x] T12 `dev pr doctor` (chaves, remoto, ferramenta, login, acesso, base), diagnóstico da chave SSH, agente em `~/.ssh/agent.sock`, causa do push recusado e indicação do doctor no `dev pr` · critérios C35, C36, C39, C40, C41 · depende de: - · gate: `./tools/test.sh tests/pr.bats`
- [x] T13 `--fix` num terminal (setup, install, login, agente e `ssh-add`) e só conferência sem terminal; `dev doctor` sem a seção de PR · critérios C37, C38, C42 · depende de: T12 · gate: `./tools/test.sh tests/pr.bats`
- [x] T14 Ajudas (`dev pr --help`, `dev help`), `README.md`, `USERGUIDE.html` e `CLAUDE.md` · critérios C35, C37 · depende de: T12, T13 · gate: `./tools/check.sh`
