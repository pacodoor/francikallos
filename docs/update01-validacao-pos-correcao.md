# Update 1 — validação após correções

**NO-GO.** Base da revisão `853f146`. Apenas Francikallos-Teste com identidades temporárias, pré-visualização local em memória e bloqueio das integrações externas. Não houve migração, emissão real, envio ou publicação. As flags do ficheiro original permanecem desligadas para emissão e lançamento.

## Evidências

- Os cinco testes Node pedidos e os novos testes de sessão entre separadores e contrato Tally passaram. Os três testes SQL pós-corte passaram com rollback.
- Chrome com flags de transição sobre a BD de teste já em stage2. A consulta de autorização PT precedeu a leitura administrativa. A renovação de sessão expirada funcionou. A sessão persistida sem autorização foi recusada. Remover o PT temporário da lista de autorizados fechou o painel na revalidação. A coexistência SQL legada não foi testada.
- Antes da correção, sair num separador deixava três clientes visíveis noutro. Depois, no Edge e Chrome, a sessão deixou de estar disponível e a lista ficou vazia. No Chrome uma renovação atrasada não repôs o acesso.
- Com flags de corte e lançamento, os clientes A e B só viram os seus treinos. A emissão para o inativo e o acesso cruzado foram recusados. A reemissão invalidou o link anterior. O endereço antigo foi recusado. Trocar de link carregou o cliente correto.
- Revogar antes da prova final não mostrou treinos. Revogar após uma resposta válida em trânsito manteve a vista até à validação seguinte. No Edge a vista estava vazia na verificação ao fim de 5,8 s. Não há revogação instantânea. No Chrome a resposta atrasada 16 s, a falha de transporte e o evento offline limparam o conteúdo. Voltar à rede com acesso válido permitiu recarregar. Os eventos de ciclo de página foram simulados.
- Edge com ecrã móvel emulado. Temporizador, gravação e edição, retoma, score, conclusão idempotente, bloqueio após conclusão, modelo e WhatsApp simulado passaram. Biblioteca com 60 de 71 itens na primeira página, pesquisa e GIF local a pedido. Sem erros JavaScript observados nos fluxos finais.
- Texto inerte com aspas e marcação foi apresentado como texto nas vistas verificadas. Testes de URL, metadados e escape passaram. Não houve auditoria integral de todas as interpolações.
- Adaptador Tally de teste em memória com assinatura sintética, entradas inválidas, alteração e duplicidade. Os dois resultados alimentaram o ensaio SQL de aprovação e associação, incluindo idade e compromisso. O adaptador não verifica o recetor real. Ausência de função Edge no projeto de teste.
- Limpeza confirmada pelas contagens das tabelas e das identidades. Não guardar credenciais, links ou dados reais como evidência.

## Antes de autorizar a publicação

1. Disponibilizar o código do recetor Tally para ensaio isolado e verificar o transporte real de teste, incluindo duplicação concorrente, sem notificações.
2. Rever os restantes contextos HTML e eventos inline. Validar em Android e iPhone físicos, PWA, cache de versões anteriores, GIFs e vídeos com origens controladas.
3. Ensaiar transição completa e recuperação de integrações. Atualizar o backup privado e reconciliar escritas recentes antes de qualquer janela autorizada.
4. Controlar individualmente os estados por emitir, emitido, entregue e confirmado, sem registar chaves. Obter autorização expressa para cada fase.
