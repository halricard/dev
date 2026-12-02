# Tarefas
**Status**: aprovadas (2026-12-02) - "pode implementar."

- [x] T1 Versões na origem: `lib/claude_versions.sh` com variável, última, existe, gravação no versions.sh e sha256 do rtk; `curl` falso nos testes · critérios C1, C2, C5 · depende de: - · gate: `./tools/test.sh tests/claude.bats`
- [x] T2 `dev claude outdated` · critérios C10, C11 · depende de: T1 · gate: `./tools/test.sh tests/claude.bats`
- [x] T3 `dev claude upgrade` com plano, confirmação, backup, rollback e resumo · critérios C1-C9, C11 · depende de: T1 · gate: `./tools/test.sh tests/claude.bats`
- [x] T4 Ajuda, README, help.md do plugin e CLAUDE.md · critérios C12 · depende de: T2, T3 · gate: `./tools/check.sh` (tudo verde, menos o teste 5 do tests/plugins.bats, que também não roda na main: ver spec)
