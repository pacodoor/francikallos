# Update 1 — transição de links de cliente
Preparação de 29/12/2026. Não autoriza migração de produção, emissão de links reais, envio de mensagens ou publicação.

## Princípio
O cliente mantém acesso por link, sem login. O novo URL utiliza o fragmento #fc1=<chave aleatória de 64 caracteres hexadecimais>. Só o hash da chave é armazenado. O PT gera uma chave por cliente, copia-a e partilha-a em privado. Gerar outra ou revogar a atual invalida a anterior. Um link emitido não equivale a um link recebido. Quem possuir o novo link tem acesso ao cliente associado; não partilhar publicamente.

O link antigo (?t=...) não é um segredo fiável: as políticas públicas anteriores expõem dados e tokens. O período de coexistência não resolve essa exposição; deve ser tão curto quanto possível e acordado com o PT. A proteção só fica efetiva após o corte de permissões e a verificação de todos os acessos.

## Código candidato
- docs/update01-release-candidate.sql: estrutura privada e RPCs Update 1, chaves hash, autorizações e proteção das conclusões.
- docs/update01-secure-access-stage1-extension.sql: bundle de dados próprios, sincronização, scores, estado/revogação do link pelo PT.
- docs/update01-secure-access-stage2-cutover.sql: elimina as permissões diretas anónimas das tabelas e bloqueia utilizadores autenticados não autorizados; mantém service_role para integrações.
- index.html: três flags, inicialmente FC1_RELEASE_ENABLED=false, FC1_LINKS_ENABLED=false, FC1_LEGACY_ALLOWED=true.

## Evidência e pendências
- PASS no teste SQL do Update 1 anterior: dados fictícios isolados e rollback.
- PASS no teste SQL da extensão de acesso, com dois clientes fictícios: chave antiga/inválida recusada; perfil mínimo; dados próprios e apenas treinos publicados/concluídos; catálogo ativo; score próprio permitido e cruzado recusado; sincronização, último acesso, PT e revogação. A transação foi revertida e a contagem de esquemas persistentes foi zero.
- PASS na compilação da sintaxe JavaScript e nos testes unitários de encaminhamento (mocks): o fragmento seguro prevalece; scores e conclusão usam RPC; ID de outro cliente/fragmento inválido/legado bloqueados no modo de corte; caminho antigo preservado se as flags assim o permitirem.
- PENDENTE: confirmar o resultado do ensaio completo do SQL de corte (execução interrompida e resultado indisponível; a verificação de esquemas confirmou que nada persistiu).
- PENDENTE: validação visual e funcional num ambiente isolado de ponta a ponta, incluindo o Tally, PWA/telemóvel e cache, WhatsApp, aviso PT, histórico, edição de scores, último acesso, recap, vídeos/GIFs, treinos e modelos.
- PENDENTE: auditoria completa de XSS, credenciais em memória e corrida de pedidos de sincronização; verificar que o frontend não mostra dados anteriormente carregados após revogação e que alterações futuras de colunas não expõem dados.
- PASS: cópia/duplicação de prescrições estruturadas, edição atómica e modelos em teste SQL isolado, com dados fictícios e rollback. Ver docs/update01-copy-validation.md. Ainda requer teste integrado e aprovação.
- Não houve migração do esquema real, revogação nem emissão de links reais; branch principal não alterado.

## Sequência proposta (somente após aprovação dos passos de produção)
1. Confirmar commit, backup recuperável e inventário de políticas/grants/integrações reais. Rever diferenças em relação à versão testada. Confirmar allowlist do PT por identidade Auth e validar claims; nunca basear a autorização em tokens antigos.
2. Testar toda a sequência em projeto de teste separado com clientes A/B, incluindo um cliente inativo, formulário Tally fictício, treino em preparação, enviado e concluído. Não utilizar dados reais no ambiente de teste. Validar o teste do corte: anonimato não tem acesso direto às 12 tabelas; authenticated não PT não lê/escreve; PT continua operacional; service_role mantém Tally; chamadas antigas recusadas. Verificar todas as funções/vistas/Storage expostas, não apenas estas tabelas. Pedir validação do PT no browser e no telemóvel.
3. Definir dia de mudança, inventário de clientes ativos e plano individual de entrega (estado emitido/entregue/confirmado). Não enviar links automaticamente nem colocá-los em logs, documentos públicos ou fontes de análise. Preparar apoio para clientes que perderem o link, sem exigir passwords. Fazer alteração coordenada, com janela de manutenção se necessário.
4. Apenas na janela aprovada e depois dos ensaios, aplicar as migrações na ordem indicada: base + extensão + cópias (docs/update01-copy-prescriptions.sql). Verificar RLS e grants. Ativar emissão (FC1_LINKS_ENABLED=true), manter registo individual desligado. Emitir/partilhar as chaves somente com os destinatários corretos. O modo legado ainda representa exposição: não considerar esta fase um estado seguro permanente.
5. Coordenar a publicação do frontend com FC1_LEGACY_ALLOWED=false e a aplicação do SQL stage2. Evitar clientes com versões antigas em cache; assegurar que o manifesto/service worker não perpetuam a página antiga. Testar PT, acesso por link, isolamento A/B, revogação, Tally, dados e regressões depois de cada passo. Antigos links deixam de funcionar; nenhuma ficha, treino ou resultado deve ser eliminado.
6. Só depois de confirmar migração e regressões, fazer validação do Update 1 integrado, cópia/duplicação estruturada e concluir treino. Apresentar proposta de ativação FC1_RELEASE_ENABLED=true ao PT.
7. Monitorizar erros e acessos; em caso de falha preservar os dados e manter o controlo de acesso. Não reabrir automaticamente políticas anónimas nem restaurar tokens inseguros. Preferir corrigir o frontend/RPC seguro ou usar manutenção temporária com acesso PT. Restaurar dados apenas se necessário, de acordo com o plano de recuperação aprovado.

## Adenda — 30/12/2026
A duplicação, cópia entre clientes, cópia de blocos e criação/aplicação de modelos estão implementadas na branch candidata. As cópias têm novas identidades, ficam em preparação, preservam só a prescrição e excluem resultados. A demo está isolada e não usa Supabase ou WhatsApp reais. A publicação principal continua pendente de validação e aprovação.
