# funcoes/ — as funções automáticas (Supabase Edge Functions)

São os programas que rodam no servidor, fora da tela: os robôs que leem o DJEN e o
DataJud, o aviso de prazos por e-mail, os backups, a agenda para o Google, a leitura de
documentos e extratos e a redação de minutas.

Cada arquivo aqui é o `index.ts` da função de mesmo nome no Supabase
(Edge Functions → nome da função → Code). Ex.: `robo-djen.ts` é o código da função
`robo-djen`.

## Como restaurar uma função

Supabase → Edge Functions → **Deploy a new function → Via Editor**, com o mesmo nome,
colando o conteúdo do arquivo. Ou, pela linha de comando, criar
`supabase/functions/<nome>/index.ts` com o conteúdo e rodar `supabase functions deploy <nome>`.

## O robô do DataJud e o 429

Medido em 08/11/2026, à 1h da manhã. O robô pede um lote de 60 processos e a API pública do
CNJ responde **HTTP 429 — requisições demais** em quase todos, ou simplesmente não responde.
Conferido também por fora, chamando a API direto: 429 na primeira tentativa, e nenhuma
resposta em 20 segundos nas duas seguintes. O gargalo é do CNJ, não daqui.

Isso vinha acontecendo havia muito tempo, sem aparecer: no Deno o `fetch` não tem prazo
padrão, então o processo cuja resposta não voltava segurava o laço até a plataforma matar a
função — e quem é morto não devolve relatório. O sintoma visível era `546` no registro e
1 ou 2 processos sincronizados por rodada, de 60 pedidos.

O que foi feito: prazo de 8 s por consulta, e a rodada para sozinha aos 110 s e devolve
`parou_por_tempo`, `segundos` e a lista de erros. Não acelera nada — **mostra**. Sem isso,
nada disto seria descoberto.

O que ainda dá para fazer: ao levar 429, o robô espera 300 ms e desiste daquele processo.
O certo é recuar e tentar o mesmo de novo (2 s, 4 s, 8 s), para aproveitar a brecha quando
a API abrir, em vez de queimar a janela batendo em porta fechada. E pedir menos: 290
processos por dia é mais do que o escritório precisa olhar.

## Quem pode chamar cada função

*Conferido em 07/11/2026, nas três direções, nas onze funções implantadas.*

- Só com a **chave pública** (a que está escrita na página, ao alcance de qualquer um):
  **403** nas onze — `robo-djen`, `robo-datajud`, `robo-previdencia`, `aviso-prazos`,
  `backup-semanal`, `registrar-achado`, `gerar-documento`, `minutar-peca`,
  `absorver-peca`, `custo-api` e `redigir-informativo`.
- **Exatamente como o agendador chama** (chave pública no `apikey` e `?chave=` com o
  `robo_token`): passa, e a função segue para o que ela faz.
- **Chave errada, do mesmo tamanho**: 403. **Sem chave e sem login**: 403.
  **Com o login do escritório**: passa.

Antes de trocar cada função, conferi que o código implantado era, byte a byte, o mesmo do
repositório — tamanho, número de linhas e soma de verificação. Nenhuma tinha edição feita
direto no painel.

Toda função que responde com a **chave de serviço** (que ignora a RLS) confere quem está
pedindo, por `doEscritorio(req)`. Passam três:

1. a própria chave de serviço no `Authorization`;
2. um login do escritório — alguém com linha ativa em `usuario`;
3. a **chave dos robôs**, em `?chave=` ou no cabeçalho `x-chave-robo`: é o
   `escritorio.robo_token`, criado pelo banco em `banco/46_chave_dos_robos.sql`. As tarefas
   do `pg_cron` a leem no momento da chamada. O valor não está em lugar nenhum fora do banco.

Quem não passa recebe `403 acesso restrito ao escritório`.

Têm conferência própria, e por isso ficaram como estavam: `backup-diario` (token na URL,
conferido contra `escritorio.backup_token`), `agenda-ics` e `google-sync` (`agenda_token`),
`google-oauth` (nonce guardado no banco), `whatsapp-bot` (segredo no endereço do webhook,
comparado em tempo constante), `convidar-membro` (exige perfil titular) e `nota-fiscal`.

**Google Agenda, desde 03/12/2026:** `google-oauth` só deixa conectar quem tem linha ativa em
`usuario`, e grava o escritório dessa linha (antes bastava estar logado, e o vínculo ia para o
primeiro escritório da tabela). `google-sync` lê prazos, eventos e prescrições só do escritório
da conta, e pula a conta cujo dono saiu da equipe ou foi desativado — pela chave de serviço, sem
esse filtro, qualquer Google conectado (família, parceira) recebia a agenda inteira.

**`google-sync`, desde 18/12/2026:** aceita também a chave dos robôs (`x-chave-robo`, conferida
contra `escritorio.robo_token`) e sincroniza as contas ativas desse escritório. É com ela que o
agendador do banco a chama a cada 15 minutos (banco/92). Antes não havia agendamento, e a agenda
só ia para o Google no botão "Sincronizar agora".

**`whatsapp-bot`, desde 03/12/2026:** o `funcoes/whatsapp-bot.ts` do repositório era a versão de
setembro; a que estava no Supabase era a de 05/11 (vigia do lead parado, medição do clique do
anúncio, transcrição de áudio), mantida numa pasta de trabalho fora do Git. A de novembro é a que
vale e agora está aqui, com o modelo padrão no Opus 5.5. As migrações dela ficaram em
`banco/bot-whatsapp/`. Além do webhook do Z-API, ela responde ao relógio do banco
(`?vigia=`, segredo `vigia_segredo` no cofre), a cada 15 minutos. Ao implantar pelo editor do
painel, confira os acentos depois: a cópia anterior entrou com o UTF-8 lido como MacRoman
("—" virava "‚Äî"), e isso chegava aos e-mails e às mensagens ao cliente.

**`whatsapp-bot`, trilha previdenciária (03/12/2026):** a assistente passou a triar também
benefício do INSS (BPC/LOAS, auxílio por incapacidade, aposentadoria, salário-maternidade,
pensão por morte). Depende do `banco/88_triagem_previdenciaria_whatsapp.sql`, que cria o modelo
de ficha para onde a ficha é trocada quando a área vira "Previdenciário". Quem pode chamá-la não
muda. Caso previdenciário **não é agendado sozinho**: a triagem vai inteira e o Dr. Breno recebe
o e-mail. Para ela passar a oferecer horários também nesses casos, cadastre o segredo
`BOT_AGENDA_PREV` com o valor `sim` (sem publicar de novo).

**`robo-datajud`, desde 03/12/2026:** depende da coluna `processo.datajud_tentativa_em`
(`banco/89`). A fila anda pela última tentativa, não pelo último sucesso, e são três consultas de
cada vez, uma tentativa por processo. Quem pode chamá-lo não muda.

`migrar-08` foi apagada do repositório em 03/12/2026: rodava DDL sem conferir ninguém e
devolvia o `agenda_token`. Se ainda existir no Supabase, apagar lá também.

`consulta-meet` também tem conferência própria, e desde a parceria ela tem duas portas: aceita
um login ativo em `usuario` **ou** um membro ativo de parceria ativa — **implantada assim no
Supabase em 09/11/2026**, e conferida marcando uma consulta por vídeo pela porta da parceria: a
sala saiu em seis segundos, o evento foi para o Google com o vínculo gravado, e remarcar manteve
a mesma sala. (O teste foi com o login do escritório; a segunda porta só se prova de verdade
quando a parceira entrar.) O do escritório só mexe em
evento do escritório dele; o da parceria, só em evento carimbado com a parceria dele. A sala
nasce na conta do Google do escritório, que é a única que existe — a consulta é do escritório,
marcada a quatro mãos. Ninguém ganha acesso à agenda por isso: ganha o direito de pedir a sala
de um compromisso que já é seu.

`painel` não precisa: é só a casca HTML, e todo dado dela vem com a sessão de quem abriu.

`ler-documento`, `ler-extrato` e `ler-bancario` **não** usam a chave de serviço — rodam com o login de quem
chamou, então a RLS vale. Aceitam qualquer login válido de propósito, porque a área da casa
(`familia/`) usa o `ler-extrato`. O que elas expõem a um convidado não é dado, é gasto de
API; se isso incomodar, o caminho é um teto de gasto na Anthropic, não uma trava aqui.

`ler-bancario` (módulo Bancário) lê o Extrato de Empréstimos e o Histórico de Créditos do INSS,
contratos e trilhas de assinatura eletrônica; devolve a leitura e não grava nada — quem grava
é a tela, depois de o advogado conferir. Aceita qualquer login válido, como as outras duas.

`media-bacen` (módulo Bancário, revisional de juros) devolve a taxa média mensal de uma série
do SGS do Banco Central num mês (`{ serie, mes: 'AAAA-MM' }`). Também roda com o login de quem
chamou, sem chave de serviço: lê e grava só a tabela `banc_media`, que é dado público do Bacen
(cache, igual para qualquer escritório). Aceita qualquer login válido; não usa segredo nenhum.
O endereço do Bacen é fixo no código — a série e o mês são validados como números.
Com `{ serie, ultima: true }` devolve o último mês já divulgado — é o que alimenta o painel
"Taxa média atual do Bacen" na lista do Bancário, que pergunta de novo quando a leitura tem mais de 12 horas.

Para chamar uma função protegida à mão, use a sessão do escritório (o `access_token` do
login) no `Authorization`. A chave pública da página **não** serve mais para isso.

## Segredos

Nenhuma chave está escrita no código: todas são lidas de variáveis de ambiente
(`Deno.env.get(...)`). Na restauração, elas precisam estar em
Supabase → Edge Functions → **Secrets**:

- `ANTHROPIC_API_KEY`, `ANTHROPIC_ADMIN_KEY`
- `RESEND_API_KEY`, `ALERTA_EMAIL_DE`, `ALERTA_EMAIL_PARA`
- `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET`
- ~~`DATAJUD_API_KEY`~~ — **não existe e não precisa existir.** No DataJud público do CNJ a
  chave é uma só, divulgada na documentação e igual para todo mundo; ela já está escrita no
  `robo-datajud.ts`. Não há chave privada para pedir, e por isso a fila é compartilhada com
  o país inteiro — ver a seção sobre o 429, abaixo.
- `NFSE_CERT_PFX_B64`, `NFSE_CERT_SENHA` — certificado A1 do escritório para a nota fiscal (ver abaixo)
- `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`, `SUPABASE_DB_URL`
  (estas quatro o Supabase preenche sozinho)

Os valores nunca vêm para este repositório, que é público.

## Nota fiscal (função `nota-fiscal`)

Emite NFS-e direto no Emissor Nacional (Sefin Nacional), assinando com o certificado
A1 do escritório. Regras de preenchimento e fontes: `fiscal/guia-nfse-advocacia.md`.

**Instalar, na ordem:**

1. **Banco** — Supabase → SQL Editor → rodar `banco/30_notas_fiscais.sql`.
2. **Certificado** — no Mac, transformar o `.pfx` em texto e copiar:
   `base64 -i certificado.pfx | pbcopy`
   Supabase → Edge Functions → Secrets: `NFSE_CERT_PFX_B64` = (colar) e
   `NFSE_CERT_SENHA` = a senha do certificado. O arquivo e a senha nunca vêm para cá.
3. **Função** — Deploy a new function → Via Editor, nome `nota-fiscal`, colando
   `funcoes/nota-fiscal.ts`. Deixe "Verify JWT" ligado.
4. **Tela** — publicar o `index.html`. O menu ganha *Escritório → Notas fiscais*.
5. **Testar** — em Notas fiscais → Configuração, *Testar certificado e conexão*. Depois,
   emitir uma nota no modo de teste (produção restrita), que não tem valor fiscal.
   Só então o titular troca o ambiente para Produção.

**Se o teste de conexão falhar sem resposta (erro de rede):** a API do governo exige
TLS mútuo (a conexão se identifica com o certificado). Há relato (set/2026) de que o
runtime do Supabase passou a derrubar a função ao usar certificado de cliente. A
função já entrega a chave no formato PKCS#8, que é a correção indicada. Se ainda
assim falhar, o plano B é um pequeno repasse (Cloudflare Worker com certificado mTLS)
só para a chamada ao governo; a assinatura continua aqui.

**Quando renovar o certificado** (vale 1 ano): repetir o passo 2 com o novo `.pfx`.

## Manter atualizado

Quando uma função for alterada no Supabase, o arquivo correspondente aqui deve ser
substituído na mesma hora — senão a cópia envelhece sem ninguém perceber.

## Robô da previdência (função `robo-previdencia`)

Alimenta a base de conhecimento do módulo Previdenciário (Previdenciário → Base). Toda
segunda às 7h lê o Diário Oficial (instruções normativas do INSS, portarias DIRBEN,
interministeriais e conjuntas, leis, decretos e MPs), o banco de precedentes do CNJ
(temas e súmulas do STF, STJ, TNU, TRF1 e TRF5), o INPC do IBGE e as notícias da TNU no
CJF. Tudo vira sugestão na fila `prev_atualizacao`; nada muda a base nem as tabelas de
cálculo sem a decisão do titular na tela. Não usa chave nem IA: só fontes públicas.

**Instalar:**

1. **Banco** — Supabase → SQL Editor → rodar `banco/39_previdenciario_base.sql` (cria as
   tabelas, o acervo inicial e a foto inicial do CNJ) e depois `banco/41_previdenciario_robo_fontes.sql`
   (o agendamento: segunda às 7h, 7h05, 7h10 e 7h15, uma fonte por chamada — `?fonte=ibge|dou|cnj|cjf`;
   ler as quatro de uma vez estoura o limite de tempo das funções).
2. **Função** — Deploy a new function → Via Editor, nome `robo-previdencia`, colando
   `funcoes/robo-previdencia.ts`. **Desligue "Verify JWT"** (como no `robo-datajud`): o
   agendamento chama só com a chave pública.
3. **Testar** — Previdenciário → Base → Tabelas e robô → *Rodar agora*. As quatro leituras levam
   um ou dois minutos e aparecem no registro logo abaixo.

**Se uma fonte falhar** (o site mudou ou ficou fora do ar), o registro mostra qual. As outras
seguem normalmente, e a que falhou busca desde a última vez em que deu certo na rodada seguinte.

## Plano da semana (função `planejamento-semanal`)

Todo **domingo às 18h de Petrolina** monta o plano da semana que começa. Lê prazos (vencidos,
da semana e da seguinte), agenda, tarefas atrasadas, publicações a conferir, prescrições,
processos com espera vencendo, casos sem processo parados há mais de 30 dias, minutas em
rascunho, leads sem retorno, contas a receber e a pagar, assinaturas paradas, projetos e o
que ficou sem marcar no plano anterior. Pede ao Claude (`ANTHROPIC_API_KEY`; tenta o Opus e
cai para o Sonnet) que distribua tudo em dias, grava em `planejamento` e manda por e-mail
(`RESEND_API_KEY`, `ALERTA_EMAIL_PARA`). A tela mostra o plano no **Início**, com caixa de
"feito" por item — marcar ali não dá baixa em prazo nem em compromisso.

**Quem pode chamar:** a mesma conferência das outras — chave dos robôs (o agendador), chave
de serviço ou login ativo do escritório. Pela tela, o botão *Refazer com os dados de agora*
chama com o login e **não** manda e-mail (`?enviar=1` manda). `?seco=1` devolve só os dados
juntados, sem chamar o Claude e sem gravar: é o jeito barato de conferir o que ela lê.

**Instalar:**

1. **Banco** — SQL Editor → rodar `banco/62_planejamento_semanal.sql`. Cria a tabela e agenda
   a tarefa copiando o comando da tarefa do `aviso-prazos` (que já manda a chave no cabeçalho).
2. **Função** — Deploy a new function → Via Editor, nome `planejamento-semanal`, colando
   `funcoes/planejamento-semanal.ts`. **Desligue "Verify JWT"**, como no `aviso-prazos`: o
   agendador chama com a chave pública, que não é JWT; quem confere é o código.
3. **Testar** — no Início, *Montar agora*. Leva de 30 a 90 segundos.

A tela publicada antes do passo 1 não quebra: sem a tabela, o quadro só não aparece.

## Triagem das intimações (função `triar-intimacao`)

A cada **30 minutos** lê, com o Sonnet 5.5 (`ANTHROPIC_API_KEY`), até 16 intimações ainda sem
triagem, da mais nova para a mais velha, e grava em `intimacao.triagem*` se ela **exige ato
nosso**, é **prazo da outra parte**, **só ciência**, **repetida** (mesmo processo e mesmo texto de
outra já lida — essa sem chamar a IA) ou **indefinida**, com uma linha de resumo, o prazo em
dias que leu e a frase em que se apoiou. Sem nada para triar, só consulta o banco e volta.

**A IA só rotula e sugere** (decisão do Breno, 03/12/2026): não cria prazo, não cancela prazo e
não dá baixa. Na tela, em Prazos e publicações, cada publicação mostra o rótulo; o botão *Marcar
como lidas as N que não pedem ato* dá baixa em lote, com confirmação; prazo sugerido cuja
publicação a IA leu como da outra parte ganha a marca *provável descarte*, e quem decide é ele.

**Quem pode chamar:** a mesma conferência das outras — chave dos robôs (o agendador), chave de
serviço ou login ativo do escritório (o botão *Triar agora*, que chama até esvaziar a fila).
`?limite=N` (até 40) muda o tamanho da rodada. Falhou a leitura, tenta de novo na rodada
seguinte; falhou duas vezes, marca *indefinida* para alguém ler o texto.

**Instalar:** SQL Editor → `banco/86_triagem_intimacao.sql` (colunas e agendamento); depois
Deploy a new function → Via Editor, nome `triar-intimacao`, **"Verify JWT" desligado**, como no
`aviso-prazos`. A tela publicada antes do banco não quebra: lê sem os rótulos.
Custo medido por estimativa: perto de US$ 0,01 por intimação; o acervo de 03/12 (≈320) sai
abaixo de US$ 3.

## Conector do Claude (função `mcp-escritorio`)

Deixa o Claude (claude.ai e Claude Desktop) consultar o sistema numa conversa: buscar
clientes e casos, ver o caso inteiro, a análise previdenciária, as remunerações do CNIS,
a análise bancária (`ver_analise_bancaria`: contratos, descontos, pedidos administrativos e
leituras, para a skill direito-bancario), os prazos e a agenda, a base de normas e abrir os
PDFs guardados (inclusive os do balde `bancario`, com `documento_id` "banc:<id>"). Cada consulta
fica no histórico (`historico`, entidade `mcp`).

**Precedentes conferidos (dez/2026).** `consultar_precedentes` diz, para os julgados citados
numa peça, quais o Claude já conferiu no inteiro teor (com o trecho literal, a fonte e a
situação da tese) e quais ainda precisam de conferência. `registrar_precedente_conferido` é a
**única ferramenta que grava**: guarda na tabela `precedente` o julgado conferido, nas colunas
`trecho_conferido`, `conferido_claude_em` e `conferido_claude_fonte` (ver
`banco/90_precedente_conferido_pelo_claude.sql`, que precisa estar aplicado antes), além da
`situacao`; nos outros campos só preenche o que estiver vazio. Nunca altera `confirmado` nem
`verificado_em`: a marca "conferido" da tela Aprender é só do Breno. Assim cada precedente é
conferido uma vez; depois de 180 dias, o Claude reconfere só se a tese continua em vigor.
O uso sai da assinatura do Claude, não do crédito da API.

**Instalar:**

1. **Segredo** — gere um token longo no Terminal (ele vai direto para a área de
   transferência, sem aparecer na tela): `openssl rand -hex 32 | pbcopy`. Em Supabase →
   Edge Functions → **Secrets**, crie `MCP_TOKEN` e cole. Guarde o token num cofre de
   senhas: ele é a chave do conector.
2. **Função** — Edge Functions → Deploy a new function → Via Editor, nome
   `mcp-escritorio`, colar `mcp-escritorio.ts`. Em Settings da função, **desligar
   "Verify JWT"** (quem confere o acesso é o próprio código, pelo `MCP_TOKEN`).
3. **Claude** — claude.ai → Configurações → Conectores → Adicionar conector
   personalizado. URL com o token no fim:
   `https://wrdfyudabvvpvfcrvvzd.supabase.co/functions/v1/mcp-escritorio/k/<o token>`.
   Autenticação: **sem login**, sem cabeçalho. (O cabeçalho `Authorization: Bearer <token>`
   também é aceito pela função, mas o claude.ai recusa cabeçalho fixo em conector sem
   login — erro `static_headers_probe_rejected`, nov/2026 — sem nem chamar o servidor.)
   Para montar a URL sem o token aparecer na tela:
   `printf 'https://wrdfyudabvvpvfcrvvzd.supabase.co/functions/v1/mcp-escritorio/k/%s' "$(pbpaste)" | pbcopy`
   com o token na área de transferência.

**Cortar o acesso:** troque ou apague o segredo `MCP_TOKEN`. O conector para na hora.
Depois de trocar, exclua o conector no claude.ai e crie outro com a URL nova.

**Quando não conecta:** cada chamada deixa uma linha `[mcp]` nos logs da função
(Edge Functions → mcp-escritorio → Logs), com método, caminho (token mascarado), se o
token veio e bateu, e o programa que chamou. Se nenhuma linha aparece, o problema está
no cliente, não na função.

**Privacidade:** com dados de clientes, deixe desligada no Claude a opção de usar as
conversas para melhorar os modelos (Configurações → Privacidade).
