# Update 1 — validação de cópias (30/12/2026)
Branch candidata: feat/update-01-transicao-links. Sem publicação na APP principal.
## Resultado dos ensaios
- PostgreSQL: PASS numa transação com esquemas isolados, tabelas clonadas sem linhas reais, clientes e PT fictícios e rollback. Contagem de esquemas persistentes: 0.
- Testes: duplicar treino concluído para o próprio ou outro cliente; preservar prescrição e renovar IDs; ausência de logs, scores e conclusões; preservar histórico original; acrescentar bloco a rascunho; recusar destino concluído/inativo; guardar/aplicar modelo; rollback se segundo bloco inválido; editar rascunho sem chave; impedir envio de treino estruturado até emitir chave; bloquear funções a não-PT e anónimo.
- JavaScript: node --check no candidato e scripts da demo; teste mock de duplicação, blocos, modelos e edição: PASS.
- Preview: https://francikallos-11y0g9kvs-francisco-pinto-s-projects.vercel.app/ — HTTP 200, flags de teste, CSP connect-src 'none', dados fictícios, sem URL Supabase real, sem envio de mensagens. O HTML está separado da branch de produção.
## Decisões
- Cópias novas em preparação; adicionar bloco somente a treino em preparação. Copiar de um treino concluído não altera o histórico.
- Prescrição de carga/tempo/reps/descanso permanece; valores registados pelo cliente não. Notas escritas pelo PT são parte da prescrição e devem ser revistas ao copiar entre clientes.
- Rascunho pode ser preparado sem link seguro; enviar treino estruturado exige chave ativa.
- Edição atómica conserva identidade, planos e resultados; não remove blocos com planos ou scores.
## Antes de ativar
Validar interação no preview com PT e teste integrado num projeto de base de dados separado; auditar permissões e regressões, fazer backup e definir transição dos links, aprovação da publicação. Aplicar base + extensão + cópias em sequência antes da ativação; corte de acesso antigo apenas na transição aprovada. Não houve migração da produção.
