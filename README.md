# Biovibe Peptides — Compra Coletiva

Interface inicial da plataforma de compra coletiva Biovibe Peptides.

## Estrutura

- `index.html` — página inicial, catálogo demonstrativo e modais de acesso.
- `assets/css/styles.css` — identidade visual responsiva.
- `assets/js/app.js` — catálogo dummy, filtros, busca e interações da interface.
- `.github/workflows/pages.yml` — publicação automática no GitHub Pages.

## Publicação

1. No GitHub, acesse **Settings → Pages**.
2. Em **Build and deployment**, selecione **GitHub Actions**.
3. Faça push na branch `main`; o workflow publicará o site automaticamente.

## Próximas etapas

- Conectar catálogo ao Supabase.
- Implementar autenticação real e perfis.
- Criar grupos e produtos no painel administrativo.
- Implementar seleção de produtos e quantidades por participante.

## Observação

Os produtos e preços atuais são fictícios e servem somente para demonstrar a interface. Login, cadastro e seleção ainda não persistem dados.