# Update 1 — revisão de contextos HTML e eventos (02/01/2027)

**NO-GO. Não publicar.** Base validada no relatório Codex: `6f0f3e707938579f78b6021a6bd4a96e958308f0`. O relatório do Codex confirma HTTP Tally QA nos dois modos, persistência e limpeza; não constitui validação da entrega pela plataforma Tally real nem da função de produção. Nenhum novo ensaio HTTP ou mudança Supabase/Tally foi realizado nesta ronda.

## Revisão de renderização

Revistos os pontos de escrita HTML do index: 76 ocorrências de innerHTML/outerHTML/insertAdjacentHTML (incluindo conteúdos estáticos, limpar painéis e chamadas repetidas). Revistos os geradores que alimentam os blocos: dashboard e lista de clientes, ficha e avaliações, calendário/treinos, evolução e SVG, modelos e cópia, vídeos/GIFs, biblioteca/pesquisa/picker, recap, cliente e feedback, scores, temporizadores e FC1. A contagem de ocorrências não equivale a uma contagem de vulnerabilidades. Os identificadores em vários destes fluxos são tipicamente controlados pela base de dados; os ensaios de identificadores sintéticos adversos não demonstram por si só exploração remota.

- Identificadores dinâmicos usados em eventos HTML: 51 utilizações de `eventString` para proteger o contexto duplo (literal JS e atributo HTML). Mantidos os eventos estáticos e índices gerados localmente. Atributos ID e opções com valores da base de dados passam por `escAttr`.
- Scores do cliente: removida a construção anterior de atributos sem aspas; formulário e botões Guardar/Editar renderizados por `clientScoreBlockHtml`, com argumentos JS serializados e atributos HTML codificados. Sem alteração de APIs ou lógica de pontuação.
- FC1: plano/logs recebidos validados antes de utilização; contagens/descanso/números de série escapados, argumentos dos botões serializados, respostas de guardar verificadas antes de apresentar o resultado. O SQL existente já exige as propriedades do plano e intervalos numéricos; esta ronda reforça também a fronteira no navegador.
- `jsStr` passa a preservar CR/LF, aspas, barras e separadores Unicode, sem inserir código. O mapa de etiquetas de tipo de vídeo não consulta propriedades herdadas.
- A proteção de texto, media, URLs, temporizadores e feedback das rondas anteriores foi preservada.

Referência de desenho: https://cheatsheetseries.owasp.org/cheatsheets/Cross_Site_Scripting_Prevention_Cheat_Sheet.html — usar codificação adequada ao contexto; evitar dados em código inline onde possível. A substituição estrutural de todos os eventos inline por listeners e uma CSP sem unsafe-inline é trabalho separado que exige ensaio de regressão e não foi feito nesta ronda.

## Resultados

10 suites Node executadas e aprovadas (9 anteriores + `test_xss_contexts.cjs`). O novo ensaio usa HTMLParser e funções reais de renderização em VM local com stubs inofensivos; confirma argumentos inalterados nos botões Guardar/Editar score, iniciar/reset timer, reprodução/edição/remoção vídeo; rejeita plano/log malformado e aceita plano válido. Não houve tentativa de exploração de ambiente real. Os testes de metadados e temporizadores anteriores foram adaptados apenas para importar o novo helper.

A execução de `test_integrated_browser.py` foi tentada, mas o executável `/usr/lib/chromium/chromium` não estava disponível neste ambiente. **Repetição do navegador necessária** no Codex/Desktop (Edge/Chrome, com dados fictícios). Não certificar auditoria XSS completa nem afirmar nova validação de regressão em navegador até a concluir. Verificar no browser os restantes contextos e todos os cliques afectados; incluir scores criar/editar (incluindo anteriores), temporizadores, modelos/cópia, biblioteca, vídeos, ficha e avaliação pendente, links e FC1 (guardar, editar, retomar, completar).

## PWA e preparação operacional

Não se identificou manifesto associado nem registo de service worker no index candidato. Um atalho/ecrã principal não comprova instalação/atualização PWA. Validar o que a versão atual suporta fisicamente (Android e iPhone), sem prometer cache offline. Não adicionar cache de dados pessoais, links, credenciais, fichas ou treinos; o futuro modo offline necessita de um desenho de autorização compatível com revogação. Referência: https://developer.mozilla.org/en-US/docs/Web/Progressive_web_apps/Guides/Making_PWAs_installable .

Sugestão de âmbito a confirmar com o PT: lançamento do Update 1 como web app online e conservar o PWA completo/modo offline para fase dedicada, se os atalhos e utilização móvel existentes forem suficientes. Se PWA efetiva for requisito para o Update 1, manter NO-GO e planear manifesto/instalação em separado. Não migrar a função Tally de produção para HMAC sem validar entrega nativa Tally, recuperação e autorização. Ensaio integral de transição, integrações externas e plano individual de novos links ainda pendentes; backup cifrado atualizado e autorização explícita antes de publicação.

Não alterados: main, base de dados de produção ou teste, função Edge, webhook, segredos, links, mensagens, configuração Vercel. Flags de release/link mantidas desligadas, legado mantido para preparação. Sem publicação. Não substituir o backup validado localmente; atualizar ambos os destinos cifrados imediatamente antes do corte autorizado.
