# Update 01 — registo individual integrado (teste)

**Não publicar / não fundir este ramo na produção.** `registo-integrado-teste.html` é uma cópia da interface atual com dados fictícios exclusivos do navegador. Não contém URL ou chave do Supabase de produção, tem política connect-src none e bloqueia ações externas.

## Teste
- Vista PT: abrir Treino 12 → Bloco 1 → Editar registos previstos; configurar campos, guardar.
- Vista cliente: abrir o treino; guardar uma série, editar, confirmar contagem e score; voltar à vista PT e confirmar os resultados.
- Repor teste elimina apenas os dados fictícios deste navegador.

## Antes de publicar
- `docs/update01-secure-schema-draft.sql` é uma proposta, não uma migração aplicada. Validar num ambiente isolado, incluindo tentativas de acesso com chave errada, cliente distinto, cliente inativo, PT não autorizado, treino concluído e escrita concorrente. Confirmar advisors, constraints e privilégios.
- Provisão explícita do PT autorizado. Chave privada individual independente de credenciais legadas, hash guardado apenas no esquema privado; o link continua a abrir a APP sem login. Revogar/renovar só após aprovação. Nunca colocar chaves em código, logs ou URLs públicas; transportar a chave de detalhe no fragmento do link e não no query string. Rever proteção dos acessos anteriores antes de lançar.
- Integrar adapter RPC real no index apenas depois de validar a base de dados. Rever duplicação e modelos antes de disponibilizar detalhes nos treinos reais. A versão de teste atual é local e não comprova gravação no Supabase.
