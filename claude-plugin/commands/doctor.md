---
description: Diagnóstico do Claude Code e das ferramentas de IA do dev, com os comandos de correção
allowed-tools: Bash(dev claude doctor)
---

Saída de `dev claude doctor`:

!`dev claude doctor`

Explique os problemas encontrados, do mais grave ao menos grave, e indique para cada um o comando que corrige. Não execute nenhuma correção: `dev claude repair`, `dev claude reset`, `dev claude uninstall` e qualquer comando com `sudo` mudam a máquina e ficam para o usuário rodar no terminal. Login (Context7, gh) é sempre manual.

Se a saída acima disser que o comando `dev` não foi encontrado, explique que o comando vem do repositório do dev: o `dev install` (ou um link do script `dev` numa pasta do PATH) o deixa disponível.
