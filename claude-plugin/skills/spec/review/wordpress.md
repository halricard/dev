# Checklist do WordPress

O que o WPCS e os testes não pegam. Confira só o que o diff toca.

- Acesso: ação de admin, AJAX, `admin-post` ou formulário sem `current_user_can` com a capability certa e sem nonce (`wp_verify_nonce`, `check_admin_referer` ou `check_ajax_referer`).
- REST: rota nova sem `permission_callback` real (`__return_true` só em leitura pública) ou sem `sanitize_callback` e `validate_callback` nos `args`.
- Entrada: `$_GET`, `$_POST` ou `$_REQUEST` sem `wp_unslash` e um `sanitize_*`.
- Saída: dado sem `esc_html`, `esc_attr`, `esc_url` ou `wp_kses_post` no ponto em que sai.
- Banco: consulta com variável fora do `$wpdb->prepare`; tabela própria sem `dbDelta` e sem a versão dela numa option.
- i18n: string nova sem o text domain do plugin ou do tema.
- Ciclo de vida: o que o plugin cria (options, tabelas, cron, papéis) sem limpeza no `uninstall.php`; evento de cron agendado sem `wp_next_scheduled` antes e sem desagendar na desativação.
- Options: option grande ou pouco lida com `autoload` ligado.
- Assets: script ou estilo sem versão e dependências no `wp_enqueue_*`, ou carregado em toda tela.
