---
description: O que o dev claude faz, os comandos dele e os limites
---

Explique ao usuário, em poucas linhas, o `dev claude`:

- `dev claude install` instala as ferramentas de IA na configuração global do Claude Code: este plugin (`dev`), as skills do Matt Pocock, o Impeccable (sem hook), o RTK (binário e hook), as skills de voz do Caveman (sem hook nem MCP), o Context7 (plugin oficial, login OAuth manual), o Playwright MCP (com o Chrome do dev) e o GitHub CLI. `--component a,b` escolhe, `--plan` só mostra.
- `dev claude status` e `dev claude doctor` conferem sem mudar nada.
- `dev claude update` aplica as versões fixadas no `versions.sh` do dev; `dev claude repair` reinstala o que quebrou.
- `dev claude reset` tira plugins, servidores MCP, skills, comandos, agentes, hooks, statusline e o CLAUDE.md global que vieram de outras instalações. Login, sessões, histórico e projetos ficam; o que o dev instalou também.
- `dev claude backup` e `dev claude restore [id]`: todo comando que muda o `~/.claude` faz backup antes, em `~/.dev/claude/backups`.
- `dev claude uninstall` remove o que o dev instalou; binários que já existiam (rtk, gh) ficam.

Limites: o dev não faz login por ninguém, não gera configuração dentro dos projetos e não apaga o `~/.claude`.
