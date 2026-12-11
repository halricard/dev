# Checklist do Moodle

O que o moodle-cs e os testes não pegam. Confira só o que o diff toca.

- Versão: mudou `db/install.xml`, `db/access.php`, `db/services.php`, `db/events.php`, `db/caches.php`, `db/tasks.php` ou `db/messages.php` e o `version.php` não subiu.
- Upgrade: tabela ou campo novo no `db/install.xml` sem o passo no `db/upgrade.php`, com `upgrade_plugin_savepoint` na versão nova.
- Acesso: página nova sem `require_login` e `require_capability` no contexto certo; função externa sem `validate_context` e a capability; ação que muda dado sem `require_sesskey` ou `confirm_sesskey`.
- Entrada: parâmetro sem `optional_param` ou `required_param` com o `PARAM_*` mais estrito; leitura direta de `$_GET`, `$_POST` ou `$_REQUEST`.
- Saída: texto vindo do usuário sem `format_string`, `format_text` ou `s()`; Mustache com `{{{ }}}` em dado do usuário.
- Banco: SQL montado com dado do usuário em vez de placeholders da DML (`$DB`).
- Strings: `get_string` nova sem a chave em `lang/en/<componente>.php`; texto fixo na interface.
- Privacidade: dado pessoal guardado sem o provider em `classes/privacy/provider.php` (ou o `null_provider`, quando não guarda).
- JavaScript: mudou `amd/src/` e o `amd/build/` não veio no mesmo diff.
- Backup: tabela nova com dado de curso ou atividade num plugin que já tem backup e restore, sem cobri-la neles.
