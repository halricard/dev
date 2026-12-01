---
description: Estado das ferramentas de IA que o dev instala no Claude Code
allowed-tools: Bash(dev claude status)
---

Saída de `dev claude status`:

!`dev claude status`

Resuma em poucas linhas o que está instalado, o que pede ação manual (login do Context7, login do gh) e o que falta. Para cada item que falta, diga o comando que resolve (por exemplo `dev claude install --component rtk`), sem executá-lo.

Se a saída acima disser que o comando `dev` não foi encontrado, explique que o comando vem do repositório do dev: o `dev install` (ou um link do script `dev` numa pasta do PATH) o deixa disponível.
