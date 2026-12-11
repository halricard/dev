---
description: O que o dev claude faz, os comandos dele e os limites
---

Explique ao usuário, em poucas linhas, o `dev claude`:

- `dev claude install` instala as ferramentas de IA na configuração global do Claude Code. Obrigatórios: este plugin (`dev`, com um bloco curto de instruções no `~/.claude/CLAUDE.md`), o Playwright MCP (com o Chrome do dev) e o GitHub CLI. Opcionais, marcados num menu: o Impeccable (sem hook), o RTK (binário e hook), o Caveman (só as skills de voz, ligado em toda sessão por dois hooks do dev), o Context7 (plugin oficial, login OAuth manual) e o Azure CLI com a extensão azure-devops. Também pergunta o padrão do PR da máquina. `--component a,b` escolhe, `--all` instala todos, `--plan` só mostra.
- `/dev:spec <o que você quer>`: spec-driven enxuto. Mede o tamanho da feature, pergunta as decisões em menus, escreve `.specs/<feature>/spec.md` com critérios EARS e, se preciso, `tasks.md`, aprovados por menu, e executa tarefa a tarefa com `dev lint --changed` e `dev test --changed` (só os testes do que mudou) e um commit cada; no fechamento, as suítes inteiras com `--since <base>`. Num projeto com `dev.conf`, segue sozinho: revisão pelo subagente `dev:reviewer`, em sessão limpa e com o checklist do Moodle ou do WordPress, e pull request pelo `dev pr`. Sem argumento, lista as features em `.specs/` para retomar.
- `dev pr setup` grava no `dev.conf` o provedor (GitHub ou Azure DevOps), o remoto, o base e o modo do PR (`draft`, `ready` ou `auto`, que espera o CI, faz o merge e atualiza o base local); `dev pr` faz o push e abre o PR; `dev pr doctor` confere o que o PR precisa (ferramenta, login, acesso por HTTPS), e `dev pr doctor --fix`, num terminal, conserta. Login: `gh auth login`; no Azure DevOps, `az login --use-device-code --allow-no-subscriptions`.
- `dev claude status` e `dev claude doctor` conferem sem mudar nada.
- `dev claude update` aplica as versões fixadas no `versions.sh` do dev; `dev claude repair` reinstala o que quebrou.
- `dev claude outdated` mostra as versões fixadas atrás da última publicada; `dev claude upgrade <id>[@versão]` troca a versão fixada no `versions.sh` (sem `@versão`, a última; sem `id`, todos os instalados), instala e mostra o diff para commitar. Não rode o atualizador da própria ferramenta (como `npx impeccable update`): ele sai da versão fixada.
- `dev claude reset` tira plugins, servidores MCP, skills, comandos, agentes, hooks, statusline e o CLAUDE.md global que vieram de outras instalações. Login, sessões, histórico e projetos ficam; o que o dev instalou também.
- `dev claude backup` e `dev claude restore [id]`: todo comando que muda o `~/.claude` faz backup antes, em `~/.dev/claude/backups`.
- `dev claude init`, dentro de um projeto, grava no `.gitignore` o que vai para o git e o que fica local, e conduz o `/init` e o `/impeccable init`, um de cada vez, conferindo cada um.
- `dev claude uninstall` remove o que o dev instalou; binários que já existiam (rtk, gh) ficam.

Limites: o dev não faz login por ninguém, não aprova o próprio PR nem contorna proteção de branch, não gera configuração de IA dentro dos projetos e não apaga o `~/.claude`.
