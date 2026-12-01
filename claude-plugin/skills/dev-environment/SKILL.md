---
name: dev-environment
description: Como rodar comandos num projeto servido pelo dev (há um dev.conf na raiz) — PHP, Composer, Node, WP-CLI, testes, lint, logs e banco pelo comando dev, nunca pelos binários do sistema.
---

# Projetos do dev

Um projeto com `dev.conf` na raiz roda no ambiente do dev: PHP, nginx, MySQL e Node próprios, em `~/.dev`. Os binários do sistema não são os do projeto.

- Comandos com PHP, Composer, Node ou WP-CLI: `dev exec <comando>` (por exemplo `dev exec composer install`, `dev exec php artisan migrate`, `dev exec wp plugin list`).
- Testes: `dev test` lista as suítes; `dev test <suíte> [args]` roda (phpunit, behat, pest, dusk…).
- Lint: `dev lint --changed` nos arquivos alterados; `dev lint --fix` corrige.
- Erros: `dev logs`. Banco: `dev db query "SQL"`.
- Site: `https://<projeto>.localhost`; o das suítes que pedem site separado: `https://test.<projeto>.localhost`.

Não rode `dev down`, `dev destroy`, `dev restore` nem `dev db import` sem o usuário pedir: eles tiram o site do ar ou substituem dados.
