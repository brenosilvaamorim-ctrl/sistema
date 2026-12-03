-- estrutura-atual.sql
-- Retrato da estrutura do banco do sistema do escritório (Supabase, projeto 'escritorio'),
-- extraído em 2026-12-03 direto do catálogo do Postgres, pela consulta banco/retrato.sql.
-- Só estrutura: extensões, tabelas, chaves, índices, funções, visões, regras de acesso (RLS),
-- gatilhos, buckets e o nome das tarefas agendadas. NENHUM dado de cliente, nenhuma senha, nenhuma chave.
-- Serve para reconstruir o banco do zero ou para conferir o que existe hoje.
-- As migrações 01 a 23 foram aplicadas antes de existir esta pasta; o efeito delas está aqui,
-- assim como o de todas as numeradas até a data acima.


-- ============================================================ 0. EXTENSÕES E SEQUÊNCIAS

create extension if not exists pg_cron with schema pg_catalog;

create extension if not exists pg_net with schema extensions;

create extension if not exists pg_stat_statements with schema extensions;

create extension if not exists pg_trgm with schema public;

create extension if not exists pgcrypto with schema extensions;

create extension if not exists supabase_vault with schema vault;

create extension if not exists unaccent with schema public;

create extension if not exists "uuid-ossp" with schema extensions;

create sequence if not exists public.auditoria_id_seq;


-- ============================================================ 1. TABELAS

create table if not exists public._bk20_playbook (
  id uuid,
  escritorio_id uuid,
  area text,
  tema text,
  tese text,
  quando_usar text,
  texto_padrao text,
  contra text,
  fundamento text,
  ordem integer,
  ativo boolean,
  criado_em timestamp with time zone,
  atualizado_em timestamp with time zone
);

create table if not exists public._bk20_tese (
  id uuid,
  escritorio_id uuid,
  area text,
  codigo text,
  titulo text,
  rubrica text,
  gatilho text,
  texto_base text,
  pedido_modelo text,
  provas text,
  origem text,
  ativo boolean,
  criado_em timestamp with time zone
);

create table if not exists public._bk21_caso (
  id uuid,
  area text,
  polo text
);

create table if not exists public.achado (
  id uuid not null default gen_random_uuid(),
  escritorio_id uuid not null,
  criado_em timestamp with time zone not null default now(),
  area text not null,
  tipo text not null,
  ficha text,
  titulo text not null,
  conteudo text not null,
  fonte text,
  verificacao text not null default 'nao_verificado'::text,
  origem text,
  caso text,
  status text not null default 'pendente'::text,
  incorporado_em timestamp with time zone,
  observacao text
);

create table if not exists public.area_atuacao (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  nome text not null,
  ativo boolean not null default true,
  ordem integer not null default 0
);

create table if not exists public.assinatura (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  caso_id uuid,
  titulo text not null,
  tipo text,
  plataforma text not null default 'ZapSign'::text,
  link text,
  enviado_em date,
  assinado_em date,
  observacao text,
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.auditoria (
  id bigint not null default nextval('auditoria_id_seq'::regclass),
  escritorio_id uuid,
  usuario_id uuid,
  usuario_nome text,
  acao text not null,
  tabela text,
  registro_id text,
  descricao text,
  antes jsonb,
  depois jsonb,
  criado_em timestamp with time zone not null default now(),
  parceria_id uuid,
  caso_id uuid
);

create table if not exists public.banc_analise (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  caso_id uuid not null,
  cliente_id uuid,
  titulo text,
  cpf text,
  nb text,
  nascimento date,
  perfil text not null default 'inss'::text,
  situacao text not null default 'aberta'::text,
  obs text,
  guarda_ate date,
  criado_por uuid,
  criado_em timestamp with time zone not null default now(),
  atualizado_em timestamp with time zone not null default now()
);

create table if not exists public.banc_contrato (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  analise_id uuid not null,
  documento_id uuid,
  numero text not null,
  banco text,
  produto text not null default 'consignado'::text,
  situacao text,
  averbacao date,
  inicio_desconto date,
  fim_desconto date,
  valor_emprestado numeric(14,2),
  parcela numeric(14,2),
  qtd_parcelas integer,
  limite_cartao numeric(14,2),
  reservado numeric(14,2),
  taxa_mensal numeric(8,4),
  origem text,
  entrevista text not null default 'a_perguntar'::text,
  obs text,
  criado_em timestamp with time zone not null default now(),
  atualizado_em timestamp with time zone not null default now(),
  data_contrato date,
  cet_mensal numeric(8,4),
  serie_bacen integer,
  media_bacen numeric(8,4),
  media_mes date,
  risco text[] not null default '{}'::text[]
);

create table if not exists public.banc_desconto (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  analise_id uuid not null,
  documento_id uuid,
  competencia date not null,
  rubrica text not null,
  valor numeric(14,2) not null,
  contrato text,
  credor text,
  banco_pagador text
);

create table if not exists public.banc_documento (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  analise_id uuid not null,
  tipo text not null default 'outro'::text,
  banco text,
  nome text not null,
  arquivo text not null,
  hash text,
  paginas integer,
  periodo_inicio date,
  periodo_fim date,
  titular text not null default 'a_conferir'::text,
  titular_lido text,
  legibilidade text,
  canal text not null default 'tela'::text,
  sensivel boolean not null default false,
  status text not null default 'recebido'::text,
  pendencia text,
  lido jsonb,
  lido_em timestamp with time zone,
  erro text,
  criado_por uuid,
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.banc_lancamento (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  analise_id uuid not null,
  documento_id uuid,
  data date not null,
  descricao text not null,
  valor numeric(14,2) not null,
  categoria text not null default 'outro'::text,
  banco text,
  conta text
);

create table if not exists public.banc_media (
  serie integer not null,
  mes date not null,
  taxa numeric(8,4) not null,
  buscado_em timestamp with time zone not null default now()
);

create table if not exists public.banc_pedido (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  analise_id uuid not null,
  banco text not null,
  contratos text[] not null default '{}'::text[],
  canal text,
  texto text,
  protocolo text,
  enviado_em date,
  prazo_id uuid,
  respondido_em date,
  resposta text,
  exibiu text,
  situacao text not null default 'rascunho'::text,
  criado_em timestamp with time zone not null default now(),
  atualizado_em timestamp with time zone not null default now()
);

create table if not exists public.bot_clique (
  codigo text not null,
  gclid text not null,
  pagina text,
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.bot_conversa (
  id uuid not null default gen_random_uuid(),
  escritorio_id uuid not null,
  telefone text not null,
  wa_nome text,
  lead_id uuid,
  ficha_id uuid,
  mensagens jsonb not null default '[]'::jsonb,
  estado text not null default 'ativa'::text,
  urgencia text not null default 'normal'::text,
  urgencia_avisada_em timestamp with time zone,
  triagem_concluida_em timestamp with time zone,
  origem text,
  referral jsonb,
  pausada_ate timestamp with time zone,
  processando_ate timestamp with time zone,
  trava text,
  ultima_msg_em timestamp with time zone not null default now(),
  criado_em timestamp with time zone not null default now(),
  atualizado_em timestamp with time zone not null default now(),
  gclid text,
  parado_avisado_em timestamp with time zone
);

create table if not exists public.bot_conversao (
  id uuid not null default gen_random_uuid(),
  conversa_id uuid not null,
  gclid text not null,
  nome text not null,
  quando timestamp with time zone not null default now()
);

create table if not exists public.bot_mensagem (
  id uuid not null default gen_random_uuid(),
  conversa_id uuid not null,
  wamid text,
  direcao text not null,
  tipo text not null default 'text'::text,
  texto text,
  midia_path text,
  processada boolean not null default false,
  criado_em timestamp with time zone not null default now(),
  transcricao text
);

create table if not exists public.carteira_revisao (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  caso_id uuid not null,
  tese_codigo text not null,
  situacao text not null default 'pendente'::text,
  anotacao text,
  decidido_em timestamp with time zone,
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.casa_ambiente (
  id uuid not null default gen_random_uuid(),
  familia_id uuid not null,
  nome text not null,
  situacao text not null default 'a_fazer'::text,
  ordem integer not null default 0,
  obs text,
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.casa_item (
  id uuid not null default gen_random_uuid(),
  familia_id uuid not null,
  ambiente_id uuid,
  tipo text not null default 'servico'::text,
  nome text not null,
  descricao text,
  situacao text not null default 'a_orcar'::text,
  valor_previsto numeric(14,2),
  fornecedor text,
  comprar_ate date,
  entrega_prevista date,
  entregue_em date,
  obs text,
  criado_por uuid default auth.uid(),
  criado_em timestamp with time zone not null default now(),
  atualizado_em timestamp with time zone not null default now(),
  contratado_em date,
  contato text,
  parcelas integer,
  valor_parcela numeric(14,2),
  entrada numeric(14,2),
  primeira_parcela date,
  ultima_parcela date,
  forma text,
  orcamento_id uuid,
  pago_em date
);

create table if not exists public.casa_orcamento (
  id uuid not null default gen_random_uuid(),
  familia_id uuid not null,
  item_id uuid not null,
  fornecedor text not null,
  valor numeric(14,2) not null,
  prazo_dias integer,
  validade date,
  condicoes text,
  arquivo_path text,
  arquivo_nome text,
  escolhido boolean not null default false,
  obs text,
  criado_por uuid default auth.uid(),
  criado_em timestamp with time zone not null default now(),
  contato text,
  parcelas integer,
  valor_parcela numeric(14,2),
  entrada numeric(14,2),
  primeira_parcela date,
  forma text,
  link text
);

create table if not exists public.caso (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  cliente_id uuid,
  responsavel_id uuid,
  coluna_id uuid,
  titulo text not null,
  area text,
  polo text,
  descricao text,
  observacoes text,
  valor_causa numeric(14,2),
  privado boolean not null default false,
  encerrado_em date,
  resultado text,
  criado_em timestamp with time zone not null default now(),
  atualizado_em timestamp with time zone not null default now(),
  origem_id uuid,
  area_id uuid,
  prescricao_em date,
  prescricao_obs text,
  ficha jsonb,
  tipo_caso_id uuid,
  dados jsonb not null default '{}'::jsonb,
  viabilidade jsonb not null default '{}'::jsonb,
  cliente_lado text,
  resultado_origem text,
  ordem numeric,
  certame_id uuid,
  data_ciencia_ato date,
  parceria_id uuid,
  origem2_id uuid,
  urgencia text not null default 'normal'::text,
  quadro_auto_em timestamp with time zone,
  quadro_auto_motivo text
);

create table if not exists public.caso_documento (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  caso_id uuid not null,
  descricao text not null,
  obs text,
  ordem integer not null default 0,
  recebido_em date,
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.caso_tag (
  caso_id uuid not null,
  tag_id uuid not null
);

create table if not exists public.categoria_financeira (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  nome text not null,
  tipo tipo_lancamento not null
);

create table if not exists public.certame (
  id uuid not null default gen_random_uuid(),
  escritorio_id uuid not null,
  ente text not null,
  esfera text,
  edital text not null,
  ano integer,
  banca text,
  orgao text,
  cargos text,
  data_publicacao_edital date,
  data_homologacao date,
  ato_homologacao text,
  validade_meses integer,
  prorrogado boolean not null default false,
  ato_prorrogacao text,
  data_vencimento date,
  lei_cargo text,
  lei_cotas text,
  percentual_cota_racial numeric(5,2),
  percentual_cota_pcd numeric(5,2),
  observacoes text,
  criado_em timestamp with time zone not null default now(),
  atualizado_em timestamp with time zone not null default now()
);

create table if not exists public.checklist_modelo (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  nome text not null,
  ordem integer not null default 0,
  itens jsonb not null default '[]'::jsonb,
  ativo boolean not null default true,
  criado_em timestamp with time zone not null default now(),
  atualizado_em timestamp with time zone not null default now()
);

create table if not exists public.cliente (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  tipo tipo_pessoa not null default 'fisica'::tipo_pessoa,
  nome text not null,
  cpf_cnpj text,
  rg text,
  ctps text,
  pis text,
  nascimento date,
  estado_civil text,
  profissao text,
  email text,
  telefone text,
  whatsapp text,
  endereco text,
  cidade text,
  uf character(2),
  cep text,
  observacoes text,
  criado_em timestamp with time zone not null default now(),
  atualizado_em timestamp with time zone not null default now(),
  origem_id uuid,
  cpf text default cpf_cnpj,
  nacionalidade text default 'brasileiro(a)'::text,
  bairro text,
  anterior_ao_sistema boolean not null default false,
  parceria_id uuid,
  origem2_id uuid,
  banco_nome text,
  banco_codigo text,
  banco_agencia text,
  banco_conta text,
  banco_tipo_conta text,
  pix_chave text,
  pix_tipo text,
  banco_titular text,
  banco_titular_cpf text
);

create table if not exists public.coluna_caso (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  nome text not null,
  ordem integer not null,
  cor text,
  arquivo_final boolean not null default false
);

create table if not exists public.config_api (
  escritorio_id uuid not null,
  piso_usd numeric(10,2) not null default 5,
  atualizado_em timestamp with time zone not null default now()
);

create table if not exists public.credito_api (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  data date not null default CURRENT_DATE,
  valor_usd numeric(10,2) not null,
  obs text,
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.decisao (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  tribunal text,
  orgao text,
  comarca text,
  uf character(2),
  relator text,
  data date,
  classe text,
  assunto text,
  tema text,
  tese text,
  resultado text,
  favoravel boolean,
  valor numeric(14,2),
  numero text,
  ementa text,
  link text,
  fonte text,
  autoridade text,
  observacao text,
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.delegacao (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  parceiro_id uuid not null,
  caso_id uuid,
  processo_id uuid,
  tipo text not null default 'audiencia'::text,
  titulo text not null,
  descricao text,
  local_ato text,
  data_ato timestamp with time zone,
  prazo_retorno date,
  situacao text not null default 'combinada'::text,
  entregue_em date,
  honorario_tipo text,
  honorario_valor numeric(14,2),
  honorario_percentual numeric(5,2),
  lancamento_id uuid,
  pago_em date,
  observacoes text,
  criado_em timestamp with time zone not null default now(),
  atualizado_em timestamp with time zone not null default now()
);

create table if not exists public.doc_texto (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  caso_id uuid not null,
  arquivo text not null,
  tipo text,
  texto text not null,
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.documento (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  caso_id uuid,
  processo_id uuid,
  titulo text not null,
  tipo text,
  storage_path text,
  drive_file_id text,
  tamanho_bytes bigint,
  enviado_por uuid,
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.escritorio (
  id uuid not null default uuid_generate_v4(),
  nome text not null,
  cnpj text,
  endereco text,
  telefone text,
  email text,
  criado_em timestamp with time zone not null default now(),
  logo_url text,
  estilo_peca text,
  agenda_token text,
  backup_token text,
  robo_token text
);

create table if not exists public.evento (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  caso_id uuid,
  processo_id uuid,
  responsavel_id uuid,
  tipo tipo_evento not null default 'tarefa'::tipo_evento,
  titulo text not null,
  descricao text,
  inicio timestamp with time zone not null,
  fim timestamp with time zone,
  dia_inteiro boolean not null default false,
  local text,
  situacao situacao_tarefa not null default 'aberta'::situacao_tarefa,
  google_event_id text,
  criado_por uuid,
  criado_em timestamp with time zone not null default now(),
  urgencia text not null default 'normal'::text,
  cliente_id uuid,
  concluido_em timestamp with time zone,
  lembrete_min integer,
  convidado_email text,
  link_sala text,
  origem text,
  subtipo text,
  lead_id uuid,
  projeto_id uuid,
  parceria_id uuid,
  formato text
);

create table if not exists public.familia (
  id uuid not null default gen_random_uuid(),
  nome text not null default 'Nossa casa'::text,
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.familia_membro (
  id uuid not null default gen_random_uuid(),
  familia_id uuid not null,
  email text not null,
  nome text,
  papel text not null default 'membro'::text,
  usuario_auth uuid,
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.fato (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  caso_id uuid not null,
  data date,
  descricao text not null,
  prova text,
  documento_id uuid,
  trecho text,
  pagina integer,
  ordem integer not null default 0,
  origem text,
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.feriado (
  id uuid not null default uuid_generate_v4(),
  data date not null,
  nome text not null,
  ambito ambito_feriado not null,
  uf character(2),
  tribunal_sigla text
);

create table if not exists public.ficha (
  id uuid not null default gen_random_uuid(),
  escritorio_id uuid,
  modelo_id uuid,
  lead_id uuid,
  cliente_id uuid,
  caso_id uuid,
  respostas jsonb not null default '{}'::jsonb,
  situacao text not null default 'rascunho'::text,
  atendido_por text,
  assinada_em date,
  criado_em timestamp with time zone not null default now(),
  atualizado_em timestamp with time zone not null default now(),
  arquivo_path text,
  arquivo_nome text,
  arquivo_em timestamp with time zone
);

create table if not exists public.ficha_modelo (
  id uuid not null default gen_random_uuid(),
  escritorio_id uuid,
  nome text not null,
  area text,
  ativo boolean not null default true,
  ordem integer not null default 0,
  estrutura jsonb not null,
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.google_conta (
  id uuid not null default gen_random_uuid(),
  dono_id uuid not null default auth.uid(),
  escritorio_id uuid,
  email text,
  refresh_token text,
  calendar_id text not null default 'primary'::text,
  ativo boolean not null default true,
  sync_token text,
  ultimo_sync timestamp with time zone,
  ultimo_erro text,
  criado_em timestamp with time zone not null default now(),
  nonce text,
  nonce_em timestamp with time zone
);

create table if not exists public.google_link (
  id uuid not null default gen_random_uuid(),
  dono_id uuid not null default auth.uid(),
  qual text not null,
  ref uuid not null,
  google_id text not null,
  hash_local text,
  divergencia jsonb,
  atualizado_em timestamp with time zone not null default now()
);

create table if not exists public.historico (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  usuario_id uuid,
  entidade text not null,
  entidade_id uuid,
  acao text not null,
  antes jsonb,
  depois jsonb,
  data timestamp with time zone not null default now()
);

create table if not exists public.honorario (
  id uuid not null default uuid_generate_v4(),
  caso_id uuid not null,
  modalidade text,
  valor_fixo numeric(14,2),
  percentual_exito numeric(5,2),
  observacoes text,
  criado_em timestamp with time zone not null default now(),
  escritorio_id uuid,
  arquivo_path text,
  arquivo_nome text,
  assinado_em date,
  rubricas jsonb not null default '[]'::jsonb,
  lido_em timestamp with time zone,
  lancado_em timestamp with time zone,
  leitura_obs text,
  atualizado_em timestamp with time zone not null default now()
);

create table if not exists public.informativo_rascunho (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  caso_id uuid not null,
  processo_id uuid,
  corpo text not null,
  relevancia text,
  revisar boolean not null default false,
  motivo_revisar text,
  contexto_hash text not null,
  status text not null default 'rascunho'::text,
  criado_em timestamp with time zone not null default now(),
  decidido_em timestamp with time zone
);

create table if not exists public.interacao (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  caso_id uuid,
  usuario_id uuid,
  tipo text,
  descricao text not null,
  data timestamp with time zone not null default now()
);

create table if not exists public.intimacao (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  processo_id uuid,
  caso_id uuid,
  djen_id bigint,
  hash_djen text,
  tribunal_sigla text,
  orgao text,
  tipo_comunicacao text,
  tipo_documento text,
  classe text,
  numero_processo text,
  numero_formatado text,
  data_disponibilizacao date not null,
  meio text,
  texto text not null,
  link_pje text,
  destinatarios jsonb,
  advogados jsonb,
  oab_captura text,
  situacao situacao_intimacao not null default 'nova'::situacao_intimacao,
  lida_por uuid,
  lida_em timestamp with time zone,
  criado_em timestamp with time zone not null default now(),
  parceria_id uuid,
  critico text,
  triagem text,
  triagem_resumo text,
  triagem_parte text,
  triagem_dias integer,
  triagem_providencia text,
  triagem_trecho text,
  triagem_em timestamp with time zone,
  triagem_modelo text,
  triagem_erro text
);

create table if not exists public.lancamento (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  caso_id uuid,
  cliente_id uuid,
  categoria_id uuid,
  tipo tipo_lancamento not null,
  descricao text,
  contraparte text,
  valor numeric(14,2) not null,
  vencimento date not null,
  pagamento date,
  situacao situacao_lancamento not null default 'previsto'::situacao_lancamento,
  parcela integer,
  total_parcelas integer,
  observacoes text,
  criado_por uuid,
  criado_em timestamp with time zone not null default now(),
  distribuicao_para uuid,
  nota_fiscal_id uuid,
  grupo_parcelas uuid,
  parceiro_id uuid,
  percentual_parceiro numeric(5,2),
  nota_sobre_total boolean not null default false,
  honorario_id uuid,
  parceria_id uuid
);

create table if not exists public.lead (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  nome text not null,
  telefone text,
  email text,
  origem text,
  area text,
  resumo text,
  etapa text not null default 'novo'::text,
  responsavel_id uuid,
  proximo_contato date,
  caso_id uuid,
  criado_em timestamp with time zone not null default now(),
  atualizado_em timestamp with time zone not null default now(),
  origem_id uuid,
  area_id uuid,
  prescricao_em date,
  viabilidade jsonb not null default '{}'::jsonb,
  nota integer,
  consulta_em timestamp with time zone,
  desfecho text,
  desfecho_em timestamp with time zone,
  desfecho_motivo text,
  honorario numeric(14,2),
  parceria_id uuid,
  origem2_id uuid
);

create table if not exists public.meta (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  indicador text not null,
  area_id uuid,
  competencia date not null,
  alvo numeric(14,2) not null
);

create table if not exists public.minuta (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  caso_id uuid not null,
  tipo text not null default 'inicial'::text,
  teses text[],
  corpo text not null,
  observacoes text,
  status text not null default 'rascunho'::text,
  criado_em timestamp with time zone not null default now(),
  analise text,
  modo_juiz text
);

create table if not exists public.movimentacao (
  id uuid not null default uuid_generate_v4(),
  processo_id uuid not null,
  data timestamp with time zone not null,
  codigo integer,
  descricao text not null,
  complementos jsonb,
  hash_origem text,
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.movimento_dicionario (
  codigo integer not null,
  nome_cnj text not null,
  texto_cliente text,
  categoria text,
  relevante boolean not null default false,
  ocorrencias integer not null default 0,
  revisado boolean not null default false,
  atualizado_em timestamp with time zone not null default now()
);

create table if not exists public.nfse_config (
  escritorio_id uuid not null,
  cnpj text not null,
  razao_social text not null,
  inscricao_municipal text,
  cod_municipio text not null default '2611101'::text,
  ambiente smallint not null default 2,
  serie text not null default '1'::text,
  proximo_dps_producao bigint not null default 1,
  proximo_dps_teste bigint not null default 1,
  cod_trib_nac text not null default '171401'::text,
  cod_nbs text default '113012000'::text,
  reg_ap_trib_sn smallint not null default 1,
  p_tot_trib_sn numeric(5,2) not null default 4.50,
  aliquota_iss_sn numeric(5,2),
  descricao_padrao text not null default 'Honorários advocatícios.'::text,
  atualizado_em timestamp with time zone not null default now()
);

create table if not exists public.nota_fiscal (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  lancamento_id uuid,
  cliente_id uuid,
  caso_id uuid,
  parceiro_id uuid,
  ambiente smallint not null,
  serie text,
  numero_dps bigint,
  id_dps text,
  competencia date not null,
  valor_servico numeric(14,2) not null,
  valor_total_recebido numeric(14,2),
  valor_parceria numeric(14,2),
  iss_retido boolean not null default false,
  descricao text not null,
  tomador jsonb not null,
  situacao text not null default 'enviando'::text,
  chave_acesso text,
  numero_nfse text,
  emitida_em timestamp with time zone,
  erros jsonb,
  xml_dps text,
  xml_nfse text,
  cancelada_em timestamp with time zone,
  motivo_cancelamento text,
  criado_por uuid,
  criado_em timestamp with time zone not null default now(),
  origem text not null default 'api'::text
);

create table if not exists public.oab (
  id uuid not null default uuid_generate_v4(),
  usuario_id uuid,
  numero text not null,
  uf character(2) not null,
  principal boolean not null default false,
  monitorar boolean not null default true,
  escritorio_id uuid
);

create table if not exists public.origem_captacao (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  nome text not null,
  tipo text not null default 'indicacao'::text,
  ativo boolean not null default true,
  parceria_id uuid,
  na_parceria boolean not null default false
);

create table if not exists public.parceiro (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  nome text not null,
  oab text,
  uf_oab text,
  escritorio text,
  telefone text,
  email text,
  cidade text,
  areas text,
  percentual_padrao numeric(5,2),
  observacoes text,
  ativo boolean not null default true,
  criado_em timestamp with time zone not null default now(),
  cnpj text,
  razao_social text
);

create table if not exists public.parceria (
  id uuid not null default gen_random_uuid(),
  escritorio_id uuid not null,
  nome text not null,
  parceiro_id uuid,
  ativa boolean not null default true,
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.parceria_membro (
  id uuid not null default gen_random_uuid(),
  parceria_id uuid not null,
  usuario_auth uuid,
  email text not null,
  nome text not null,
  oab text,
  uf_oab character(2),
  papel text not null default 'parceira'::text,
  percentual numeric(5,2),
  ativo boolean not null default true,
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.parceria_recado (
  id uuid not null default gen_random_uuid(),
  parceria_id uuid not null,
  caso_id uuid,
  autor_auth uuid not null default auth.uid(),
  autor_nome text not null,
  texto text not null,
  lido_em timestamp with time zone,
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.parte (
  id uuid not null default uuid_generate_v4(),
  processo_id uuid,
  caso_id uuid,
  nome text not null,
  polo polo_parte not null,
  tipo tipo_pessoa,
  cpf_cnpj text,
  advogado_nome text,
  advogado_oab text,
  nosso_cliente boolean not null default false
);

create table if not exists public.peca_absorvida (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  origem text,
  texto text not null,
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.pessoal_cartao (
  id uuid not null default gen_random_uuid(),
  familia_id uuid not null default minha_familia(),
  final text not null,
  pessoa_id uuid,
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.pessoal_cartao_credito (
  id uuid not null default gen_random_uuid(),
  familia_id uuid not null default minha_familia(),
  nome text not null,
  titular_id uuid,
  dia_fechamento integer,
  dia_vencimento integer,
  ativo boolean not null default true,
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.pessoal_categoria (
  id uuid not null default uuid_generate_v4(),
  dono_id uuid,
  nome text not null,
  tipo text not null default 'saida'::text,
  grupo text not null default 'variavel'::text,
  teto_mensal numeric(14,2),
  ordem integer not null default 0,
  ativo boolean not null default true,
  familia_id uuid
);

create table if not exists public.pessoal_conta (
  id uuid not null default uuid_generate_v4(),
  dono_id uuid,
  nome text not null,
  tipo text not null default 'corrente'::text,
  saldo_inicial numeric(14,2) not null default 0,
  ativo boolean not null default true,
  criado_em timestamp with time zone not null default now(),
  familia_id uuid
);

create table if not exists public.pessoal_extrato (
  id uuid not null default gen_random_uuid(),
  dono_id uuid,
  arquivo_nome text,
  arquivo_path text,
  hash_arquivo text,
  tipo text,
  banco text,
  conta text,
  periodo_ini date,
  periodo_fim date,
  saldo_final numeric(14,2),
  total_fatura numeric(14,2),
  vencimento date,
  linhas jsonb not null default '[]'::jsonb,
  observacao text,
  situacao text not null default 'lido'::text,
  criado_em timestamp with time zone not null default now(),
  familia_id uuid,
  paga_em date,
  cartao_id uuid,
  previa boolean not null default false
);

create table if not exists public.pessoal_fin_parcela (
  id uuid not null default uuid_generate_v4(),
  dono_id uuid,
  financiamento_id uuid not null,
  competencia date not null,
  fase text not null default 'amortizacao'::text,
  valor_pago numeric(14,2),
  juros numeric(14,2),
  amortizacao numeric(14,2),
  seguro numeric(14,2),
  taxas numeric(14,2),
  liberacao numeric(14,2),
  saldo_devedor numeric(14,2),
  origem text not null default 'extrato'::text,
  obs text,
  criado_em timestamp with time zone not null default now(),
  correcao numeric,
  prestacao numeric,
  familia_id uuid
);

create table if not exists public.pessoal_financiamento (
  id uuid not null default uuid_generate_v4(),
  dono_id uuid,
  nome text not null,
  credor text,
  valor_financiado numeric(14,2) not null,
  entrada numeric(14,2) not null default 0,
  taxa_mes numeric(8,5) not null default 0,
  parcelas integer not null,
  primeira date not null,
  sistema text not null default 'PRICE'::text,
  seguro_mes numeric(14,2) not null default 0,
  obs text,
  ativo boolean not null default true,
  criado_em timestamp with time zone not null default now(),
  obra_ate date,
  liberado numeric(14,2) not null default 0,
  taxa_adm numeric(14,2) not null default 0,
  familia_id uuid
);

create table if not exists public.pessoal_lancamento (
  id uuid not null default uuid_generate_v4(),
  dono_id uuid,
  data date not null default CURRENT_DATE,
  tipo text not null default 'saida'::text,
  valor numeric(14,2) not null,
  descricao text,
  categoria_id uuid,
  conta_id uuid,
  projeto_id uuid,
  financiamento_id uuid,
  parcela integer,
  meta_id uuid,
  situacao text not null default 'pago'::text,
  origem text,
  lancamento_id uuid,
  criado_em timestamp with time zone not null default now(),
  extrato_id uuid,
  hash_origem text,
  familia_id uuid,
  casa_item_id uuid,
  competencia date not null,
  descricao_original text,
  obs text,
  recorrente_id uuid,
  pessoa_id uuid,
  cartao_final text,
  revisado boolean not null default false
);

create table if not exists public.pessoal_meta (
  id uuid not null default uuid_generate_v4(),
  dono_id uuid,
  nome text not null,
  tipo text not null default 'meta'::text,
  alvo numeric(14,2) not null default 0,
  guardado numeric(14,2) not null default 0,
  prazo date,
  obs text,
  familia_id uuid
);

create table if not exists public.pessoal_pontos (
  id uuid not null default gen_random_uuid(),
  familia_id uuid not null default minha_familia(),
  nome text not null,
  cartao text,
  unidade text not null default 'dolar'::text,
  pts_por_unidade numeric(8,3) not null default 1,
  dolar numeric(8,4) not null default 5.50,
  valor_milheiro numeric(10,2),
  validade_meses integer,
  saldo numeric(14,0),
  saldo_em date,
  ativo boolean not null default true,
  criado_em timestamp with time zone not null default now(),
  cartao_id uuid
);

create table if not exists public.pessoal_projeto (
  id uuid not null default uuid_generate_v4(),
  dono_id uuid,
  nome text not null,
  orcamento numeric(14,2) not null default 0,
  inicio date,
  previsao date,
  situacao text not null default 'andamento'::text,
  obs text,
  criado_em timestamp with time zone not null default now(),
  familia_id uuid
);

create table if not exists public.pessoal_recorrente (
  id uuid not null default uuid_generate_v4(),
  dono_id uuid,
  descricao text not null,
  categoria_id uuid,
  valor numeric(14,2) not null,
  dia integer not null default 10,
  inicio date not null default CURRENT_DATE,
  fim date,
  ativo boolean not null default true,
  familia_id uuid,
  forma text not null default 'boleto'::text,
  valor_variavel boolean not null default false
);

create table if not exists public.pessoal_regra (
  id uuid not null default gen_random_uuid(),
  familia_id uuid not null default minha_familia(),
  dono_id uuid default auth.uid(),
  padrao text not null,
  apelido text,
  categoria_id uuid,
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.planejamento (
  id uuid not null default gen_random_uuid(),
  escritorio_id uuid not null,
  semana_de date not null,
  inicio date not null,
  fim date not null,
  plano jsonb not null default '{}'::jsonb,
  dados jsonb not null default '{}'::jsonb,
  feitos text[] not null default '{}'::text[],
  modelo text,
  email text,
  gerado_em timestamp with time zone not null default now()
);

create table if not exists public.plano_investimento (
  escritorio_id uuid not null,
  caixa_atual numeric(14,2) not null default 0,
  entrada_media numeric(14,2) not null default 0,
  saida_media numeric(14,2) not null default 0,
  reserva_minima numeric(14,2) not null default 0,
  investimento_mes numeric(14,2) not null default 0,
  meses_teste integer not null default 6,
  ticket_medio numeric(14,2) not null default 0,
  meses_ate_receber integer not null default 12,
  cen_baixo numeric(6,2) not null default 1,
  cen_medio numeric(6,2) not null default 2,
  cen_alto numeric(6,2) not null default 4,
  atualizado_em timestamp with time zone not null default now()
);

create table if not exists public.playbook (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  area text,
  tema text not null,
  tese text not null,
  quando_usar text,
  texto_padrao text,
  contra text,
  fundamento text,
  ordem integer not null default 0,
  ativo boolean not null default true,
  criado_em timestamp with time zone not null default now(),
  atualizado_em timestamp with time zone not null default now(),
  tese_id uuid
);

create table if not exists public.prazo (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  intimacao_id uuid,
  processo_id uuid,
  caso_id uuid,
  responsavel_id uuid,
  descricao text not null,
  providencia text,
  data_publicacao date,
  data_inicio date,
  dias integer,
  dias_uteis boolean not null default true,
  regime text,
  data_fatal date not null,
  memoria_calculo jsonb,
  origem origem_prazo not null default 'automatico'::origem_prazo,
  situacao situacao_prazo not null default 'sugerido'::situacao_prazo,
  confianca numeric(3,2),
  trecho_origem text,
  confirmado_por uuid,
  confirmado_em timestamp with time zone,
  cumprido_em timestamp with time zone,
  fatal boolean not null default true,
  criado_em timestamp with time zone not null default now(),
  urgencia text,
  convidado_email text,
  parceria_id uuid,
  motivo_descarte text,
  decisao_nao_agir boolean not null default false,
  anotacao text,
  resultado text,
  prazo_origem_id uuid
);

create table if not exists public.precedente (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  tribunal text,
  tipo_recurso text,
  numero text,
  relator text,
  orgao text,
  julgamento date,
  publicacao date,
  tema text,
  ementa text,
  tese_codigo text,
  origem text,
  confirmado boolean not null default false,
  criado_em timestamp with time zone not null default now(),
  link text,
  autoridade text,
  situacao text,
  verificacao text,
  verificado_em timestamp with time zone,
  citacao text,
  citacao_fonte text
);

create table if not exists public.preferencia (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  chave text not null,
  valor jsonb not null,
  atualizado_em timestamp with time zone not null default now()
);

create table if not exists public.prev_analise (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  caso_id uuid not null,
  cliente_id uuid,
  titulo text,
  sexo text,
  nascimento date,
  nit text,
  cpf text,
  nome_mae text,
  data_base date not null default CURRENT_DATE,
  situacao text not null default 'aberta'::text,
  obs text,
  cnis_arquivo text,
  cnis_emitido_em date,
  cnis_lido_em timestamp with time zone,
  cnis_legenda jsonb not null default '{}'::jsonb,
  criado_por uuid,
  criado_em timestamp with time zone not null default now(),
  atualizado_em timestamp with time zone not null default now()
);

create table if not exists public.prev_atualizacao (
  id uuid not null default uuid_generate_v4(),
  chave text not null,
  fonte text not null,
  tipo text not null,
  titulo text not null,
  resumo text,
  link text,
  data date,
  afeta_tabela boolean not null default false,
  norma_chave text,
  dados jsonb not null default '{}'::jsonb,
  status text not null default 'pendente'::text,
  decidido_em timestamp with time zone,
  decidido_por uuid,
  observacao text,
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.prev_cnj_visto (
  chave text not null,
  assinatura text not null,
  situacao text,
  visto_em timestamp with time zone not null default now()
);

create table if not exists public.prev_documento (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  analise_id uuid not null,
  tipo text not null default 'processo'::text,
  nome text not null,
  arquivo text not null,
  paginas integer,
  status text not null default 'guardado'::text,
  erro text,
  lido jsonb,
  lido_em timestamp with time zone,
  criado_por uuid,
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.prev_indice (
  competencia date not null,
  inpc numeric(8,4) not null,
  correcao numeric(12,6),
  fonte text,
  atualizado_em timestamp with time zone not null default now()
);

create table if not exists public.prev_norma (
  id uuid not null default uuid_generate_v4(),
  chave text not null,
  categoria text not null,
  tipo text not null,
  numero text,
  orgao text,
  data date,
  titulo text not null,
  tese text,
  situacao text,
  assuntos text[] not null default '{}'::text[],
  link text,
  observacao text,
  verificado boolean not null default false,
  origem text not null default 'manual'::text,
  atualizado_fonte date,
  criado_em timestamp with time zone not null default now(),
  atualizado_em timestamp with time zone not null default now()
);

create table if not exists public.prev_parametro (
  id uuid not null default uuid_generate_v4(),
  tipo text not null,
  inicio date not null,
  valor numeric(14,2) not null,
  ato text,
  fonte text,
  atualizado_em timestamp with time zone not null default now()
);

create table if not exists public.prev_pendencia (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  analise_id uuid not null,
  vinculo_id uuid,
  codigo text not null,
  descricao text not null,
  providencia text,
  competencias text,
  origem text not null default 'cnis'::text,
  resolvida boolean not null default false,
  resolucao text,
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.prev_remuneracao (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  analise_id uuid not null,
  vinculo_id uuid not null,
  competencia date not null,
  valor numeric(14,2),
  contribuicao numeric(14,2),
  pagamento date,
  indicadores text[] not null default '{}'::text[],
  origem text not null default 'cnis'::text,
  considerar boolean not null default true
);

create table if not exists public.prev_robo_execucao (
  id uuid not null default uuid_generate_v4(),
  iniciado_em timestamp with time zone not null default now(),
  terminado_em timestamp with time zone,
  ok boolean,
  novos integer not null default 0,
  resumo jsonb not null default '{}'::jsonb
);

create table if not exists public.prev_simulacao (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  analise_id uuid not null,
  data_base date not null,
  opcoes jsonb not null default '{}'::jsonb,
  resultado jsonb not null,
  melhor text,
  rmi numeric(14,2),
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.prev_sobrevida (
  ano_tabua integer not null,
  idade integer not null,
  expectativa numeric(5,2) not null,
  vigencia_inicio date not null,
  vigencia_fim date,
  fonte text
);

create table if not exists public.prev_vinculo (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  analise_id uuid not null,
  seq integer,
  origem text not null default 'cnis'::text,
  alterado boolean not null default false,
  tipo text not null default 'empregado'::text,
  tipo_cnis text,
  empregador_doc text,
  empregador_nome text,
  inicio date,
  fim date,
  ultima_remun date,
  indicadores text[] not null default '{}'::text[],
  beneficio_nb text,
  beneficio_especie text,
  especial text,
  pcd text,
  rural boolean not null default false,
  considerar boolean not null default true,
  prova text,
  obs text,
  criado_em timestamp with time zone not null default now(),
  professor boolean not null default false
);

create table if not exists public.processo (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  caso_id uuid,
  numero_cnj text not null,
  numero_formatado text,
  tribunal_sigla text,
  grau text,
  orgao text,
  classe text,
  assunto text,
  valor_causa numeric(14,2),
  data_ajuizamento date,
  segredo_justica boolean not null default false,
  monitorar boolean not null default true,
  ultima_sync timestamp with time zone,
  criado_em timestamp with time zone not null default now(),
  fase text not null default 'conhecimento'::text,
  aguardando_ate date,
  aguardando_obs text,
  marco_intercorrente date,
  marco_obs text,
  parte_ativa text,
  parte_passiva text,
  parceria_id uuid
);

create table if not exists public.projeto (
  id uuid not null default gen_random_uuid(),
  escritorio_id uuid not null,
  titulo text not null,
  descricao text,
  fase text not null default 'ideia'::text,
  responsavel_id uuid,
  prazo_final date,
  custo numeric(12,2),
  retorno_valor numeric(12,2),
  retorno_obs text,
  motivo_descarte text,
  ordem integer,
  criado_por uuid default auth.uid(),
  criado_em timestamp with time zone not null default now(),
  atualizado_em timestamp with time zone not null default now(),
  concluido_em timestamp with time zone
);

create table if not exists public.projeto_nota (
  id uuid not null default gen_random_uuid(),
  escritorio_id uuid not null,
  projeto_id uuid not null,
  texto text not null,
  automatica boolean not null default false,
  autor uuid default auth.uid(),
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.regra (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  nome text not null,
  gatilho text not null,
  contem text,
  acao text not null,
  parametro text,
  dias integer not null default 0,
  ativo boolean not null default true,
  vezes integer not null default 0,
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.tag (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  nome text not null,
  cor text
);

create table if not exists public.tese (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  area text not null,
  codigo text not null,
  titulo text not null,
  rubrica text,
  gatilho text not null,
  texto_base text not null,
  pedido_modelo text,
  provas text,
  origem text,
  ativo boolean not null default true,
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.tese_candidata (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  area text,
  codigo text not null,
  titulo text,
  rubrica text,
  gatilho text,
  texto_base text,
  pedido_modelo text,
  provas text,
  origem text,
  tipo text not null default 'nova'::text,
  codigo_alvo text,
  justificativa text,
  status text not null default 'pendente'::text,
  criado_em timestamp with time zone not null default now(),
  decidido_em timestamp with time zone
);

create table if not exists public.timesheet (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  caso_id uuid,
  usuario_id uuid,
  data date not null,
  minutos integer not null,
  descricao text,
  faturavel boolean not null default true,
  valor_hora numeric(10,2),
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.tipo_caso (
  id uuid not null default uuid_generate_v4(),
  escritorio_id uuid not null,
  nome text not null,
  area text,
  polo text,
  checklist_id uuid,
  tarefas jsonb not null default '[]'::jsonb,
  campos jsonb not null default '[]'::jsonb,
  ordem integer not null default 0,
  ativo boolean not null default true,
  criado_em timestamp with time zone not null default now()
);

create table if not exists public.tribunal (
  sigla text not null,
  nome text not null,
  uf character(2),
  alias_datajud text,
  ativo boolean not null default true
);

create table if not exists public.tribunal_consulta (
  escritorio_id uuid not null,
  sigla text not null,
  manual boolean not null default false,
  ultima_consulta date,
  intervalo_dias integer not null default 15,
  link text,
  atualizado_em timestamp with time zone not null default now()
);

create table if not exists public.usuario (
  id uuid not null,
  escritorio_id uuid not null,
  nome text not null,
  email text not null,
  perfil perfil_acesso not null default 'estagiario'::perfil_acesso,
  telefone text,
  ativo boolean not null default true,
  criado_em timestamp with time zone not null default now(),
  permissoes jsonb not null default '{}'::jsonb
);


-- ============================================================ 2. CHAVES E VERIFICAÇÕES

alter table achado add constraint achado_area_check CHECK ((area = ANY (ARRAY['servidores-publicos'::text, 'servidores-educacao'::text, 'processo-disciplinar'::text, 'concursos-publicos'::text, 'acidente-de-trabalho'::text, 'redacao'::text])));

alter table achado add constraint achado_pkey PRIMARY KEY (id);

alter table achado add constraint achado_status_check CHECK ((status = ANY (ARRAY['pendente'::text, 'aprovado'::text, 'descartado'::text, 'incorporado'::text])));

alter table achado add constraint achado_tipo_check CHECK ((tipo = ANY (ARRAY['legislacao'::text, 'armadilha'::text, 'foro'::text, 'documento'::text, 'correcao'::text])));

alter table achado add constraint achado_verificacao_check CHECK ((verificacao = ANY (ARRAY['verificado'::text, 'fonte_secundaria'::text, 'nao_verificado'::text])));

alter table area_atuacao add constraint area_atuacao_escritorio_id_nome_key UNIQUE (escritorio_id, nome);

alter table area_atuacao add constraint area_atuacao_pkey PRIMARY KEY (id);

alter table assinatura add constraint assinatura_pkey PRIMARY KEY (id);

alter table auditoria add constraint auditoria_pkey PRIMARY KEY (id);

alter table banc_analise add constraint banc_analise_perfil_check CHECK ((perfil = ANY (ARRAY['inss'::text, 'bpc'::text, 'servidor'::text, 'correntista'::text, 'veiculo'::text, 'outro'::text])));

alter table banc_analise add constraint banc_analise_pkey PRIMARY KEY (id);

alter table banc_analise add constraint banc_analise_situacao_check CHECK ((situacao = ANY (ARRAY['aberta'::text, 'pedido_adm'::text, 'ajuizada'::text, 'encerrada'::text, 'arquivada'::text])));

alter table banc_contrato add constraint banc_contrato_entrevista_check CHECK ((entrevista = ANY (ARRAY['a_perguntar'::text, 'nega'::text, 'nao_lembra'::text, 'enganado'::text, 'reconhece'::text])));

alter table banc_contrato add constraint banc_contrato_pkey PRIMARY KEY (id);

alter table banc_contrato add constraint banc_contrato_produto_check CHECK ((produto = ANY (ARRAY['consignado'::text, 'rmc'::text, 'rcc'::text, 'pessoal'::text, 'veiculo'::text, 'outro'::text])));

alter table banc_desconto add constraint banc_desconto_pkey PRIMARY KEY (id);

alter table banc_documento add constraint banc_documento_canal_check CHECK ((canal = ANY (ARRAY['tela'::text, 'link'::text, 'drive'::text, 'chat'::text])));

alter table banc_documento add constraint banc_documento_legibilidade_check CHECK ((legibilidade = ANY (ARRAY['texto'::text, 'imagem'::text])));

alter table banc_documento add constraint banc_documento_pkey PRIMARY KEY (id);

alter table banc_documento add constraint banc_documento_status_check CHECK ((status = ANY (ARRAY['recebido'::text, 'conferido'::text, 'pendente'::text, 'lido'::text, 'erro'::text])));

alter table banc_documento add constraint banc_documento_tipo_check CHECK ((tipo = ANY (ARRAY['emprestimos_inss'::text, 'hiscre'::text, 'registrato'::text, 'extrato_bancario'::text, 'contrato'::text, 'trilha_assinatura'::text, 'fatura_cartao'::text, 'apolice'::text, 'protocolo_adm'::text, 'resposta_banco'::text, 'procuracao'::text, 'identidade'::text, 'residencia'::text, 'gratuidade'::text, 'medico'::text, 'outro'::text])));

alter table banc_documento add constraint banc_documento_titular_check CHECK ((titular = ANY (ARRAY['confere'::text, 'diverge'::text, 'a_conferir'::text])));

alter table banc_lancamento add constraint banc_lancamento_categoria_check CHECK ((categoria = ANY (ARRAY['tarifa'::text, 'cesta'::text, 'seguro'::text, 'capitalizacao'::text, 'emprestimo'::text, 'anuidade'::text, 'juros_mora'::text, 'outro'::text])));

alter table banc_lancamento add constraint banc_lancamento_pkey PRIMARY KEY (id);

alter table banc_media add constraint banc_media_pkey PRIMARY KEY (serie, mes);

alter table banc_pedido add constraint banc_pedido_canal_check CHECK ((canal = ANY (ARRAY['consumidor_gov'::text, 'bacen'::text, 'procon'::text, 'sac'::text, 'ouvidoria'::text, 'email'::text, 'outro'::text])));

alter table banc_pedido add constraint banc_pedido_exibiu_check CHECK ((exibiu = ANY (ARRAY['tudo'::text, 'parte'::text, 'nada'::text])));

alter table banc_pedido add constraint banc_pedido_pkey PRIMARY KEY (id);

alter table banc_pedido add constraint banc_pedido_situacao_check CHECK ((situacao = ANY (ARRAY['rascunho'::text, 'enviado'::text, 'respondido'::text, 'sem_resposta'::text])));

alter table bot_clique add constraint bot_clique_pkey PRIMARY KEY (codigo);

alter table bot_conversa add constraint bot_conversa_escritorio_id_telefone_key UNIQUE (escritorio_id, telefone);

alter table bot_conversa add constraint bot_conversa_estado_check CHECK ((estado = ANY (ARRAY['ativa'::text, 'humano'::text, 'encerrada'::text])));

alter table bot_conversa add constraint bot_conversa_pkey PRIMARY KEY (id);

alter table bot_conversa add constraint bot_conversa_urgencia_check CHECK ((urgencia = ANY (ARRAY['normal'::text, 'alta'::text, 'urgente'::text])));

alter table bot_conversao add constraint bot_conversao_conversa_id_nome_key UNIQUE (conversa_id, nome);

alter table bot_conversao add constraint bot_conversao_pkey PRIMARY KEY (id);

alter table bot_mensagem add constraint bot_mensagem_direcao_check CHECK ((direcao = ANY (ARRAY['entrada'::text, 'saida'::text])));

alter table bot_mensagem add constraint bot_mensagem_pkey PRIMARY KEY (id);

alter table bot_mensagem add constraint bot_mensagem_wamid_key UNIQUE (wamid);

alter table carteira_revisao add constraint carteira_revisao_caso_id_tese_codigo_key UNIQUE (caso_id, tese_codigo);

alter table carteira_revisao add constraint carteira_revisao_pkey PRIMARY KEY (id);

alter table casa_ambiente add constraint casa_ambiente_pkey PRIMARY KEY (id);

alter table casa_ambiente add constraint casa_ambiente_situacao_check CHECK ((situacao = ANY (ARRAY['a_fazer'::text, 'andamento'::text, 'pronto'::text])));

alter table casa_item add constraint casa_item_pkey PRIMARY KEY (id);

alter table casa_item add constraint casa_item_situacao_check CHECK ((situacao = ANY (ARRAY['a_orcar'::text, 'orcado'::text, 'contratado'::text, 'comprado'::text, 'entregue'::text, 'pronto'::text, 'cancelado'::text])));

alter table casa_item add constraint casa_item_tipo_check CHECK ((tipo = ANY (ARRAY['servico'::text, 'movel'::text, 'material'::text, 'eletro'::text, 'outro'::text])));

alter table casa_orcamento add constraint casa_orcamento_pkey PRIMARY KEY (id);

alter table caso add constraint caso_pkey PRIMARY KEY (id);

alter table caso add constraint caso_urgencia_ck CHECK ((urgencia = ANY (ARRAY['baixa'::text, 'normal'::text, 'alta'::text, 'critica'::text])));

alter table caso_documento add constraint caso_documento_pkey PRIMARY KEY (id);

alter table caso_tag add constraint caso_tag_pkey PRIMARY KEY (caso_id, tag_id);

alter table categoria_financeira add constraint categoria_financeira_escritorio_id_nome_key UNIQUE (escritorio_id, nome);

alter table categoria_financeira add constraint categoria_financeira_pkey PRIMARY KEY (id);

alter table certame add constraint certame_pkey PRIMARY KEY (id);

alter table checklist_modelo add constraint checklist_modelo_pkey PRIMARY KEY (id);

alter table cliente add constraint cliente_banco_tipo_conta_ck CHECK (((banco_tipo_conta IS NULL) OR (banco_tipo_conta = ANY (ARRAY['corrente'::text, 'poupanca'::text, 'salario'::text, 'pagamento'::text]))));

alter table cliente add constraint cliente_pix_tipo_ck CHECK (((pix_tipo IS NULL) OR (pix_tipo = ANY (ARRAY['cpf'::text, 'cnpj'::text, 'telefone'::text, 'email'::text, 'aleatoria'::text]))));

alter table cliente add constraint cliente_pkey PRIMARY KEY (id);

alter table coluna_caso add constraint coluna_caso_pkey PRIMARY KEY (id);

alter table config_api add constraint config_api_pkey PRIMARY KEY (escritorio_id);

alter table credito_api add constraint credito_api_pkey PRIMARY KEY (id);

alter table decisao add constraint decisao_pkey PRIMARY KEY (id);

alter table delegacao add constraint delegacao_pkey PRIMARY KEY (id);

alter table doc_texto add constraint doc_texto_pkey PRIMARY KEY (id);

alter table documento add constraint documento_pkey PRIMARY KEY (id);

alter table escritorio add constraint escritorio_pkey PRIMARY KEY (id);

alter table evento add constraint evento_formato_ck CHECK (((formato IS NULL) OR (formato = ANY (ARRAY['presencial'::text, 'video'::text, 'telefone'::text]))));

alter table evento add constraint evento_pkey PRIMARY KEY (id);

alter table evento add constraint evento_urgencia_ck CHECK ((urgencia = ANY (ARRAY['baixa'::text, 'normal'::text, 'alta'::text, 'critica'::text])));

alter table familia add constraint familia_pkey PRIMARY KEY (id);

alter table familia_membro add constraint familia_membro_papel_check CHECK ((papel = ANY (ARRAY['titular'::text, 'membro'::text])));

alter table familia_membro add constraint familia_membro_pkey PRIMARY KEY (id);

alter table fato add constraint fato_pkey PRIMARY KEY (id);

alter table feriado add constraint feriado_data_ambito_uf_tribunal_sigla_key UNIQUE (data, ambito, uf, tribunal_sigla);

alter table feriado add constraint feriado_pkey PRIMARY KEY (id);

alter table ficha add constraint ficha_pkey PRIMARY KEY (id);

alter table ficha_modelo add constraint ficha_modelo_pkey PRIMARY KEY (id);

alter table google_conta add constraint google_conta_dono_id_key UNIQUE (dono_id);

alter table google_conta add constraint google_conta_pkey PRIMARY KEY (id);

alter table google_link add constraint google_link_dono_id_google_id_key UNIQUE (dono_id, google_id);

alter table google_link add constraint google_link_pkey PRIMARY KEY (id);

alter table google_link add constraint google_link_qual_check CHECK ((qual = ANY (ARRAY['prazo'::text, 'evento'::text, 'prescricao'::text])));

alter table google_link add constraint google_link_qual_ref_key UNIQUE (qual, ref);

alter table historico add constraint historico_pkey PRIMARY KEY (id);

alter table honorario add constraint honorario_pkey PRIMARY KEY (id);

alter table informativo_rascunho add constraint informativo_rascunho_caso_id_contexto_hash_key UNIQUE (caso_id, contexto_hash);

alter table informativo_rascunho add constraint informativo_rascunho_pkey PRIMARY KEY (id);

alter table informativo_rascunho add constraint informativo_rascunho_relevancia_check CHECK ((relevancia = ANY (ARRAY['alta'::text, 'media'::text, 'baixa'::text])));

alter table informativo_rascunho add constraint informativo_rascunho_status_check CHECK ((status = ANY (ARRAY['rascunho'::text, 'aprovado'::text, 'descartado'::text, 'enviado'::text])));

alter table interacao add constraint interacao_pkey PRIMARY KEY (id);

alter table intimacao add constraint intimacao_hash_djen_key UNIQUE (hash_djen);

alter table intimacao add constraint intimacao_pkey PRIMARY KEY (id);

alter table intimacao add constraint intimacao_triagem_valida CHECK (((triagem IS NULL) OR (triagem = ANY (ARRAY['exige_ato'::text, 'prazo_outra_parte'::text, 'so_ciencia'::text, 'duplicada'::text, 'indefinida'::text]))));

alter table lancamento add constraint lancamento_percentual_parceiro_ck CHECK (((percentual_parceiro IS NULL) OR ((percentual_parceiro > (0)::numeric) AND (percentual_parceiro < (100)::numeric))));

alter table lancamento add constraint lancamento_pkey PRIMARY KEY (id);

alter table lead add constraint lead_desfecho_ck CHECK (((desfecho IS NULL) OR (desfecho = ANY (ARRAY['contratou'::text, 'nao_contratou'::text, 'nao_compareceu'::text]))));

alter table lead add constraint lead_pkey PRIMARY KEY (id);

alter table meta add constraint meta_escritorio_id_indicador_area_id_competencia_key UNIQUE (escritorio_id, indicador, area_id, competencia);

alter table meta add constraint meta_pkey PRIMARY KEY (id);

alter table minuta add constraint minuta_pkey PRIMARY KEY (id);

alter table movimentacao add constraint movimentacao_pkey PRIMARY KEY (id);

alter table movimentacao add constraint movimentacao_processo_id_hash_origem_key UNIQUE (processo_id, hash_origem);

alter table movimento_dicionario add constraint movimento_dicionario_pkey PRIMARY KEY (codigo);

alter table nfse_config add constraint nfse_config_ambiente_check CHECK ((ambiente = ANY (ARRAY[1, 2])));

alter table nfse_config add constraint nfse_config_cod_nbs_check CHECK (((cod_nbs IS NULL) OR (cod_nbs ~ '^[0-9]{9}$'::text)));

alter table nfse_config add constraint nfse_config_cod_trib_nac_check CHECK ((cod_trib_nac ~ '^[0-9]{6}$'::text));

alter table nfse_config add constraint nfse_config_pkey PRIMARY KEY (escritorio_id);

alter table nfse_config add constraint nfse_config_reg_ap_trib_sn_check CHECK ((reg_ap_trib_sn = ANY (ARRAY[1, 2, 3])));

alter table nfse_config add constraint nfse_config_serie_check CHECK (((serie ~ '^[0-9]{1,5}$'::text) AND (((serie)::integer >= 1) AND ((serie)::integer <= 49999))));

alter table nota_fiscal add constraint nota_fiscal_ambiente_check CHECK ((ambiente = ANY (ARRAY[1, 2])));

alter table nota_fiscal add constraint nota_fiscal_chave_acesso_key UNIQUE (chave_acesso);

alter table nota_fiscal add constraint nota_fiscal_dps_api_ck CHECK (((origem = ANY (ARRAY['portal'::text, 'importada'::text])) OR (situacao = 'rascunho'::text) OR ((serie IS NOT NULL) AND (numero_dps IS NOT NULL) AND (id_dps IS NOT NULL))));

alter table nota_fiscal add constraint nota_fiscal_escritorio_id_ambiente_serie_numero_dps_key UNIQUE (escritorio_id, ambiente, serie, numero_dps);

alter table nota_fiscal add constraint nota_fiscal_origem_ck CHECK ((origem = ANY (ARRAY['api'::text, 'portal'::text, 'importada'::text])));

alter table nota_fiscal add constraint nota_fiscal_pkey PRIMARY KEY (id);

alter table nota_fiscal add constraint nota_fiscal_situacao_check CHECK ((situacao = ANY (ARRAY['rascunho'::text, 'enviando'::text, 'emitida'::text, 'rejeitada'::text, 'cancelada'::text])));

alter table nota_fiscal add constraint nota_fiscal_valor_servico_check CHECK ((valor_servico > (0)::numeric));

alter table oab add constraint oab_numero_uf_key UNIQUE (numero, uf);

alter table oab add constraint oab_pkey PRIMARY KEY (id);

alter table origem_captacao add constraint origem_captacao_escritorio_id_nome_key UNIQUE (escritorio_id, nome);

alter table origem_captacao add constraint origem_captacao_pkey PRIMARY KEY (id);

alter table parceiro add constraint parceiro_pkey PRIMARY KEY (id);

alter table parceria add constraint parceria_pkey PRIMARY KEY (id);

alter table parceria_membro add constraint parceria_membro_pkey PRIMARY KEY (id);

alter table parceria_recado add constraint parceria_recado_pkey PRIMARY KEY (id);

alter table parte add constraint parte_pkey PRIMARY KEY (id);

alter table peca_absorvida add constraint peca_absorvida_pkey PRIMARY KEY (id);

alter table pessoal_cartao add constraint pessoal_cartao_pkey PRIMARY KEY (id);

alter table pessoal_cartao_credito add constraint pessoal_cartao_credito_dia_fechamento_check CHECK (((dia_fechamento >= 1) AND (dia_fechamento <= 31)));

alter table pessoal_cartao_credito add constraint pessoal_cartao_credito_dia_vencimento_check CHECK (((dia_vencimento >= 1) AND (dia_vencimento <= 31)));

alter table pessoal_cartao_credito add constraint pessoal_cartao_credito_pkey PRIMARY KEY (id);

alter table pessoal_categoria add constraint pessoal_categoria_dono_id_nome_key UNIQUE (dono_id, nome);

alter table pessoal_categoria add constraint pessoal_categoria_pkey PRIMARY KEY (id);

alter table pessoal_conta add constraint pessoal_conta_pkey PRIMARY KEY (id);

alter table pessoal_extrato add constraint pessoal_extrato_pkey PRIMARY KEY (id);

alter table pessoal_fin_parcela add constraint pessoal_fin_parcela_financiamento_id_competencia_key UNIQUE (financiamento_id, competencia);

alter table pessoal_fin_parcela add constraint pessoal_fin_parcela_pkey PRIMARY KEY (id);

alter table pessoal_financiamento add constraint pessoal_financiamento_pkey PRIMARY KEY (id);

alter table pessoal_lancamento add constraint pessoal_lancamento_pkey PRIMARY KEY (id);

alter table pessoal_meta add constraint pessoal_meta_pkey PRIMARY KEY (id);

alter table pessoal_pontos add constraint pessoal_pontos_pkey PRIMARY KEY (id);

alter table pessoal_pontos add constraint pessoal_pontos_unidade_check CHECK ((unidade = ANY (ARRAY['dolar'::text, 'real'::text])));

alter table pessoal_projeto add constraint pessoal_projeto_pkey PRIMARY KEY (id);

alter table pessoal_recorrente add constraint pessoal_recorrente_forma_check CHECK ((forma = ANY (ARRAY['boleto'::text, 'cartao'::text])));

alter table pessoal_recorrente add constraint pessoal_recorrente_pkey PRIMARY KEY (id);

alter table pessoal_regra add constraint pessoal_regra_pkey PRIMARY KEY (id);

alter table planejamento add constraint planejamento_escritorio_id_semana_de_key UNIQUE (escritorio_id, semana_de);

alter table planejamento add constraint planejamento_pkey PRIMARY KEY (id);

alter table plano_investimento add constraint plano_investimento_pkey PRIMARY KEY (escritorio_id);

alter table playbook add constraint playbook_pkey PRIMARY KEY (id);

alter table prazo add constraint prazo_pkey PRIMARY KEY (id);

alter table prazo add constraint prazo_resultado_check CHECK ((resultado = ANY (ARRAY['favoravel'::text, 'parcial'::text, 'desfavoravel'::text])));

alter table precedente add constraint precedente_escritorio_id_tribunal_numero_key UNIQUE (escritorio_id, tribunal, numero);

alter table precedente add constraint precedente_pkey PRIMARY KEY (id);

alter table preferencia add constraint preferencia_escritorio_id_chave_key UNIQUE (escritorio_id, chave);

alter table preferencia add constraint preferencia_pkey PRIMARY KEY (id);

alter table prev_analise add constraint prev_analise_pkey PRIMARY KEY (id);

alter table prev_analise add constraint prev_analise_sexo_check CHECK ((sexo = ANY (ARRAY['F'::text, 'M'::text])));

alter table prev_analise add constraint prev_analise_situacao_check CHECK ((situacao = ANY (ARRAY['aberta'::text, 'requerida'::text, 'concedida'::text, 'indeferida'::text, 'judicial'::text, 'arquivada'::text])));

alter table prev_atualizacao add constraint prev_atualizacao_chave_key UNIQUE (chave);

alter table prev_atualizacao add constraint prev_atualizacao_fonte_check CHECK ((fonte = ANY (ARRAY['dou'::text, 'cnj'::text, 'cjf'::text, 'ibge'::text, 'manual'::text])));

alter table prev_atualizacao add constraint prev_atualizacao_pkey PRIMARY KEY (id);

alter table prev_atualizacao add constraint prev_atualizacao_status_check CHECK ((status = ANY (ARRAY['pendente'::text, 'incorporado'::text, 'descartado'::text])));

alter table prev_atualizacao add constraint prev_atualizacao_tipo_check CHECK ((tipo = ANY (ARRAY['norma'::text, 'jurisprudencia'::text, 'indice'::text, 'noticia'::text])));

alter table prev_cnj_visto add constraint prev_cnj_visto_pkey PRIMARY KEY (chave);

alter table prev_documento add constraint prev_documento_pkey PRIMARY KEY (id);

alter table prev_documento add constraint prev_documento_status_check CHECK ((status = ANY (ARRAY['guardado'::text, 'lendo'::text, 'lido'::text, 'erro'::text])));

alter table prev_documento add constraint prev_documento_tipo_check CHECK ((tipo = ANY (ARRAY['processo'::text, 'decisao'::text, 'ppp'::text, 'ltcat'::text, 'laudo'::text, 'ctps'::text, 'outro'::text])));

alter table prev_indice add constraint prev_indice_pkey PRIMARY KEY (competencia);

alter table prev_norma add constraint prev_norma_categoria_check CHECK ((categoria = ANY (ARRAY['legislacao'::text, 'jurisprudencia'::text, 'publicacao'::text])));

alter table prev_norma add constraint prev_norma_chave_key UNIQUE (chave);

alter table prev_norma add constraint prev_norma_origem_check CHECK ((origem = ANY (ARRAY['acervo'::text, 'robo'::text, 'manual'::text])));

alter table prev_norma add constraint prev_norma_pkey PRIMARY KEY (id);

alter table prev_parametro add constraint prev_parametro_pkey PRIMARY KEY (id);

alter table prev_parametro add constraint prev_parametro_tipo_check CHECK ((tipo = ANY (ARRAY['salario_minimo'::text, 'teto'::text, 'limite_reclusao'::text])));

alter table prev_parametro add constraint prev_parametro_tipo_inicio_key UNIQUE (tipo, inicio);

alter table prev_parametro add constraint prev_parametro_valor_check CHECK ((valor > (0)::numeric));

alter table prev_pendencia add constraint prev_pendencia_origem_check CHECK ((origem = ANY (ARRAY['cnis'::text, 'sistema'::text, 'manual'::text])));

alter table prev_pendencia add constraint prev_pendencia_pkey PRIMARY KEY (id);

alter table prev_remuneracao add constraint prev_remuneracao_origem_check CHECK ((origem = ANY (ARRAY['cnis'::text, 'manual'::text])));

alter table prev_remuneracao add constraint prev_remuneracao_pkey PRIMARY KEY (id);

alter table prev_robo_execucao add constraint prev_robo_execucao_pkey PRIMARY KEY (id);

alter table prev_simulacao add constraint prev_simulacao_pkey PRIMARY KEY (id);

alter table prev_sobrevida add constraint prev_sobrevida_pkey PRIMARY KEY (ano_tabua, idade);

alter table prev_vinculo add constraint prev_vinculo_especial_check CHECK ((especial = ANY (ARRAY['15'::text, '20'::text, '25'::text])));

alter table prev_vinculo add constraint prev_vinculo_origem_check CHECK ((origem = ANY (ARRAY['cnis'::text, 'manual'::text])));

alter table prev_vinculo add constraint prev_vinculo_pcd_check CHECK ((pcd = ANY (ARRAY['leve'::text, 'moderada'::text, 'grave'::text])));

alter table prev_vinculo add constraint prev_vinculo_pkey PRIMARY KEY (id);

alter table prev_vinculo add constraint prev_vinculo_tipo_check CHECK ((tipo = ANY (ARRAY['empregado'::text, 'domestico'::text, 'avulso'::text, 'individual'::text, 'facultativo'::text, 'segurado_especial'::text, 'beneficio'::text, 'rpps'::text, 'outro'::text])));

alter table processo add constraint processo_escritorio_id_numero_cnj_key UNIQUE (escritorio_id, numero_cnj);

alter table processo add constraint processo_pkey PRIMARY KEY (id);

alter table projeto add constraint projeto_fase_check CHECK ((fase = ANY (ARRAY['ideia'::text, 'analise'::text, 'aprovada'::text, 'execucao'::text, 'concluida'::text, 'descartada'::text])));

alter table projeto add constraint projeto_pkey PRIMARY KEY (id);

alter table projeto_nota add constraint projeto_nota_pkey PRIMARY KEY (id);

alter table regra add constraint regra_pkey PRIMARY KEY (id);

alter table tag add constraint tag_escritorio_id_nome_key UNIQUE (escritorio_id, nome);

alter table tag add constraint tag_pkey PRIMARY KEY (id);

alter table tese add constraint tese_escritorio_id_codigo_key UNIQUE (escritorio_id, codigo);

alter table tese add constraint tese_pkey PRIMARY KEY (id);

alter table tese_candidata add constraint tese_candidata_pkey PRIMARY KEY (id);

alter table tese_candidata add constraint tese_candidata_status_check CHECK ((status = ANY (ARRAY['pendente'::text, 'aprovada'::text, 'descartada'::text])));

alter table tese_candidata add constraint tese_candidata_tipo_check CHECK ((tipo = ANY (ARRAY['nova'::text, 'refinamento'::text])));

alter table timesheet add constraint timesheet_pkey PRIMARY KEY (id);

alter table tipo_caso add constraint tipo_caso_pkey PRIMARY KEY (id);

alter table tribunal add constraint tribunal_pkey PRIMARY KEY (sigla);

alter table tribunal_consulta add constraint tribunal_consulta_intervalo_dias_check CHECK (((intervalo_dias >= 1) AND (intervalo_dias <= 180)));

alter table tribunal_consulta add constraint tribunal_consulta_pkey PRIMARY KEY (escritorio_id, sigla);

alter table usuario add constraint usuario_email_key UNIQUE (email);

alter table usuario add constraint usuario_pkey PRIMARY KEY (id);


-- ============================================================ 3. CHAVES ESTRANGEIRAS

alter table area_atuacao add constraint area_atuacao_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table assinatura add constraint assinatura_caso_id_fkey FOREIGN KEY (caso_id) REFERENCES caso(id) ON DELETE CASCADE;

alter table assinatura add constraint assinatura_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table banc_analise add constraint banc_analise_caso_id_fkey FOREIGN KEY (caso_id) REFERENCES caso(id) ON DELETE CASCADE;

alter table banc_analise add constraint banc_analise_cliente_id_fkey FOREIGN KEY (cliente_id) REFERENCES cliente(id) ON DELETE SET NULL;

alter table banc_analise add constraint banc_analise_criado_por_fkey FOREIGN KEY (criado_por) REFERENCES usuario(id) ON DELETE SET NULL;

alter table banc_analise add constraint banc_analise_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table banc_contrato add constraint banc_contrato_analise_id_fkey FOREIGN KEY (analise_id) REFERENCES banc_analise(id) ON DELETE CASCADE;

alter table banc_contrato add constraint banc_contrato_documento_id_fkey FOREIGN KEY (documento_id) REFERENCES banc_documento(id) ON DELETE SET NULL;

alter table banc_contrato add constraint banc_contrato_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table banc_desconto add constraint banc_desconto_analise_id_fkey FOREIGN KEY (analise_id) REFERENCES banc_analise(id) ON DELETE CASCADE;

alter table banc_desconto add constraint banc_desconto_documento_id_fkey FOREIGN KEY (documento_id) REFERENCES banc_documento(id) ON DELETE CASCADE;

alter table banc_desconto add constraint banc_desconto_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table banc_documento add constraint banc_documento_analise_id_fkey FOREIGN KEY (analise_id) REFERENCES banc_analise(id) ON DELETE CASCADE;

alter table banc_documento add constraint banc_documento_criado_por_fkey FOREIGN KEY (criado_por) REFERENCES usuario(id) ON DELETE SET NULL;

alter table banc_documento add constraint banc_documento_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table banc_lancamento add constraint banc_lancamento_analise_id_fkey FOREIGN KEY (analise_id) REFERENCES banc_analise(id) ON DELETE CASCADE;

alter table banc_lancamento add constraint banc_lancamento_documento_id_fkey FOREIGN KEY (documento_id) REFERENCES banc_documento(id) ON DELETE CASCADE;

alter table banc_lancamento add constraint banc_lancamento_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table banc_pedido add constraint banc_pedido_analise_id_fkey FOREIGN KEY (analise_id) REFERENCES banc_analise(id) ON DELETE CASCADE;

alter table banc_pedido add constraint banc_pedido_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table banc_pedido add constraint banc_pedido_prazo_id_fkey FOREIGN KEY (prazo_id) REFERENCES prazo(id) ON DELETE SET NULL;

alter table bot_conversa add constraint bot_conversa_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table bot_conversa add constraint bot_conversa_ficha_id_fkey FOREIGN KEY (ficha_id) REFERENCES ficha(id) ON DELETE SET NULL;

alter table bot_conversa add constraint bot_conversa_lead_id_fkey FOREIGN KEY (lead_id) REFERENCES lead(id) ON DELETE SET NULL;

alter table bot_conversao add constraint bot_conversao_conversa_id_fkey FOREIGN KEY (conversa_id) REFERENCES bot_conversa(id) ON DELETE CASCADE;

alter table bot_mensagem add constraint bot_mensagem_conversa_id_fkey FOREIGN KEY (conversa_id) REFERENCES bot_conversa(id) ON DELETE CASCADE;

alter table carteira_revisao add constraint carteira_revisao_caso_id_fkey FOREIGN KEY (caso_id) REFERENCES caso(id) ON DELETE CASCADE;

alter table carteira_revisao add constraint carteira_revisao_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table casa_ambiente add constraint casa_ambiente_familia_id_fkey FOREIGN KEY (familia_id) REFERENCES familia(id) ON DELETE CASCADE;

alter table casa_item add constraint casa_item_ambiente_id_fkey FOREIGN KEY (ambiente_id) REFERENCES casa_ambiente(id) ON DELETE SET NULL;

alter table casa_item add constraint casa_item_familia_id_fkey FOREIGN KEY (familia_id) REFERENCES familia(id) ON DELETE CASCADE;

alter table casa_item add constraint casa_item_orcamento_id_fkey FOREIGN KEY (orcamento_id) REFERENCES casa_orcamento(id) ON DELETE SET NULL;

alter table casa_orcamento add constraint casa_orcamento_familia_id_fkey FOREIGN KEY (familia_id) REFERENCES familia(id) ON DELETE CASCADE;

alter table casa_orcamento add constraint casa_orcamento_item_id_fkey FOREIGN KEY (item_id) REFERENCES casa_item(id) ON DELETE CASCADE;

alter table caso add constraint caso_area_id_fkey FOREIGN KEY (area_id) REFERENCES area_atuacao(id);

alter table caso add constraint caso_certame_id_fkey FOREIGN KEY (certame_id) REFERENCES certame(id) ON DELETE SET NULL;

alter table caso add constraint caso_cliente_id_fkey FOREIGN KEY (cliente_id) REFERENCES cliente(id) ON DELETE SET NULL;

alter table caso add constraint caso_coluna_id_fkey FOREIGN KEY (coluna_id) REFERENCES coluna_caso(id) ON DELETE SET NULL;

alter table caso add constraint caso_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table caso add constraint caso_origem2_id_fkey FOREIGN KEY (origem2_id) REFERENCES origem_captacao(id);

alter table caso add constraint caso_origem_id_fkey FOREIGN KEY (origem_id) REFERENCES origem_captacao(id);

alter table caso add constraint caso_parceria_id_fkey FOREIGN KEY (parceria_id) REFERENCES parceria(id) ON DELETE SET NULL;

alter table caso add constraint caso_responsavel_id_fkey FOREIGN KEY (responsavel_id) REFERENCES usuario(id) ON DELETE SET NULL;

alter table caso add constraint caso_tipo_caso_id_fkey FOREIGN KEY (tipo_caso_id) REFERENCES tipo_caso(id) ON DELETE SET NULL;

alter table caso_documento add constraint caso_documento_caso_id_fkey FOREIGN KEY (caso_id) REFERENCES caso(id) ON DELETE CASCADE;

alter table caso_documento add constraint caso_documento_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table caso_tag add constraint caso_tag_caso_id_fkey FOREIGN KEY (caso_id) REFERENCES caso(id) ON DELETE CASCADE;

alter table caso_tag add constraint caso_tag_tag_id_fkey FOREIGN KEY (tag_id) REFERENCES tag(id) ON DELETE CASCADE;

alter table categoria_financeira add constraint categoria_financeira_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table certame add constraint certame_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table checklist_modelo add constraint checklist_modelo_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table cliente add constraint cliente_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table cliente add constraint cliente_origem2_id_fkey FOREIGN KEY (origem2_id) REFERENCES origem_captacao(id);

alter table cliente add constraint cliente_origem_id_fkey FOREIGN KEY (origem_id) REFERENCES origem_captacao(id);

alter table cliente add constraint cliente_parceria_id_fkey FOREIGN KEY (parceria_id) REFERENCES parceria(id) ON DELETE SET NULL;

alter table coluna_caso add constraint coluna_caso_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table config_api add constraint config_api_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table credito_api add constraint credito_api_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table decisao add constraint decisao_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table delegacao add constraint delegacao_caso_id_fkey FOREIGN KEY (caso_id) REFERENCES caso(id) ON DELETE SET NULL;

alter table delegacao add constraint delegacao_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table delegacao add constraint delegacao_lancamento_id_fkey FOREIGN KEY (lancamento_id) REFERENCES lancamento(id) ON DELETE SET NULL;

alter table delegacao add constraint delegacao_parceiro_id_fkey FOREIGN KEY (parceiro_id) REFERENCES parceiro(id) ON DELETE CASCADE;

alter table delegacao add constraint delegacao_processo_id_fkey FOREIGN KEY (processo_id) REFERENCES processo(id) ON DELETE SET NULL;

alter table doc_texto add constraint doc_texto_caso_id_fkey FOREIGN KEY (caso_id) REFERENCES caso(id) ON DELETE CASCADE;

alter table doc_texto add constraint doc_texto_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table documento add constraint documento_caso_id_fkey FOREIGN KEY (caso_id) REFERENCES caso(id) ON DELETE SET NULL;

alter table documento add constraint documento_enviado_por_fkey FOREIGN KEY (enviado_por) REFERENCES usuario(id);

alter table documento add constraint documento_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table documento add constraint documento_processo_id_fkey FOREIGN KEY (processo_id) REFERENCES processo(id) ON DELETE SET NULL;

alter table evento add constraint evento_caso_id_fkey FOREIGN KEY (caso_id) REFERENCES caso(id) ON DELETE SET NULL;

alter table evento add constraint evento_cliente_id_fkey FOREIGN KEY (cliente_id) REFERENCES cliente(id) ON DELETE SET NULL;

alter table evento add constraint evento_criado_por_fkey FOREIGN KEY (criado_por) REFERENCES usuario(id);

alter table evento add constraint evento_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table evento add constraint evento_lead_id_fkey FOREIGN KEY (lead_id) REFERENCES lead(id) ON DELETE SET NULL;

alter table evento add constraint evento_parceria_id_fkey FOREIGN KEY (parceria_id) REFERENCES parceria(id) ON DELETE SET NULL;

alter table evento add constraint evento_processo_id_fkey FOREIGN KEY (processo_id) REFERENCES processo(id) ON DELETE SET NULL;

alter table evento add constraint evento_projeto_id_fkey FOREIGN KEY (projeto_id) REFERENCES projeto(id) ON DELETE SET NULL;

alter table evento add constraint evento_responsavel_id_fkey FOREIGN KEY (responsavel_id) REFERENCES usuario(id) ON DELETE SET NULL;

alter table familia_membro add constraint familia_membro_familia_id_fkey FOREIGN KEY (familia_id) REFERENCES familia(id) ON DELETE CASCADE;

alter table fato add constraint fato_caso_id_fkey FOREIGN KEY (caso_id) REFERENCES caso(id) ON DELETE CASCADE;

alter table fato add constraint fato_documento_id_fkey FOREIGN KEY (documento_id) REFERENCES documento(id) ON DELETE SET NULL;

alter table fato add constraint fato_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table feriado add constraint feriado_tribunal_sigla_fkey FOREIGN KEY (tribunal_sigla) REFERENCES tribunal(sigla);

alter table ficha add constraint ficha_caso_id_fkey FOREIGN KEY (caso_id) REFERENCES caso(id) ON DELETE SET NULL;

alter table ficha add constraint ficha_cliente_id_fkey FOREIGN KEY (cliente_id) REFERENCES cliente(id) ON DELETE SET NULL;

alter table ficha add constraint ficha_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id);

alter table ficha add constraint ficha_lead_id_fkey FOREIGN KEY (lead_id) REFERENCES lead(id) ON DELETE SET NULL;

alter table ficha add constraint ficha_modelo_id_fkey FOREIGN KEY (modelo_id) REFERENCES ficha_modelo(id);

alter table ficha_modelo add constraint ficha_modelo_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id);

alter table google_conta add constraint google_conta_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id);

alter table historico add constraint historico_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table historico add constraint historico_usuario_id_fkey FOREIGN KEY (usuario_id) REFERENCES usuario(id);

alter table honorario add constraint honorario_caso_fk FOREIGN KEY (caso_id) REFERENCES caso(id) ON DELETE RESTRICT;

alter table informativo_rascunho add constraint informativo_rascunho_caso_id_fkey FOREIGN KEY (caso_id) REFERENCES caso(id) ON DELETE CASCADE;

alter table informativo_rascunho add constraint informativo_rascunho_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table informativo_rascunho add constraint informativo_rascunho_processo_id_fkey FOREIGN KEY (processo_id) REFERENCES processo(id) ON DELETE SET NULL;

alter table interacao add constraint interacao_caso_id_fkey FOREIGN KEY (caso_id) REFERENCES caso(id) ON DELETE CASCADE;

alter table interacao add constraint interacao_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table interacao add constraint interacao_usuario_id_fkey FOREIGN KEY (usuario_id) REFERENCES usuario(id);

alter table intimacao add constraint intimacao_caso_id_fkey FOREIGN KEY (caso_id) REFERENCES caso(id) ON DELETE SET NULL;

alter table intimacao add constraint intimacao_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table intimacao add constraint intimacao_lida_por_fkey FOREIGN KEY (lida_por) REFERENCES usuario(id);

alter table intimacao add constraint intimacao_parceria_id_fkey FOREIGN KEY (parceria_id) REFERENCES parceria(id) ON DELETE SET NULL;

alter table intimacao add constraint intimacao_processo_id_fkey FOREIGN KEY (processo_id) REFERENCES processo(id) ON DELETE SET NULL;

alter table intimacao add constraint intimacao_tribunal_sigla_fkey FOREIGN KEY (tribunal_sigla) REFERENCES tribunal(sigla);

alter table lancamento add constraint lancamento_caso_id_fkey FOREIGN KEY (caso_id) REFERENCES caso(id) ON DELETE SET NULL;

alter table lancamento add constraint lancamento_categoria_id_fkey FOREIGN KEY (categoria_id) REFERENCES categoria_financeira(id) ON DELETE SET NULL;

alter table lancamento add constraint lancamento_cliente_id_fkey FOREIGN KEY (cliente_id) REFERENCES cliente(id) ON DELETE SET NULL;

alter table lancamento add constraint lancamento_criado_por_fkey FOREIGN KEY (criado_por) REFERENCES usuario(id);

alter table lancamento add constraint lancamento_distribuicao_para_fkey FOREIGN KEY (distribuicao_para) REFERENCES usuario(id) ON DELETE SET NULL;

alter table lancamento add constraint lancamento_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table lancamento add constraint lancamento_honorario_id_fkey FOREIGN KEY (honorario_id) REFERENCES honorario(id) ON DELETE SET NULL;

alter table lancamento add constraint lancamento_nota_fiscal_id_fkey FOREIGN KEY (nota_fiscal_id) REFERENCES nota_fiscal(id) ON DELETE SET NULL;

alter table lancamento add constraint lancamento_parceiro_id_fkey FOREIGN KEY (parceiro_id) REFERENCES parceiro(id) ON DELETE SET NULL;

alter table lancamento add constraint lancamento_parceria_id_fkey FOREIGN KEY (parceria_id) REFERENCES parceria(id) ON DELETE SET NULL;

alter table lead add constraint lead_area_id_fkey FOREIGN KEY (area_id) REFERENCES area_atuacao(id);

alter table lead add constraint lead_caso_id_fkey FOREIGN KEY (caso_id) REFERENCES caso(id);

alter table lead add constraint lead_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table lead add constraint lead_origem2_id_fkey FOREIGN KEY (origem2_id) REFERENCES origem_captacao(id);

alter table lead add constraint lead_origem_id_fkey FOREIGN KEY (origem_id) REFERENCES origem_captacao(id);

alter table lead add constraint lead_parceria_id_fkey FOREIGN KEY (parceria_id) REFERENCES parceria(id) ON DELETE SET NULL;

alter table lead add constraint lead_responsavel_id_fkey FOREIGN KEY (responsavel_id) REFERENCES usuario(id);

alter table meta add constraint meta_area_id_fkey FOREIGN KEY (area_id) REFERENCES area_atuacao(id);

alter table meta add constraint meta_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table minuta add constraint minuta_caso_id_fkey FOREIGN KEY (caso_id) REFERENCES caso(id) ON DELETE CASCADE;

alter table minuta add constraint minuta_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table movimentacao add constraint movimentacao_processo_id_fkey FOREIGN KEY (processo_id) REFERENCES processo(id) ON DELETE CASCADE;

alter table nfse_config add constraint nfse_config_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table nota_fiscal add constraint nota_fiscal_caso_id_fkey FOREIGN KEY (caso_id) REFERENCES caso(id) ON DELETE SET NULL;

alter table nota_fiscal add constraint nota_fiscal_cliente_id_fkey FOREIGN KEY (cliente_id) REFERENCES cliente(id) ON DELETE SET NULL;

alter table nota_fiscal add constraint nota_fiscal_criado_por_fkey FOREIGN KEY (criado_por) REFERENCES usuario(id) ON DELETE SET NULL;

alter table nota_fiscal add constraint nota_fiscal_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table nota_fiscal add constraint nota_fiscal_lancamento_id_fkey FOREIGN KEY (lancamento_id) REFERENCES lancamento(id) ON DELETE SET NULL;

alter table nota_fiscal add constraint nota_fiscal_parceiro_id_fkey FOREIGN KEY (parceiro_id) REFERENCES parceiro(id) ON DELETE SET NULL;

alter table oab add constraint oab_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table oab add constraint oab_usuario_id_fkey FOREIGN KEY (usuario_id) REFERENCES usuario(id) ON DELETE CASCADE;

alter table origem_captacao add constraint origem_captacao_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table origem_captacao add constraint origem_captacao_parceria_id_fkey FOREIGN KEY (parceria_id) REFERENCES parceria(id) ON DELETE SET NULL;

alter table parceiro add constraint parceiro_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table parceria add constraint parceria_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table parceria add constraint parceria_parceiro_id_fkey FOREIGN KEY (parceiro_id) REFERENCES parceiro(id) ON DELETE SET NULL;

alter table parceria_membro add constraint parceria_membro_parceria_id_fkey FOREIGN KEY (parceria_id) REFERENCES parceria(id) ON DELETE CASCADE;

alter table parceria_recado add constraint parceria_recado_caso_id_fkey FOREIGN KEY (caso_id) REFERENCES caso(id) ON DELETE CASCADE;

alter table parceria_recado add constraint parceria_recado_parceria_id_fkey FOREIGN KEY (parceria_id) REFERENCES parceria(id) ON DELETE CASCADE;

alter table parte add constraint parte_caso_id_fkey FOREIGN KEY (caso_id) REFERENCES caso(id) ON DELETE CASCADE;

alter table parte add constraint parte_processo_id_fkey FOREIGN KEY (processo_id) REFERENCES processo(id) ON DELETE CASCADE;

alter table peca_absorvida add constraint peca_absorvida_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table pessoal_cartao add constraint pessoal_cartao_familia_id_fkey FOREIGN KEY (familia_id) REFERENCES familia(id) ON DELETE CASCADE;

alter table pessoal_cartao add constraint pessoal_cartao_pessoa_id_fkey FOREIGN KEY (pessoa_id) REFERENCES familia_membro(id) ON DELETE SET NULL;

alter table pessoal_cartao_credito add constraint pessoal_cartao_credito_familia_id_fkey FOREIGN KEY (familia_id) REFERENCES familia(id) ON DELETE CASCADE;

alter table pessoal_cartao_credito add constraint pessoal_cartao_credito_titular_id_fkey FOREIGN KEY (titular_id) REFERENCES familia_membro(id) ON DELETE SET NULL;

alter table pessoal_categoria add constraint pessoal_categoria_dono_id_fkey FOREIGN KEY (dono_id) REFERENCES usuario(id) ON DELETE CASCADE;

alter table pessoal_categoria add constraint pessoal_categoria_familia_id_fkey FOREIGN KEY (familia_id) REFERENCES familia(id) ON DELETE CASCADE;

alter table pessoal_conta add constraint pessoal_conta_dono_id_fkey FOREIGN KEY (dono_id) REFERENCES usuario(id) ON DELETE CASCADE;

alter table pessoal_conta add constraint pessoal_conta_familia_id_fkey FOREIGN KEY (familia_id) REFERENCES familia(id) ON DELETE CASCADE;

alter table pessoal_extrato add constraint pessoal_extrato_cartao_id_fkey FOREIGN KEY (cartao_id) REFERENCES pessoal_cartao_credito(id) ON DELETE SET NULL;

alter table pessoal_extrato add constraint pessoal_extrato_dono_id_fkey FOREIGN KEY (dono_id) REFERENCES usuario(id) ON DELETE CASCADE;

alter table pessoal_extrato add constraint pessoal_extrato_familia_id_fkey FOREIGN KEY (familia_id) REFERENCES familia(id) ON DELETE CASCADE;

alter table pessoal_fin_parcela add constraint pessoal_fin_parcela_dono_id_fkey FOREIGN KEY (dono_id) REFERENCES usuario(id) ON DELETE CASCADE;

alter table pessoal_fin_parcela add constraint pessoal_fin_parcela_familia_id_fkey FOREIGN KEY (familia_id) REFERENCES familia(id) ON DELETE CASCADE;

alter table pessoal_fin_parcela add constraint pessoal_fin_parcela_financiamento_id_fkey FOREIGN KEY (financiamento_id) REFERENCES pessoal_financiamento(id) ON DELETE CASCADE;

alter table pessoal_financiamento add constraint pessoal_financiamento_dono_id_fkey FOREIGN KEY (dono_id) REFERENCES usuario(id) ON DELETE CASCADE;

alter table pessoal_financiamento add constraint pessoal_financiamento_familia_id_fkey FOREIGN KEY (familia_id) REFERENCES familia(id) ON DELETE CASCADE;

alter table pessoal_lancamento add constraint pessoal_lancamento_casa_item_id_fkey FOREIGN KEY (casa_item_id) REFERENCES casa_item(id) ON DELETE SET NULL;

alter table pessoal_lancamento add constraint pessoal_lancamento_categoria_id_fkey FOREIGN KEY (categoria_id) REFERENCES pessoal_categoria(id) ON DELETE SET NULL;

alter table pessoal_lancamento add constraint pessoal_lancamento_conta_id_fkey FOREIGN KEY (conta_id) REFERENCES pessoal_conta(id) ON DELETE SET NULL;

alter table pessoal_lancamento add constraint pessoal_lancamento_dono_id_fkey FOREIGN KEY (dono_id) REFERENCES usuario(id) ON DELETE CASCADE;

alter table pessoal_lancamento add constraint pessoal_lancamento_extrato_id_fkey FOREIGN KEY (extrato_id) REFERENCES pessoal_extrato(id) ON DELETE SET NULL;

alter table pessoal_lancamento add constraint pessoal_lancamento_familia_id_fkey FOREIGN KEY (familia_id) REFERENCES familia(id) ON DELETE CASCADE;

alter table pessoal_lancamento add constraint pessoal_lancamento_financiamento_id_fkey FOREIGN KEY (financiamento_id) REFERENCES pessoal_financiamento(id) ON DELETE SET NULL;

alter table pessoal_lancamento add constraint pessoal_lancamento_lancamento_id_fkey FOREIGN KEY (lancamento_id) REFERENCES lancamento(id) ON DELETE SET NULL;

alter table pessoal_lancamento add constraint pessoal_lancamento_meta_id_fkey FOREIGN KEY (meta_id) REFERENCES pessoal_meta(id) ON DELETE SET NULL;

alter table pessoal_lancamento add constraint pessoal_lancamento_pessoa_id_fkey FOREIGN KEY (pessoa_id) REFERENCES familia_membro(id) ON DELETE SET NULL;

alter table pessoal_lancamento add constraint pessoal_lancamento_projeto_id_fkey FOREIGN KEY (projeto_id) REFERENCES pessoal_projeto(id) ON DELETE SET NULL;

alter table pessoal_lancamento add constraint pessoal_lancamento_recorrente_id_fkey FOREIGN KEY (recorrente_id) REFERENCES pessoal_recorrente(id) ON DELETE SET NULL;

alter table pessoal_meta add constraint pessoal_meta_dono_id_fkey FOREIGN KEY (dono_id) REFERENCES usuario(id) ON DELETE CASCADE;

alter table pessoal_meta add constraint pessoal_meta_familia_id_fkey FOREIGN KEY (familia_id) REFERENCES familia(id) ON DELETE CASCADE;

alter table pessoal_pontos add constraint pessoal_pontos_cartao_id_fkey FOREIGN KEY (cartao_id) REFERENCES pessoal_cartao_credito(id) ON DELETE SET NULL;

alter table pessoal_pontos add constraint pessoal_pontos_familia_id_fkey FOREIGN KEY (familia_id) REFERENCES familia(id) ON DELETE CASCADE;

alter table pessoal_projeto add constraint pessoal_projeto_dono_id_fkey FOREIGN KEY (dono_id) REFERENCES usuario(id) ON DELETE CASCADE;

alter table pessoal_projeto add constraint pessoal_projeto_familia_id_fkey FOREIGN KEY (familia_id) REFERENCES familia(id) ON DELETE CASCADE;

alter table pessoal_recorrente add constraint pessoal_recorrente_categoria_id_fkey FOREIGN KEY (categoria_id) REFERENCES pessoal_categoria(id) ON DELETE SET NULL;

alter table pessoal_recorrente add constraint pessoal_recorrente_dono_id_fkey FOREIGN KEY (dono_id) REFERENCES usuario(id) ON DELETE CASCADE;

alter table pessoal_recorrente add constraint pessoal_recorrente_familia_id_fkey FOREIGN KEY (familia_id) REFERENCES familia(id) ON DELETE CASCADE;

alter table pessoal_regra add constraint pessoal_regra_categoria_id_fkey FOREIGN KEY (categoria_id) REFERENCES pessoal_categoria(id) ON DELETE SET NULL;

alter table pessoal_regra add constraint pessoal_regra_familia_id_fkey FOREIGN KEY (familia_id) REFERENCES familia(id) ON DELETE CASCADE;

alter table planejamento add constraint planejamento_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table plano_investimento add constraint plano_investimento_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table playbook add constraint playbook_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table playbook add constraint playbook_tese_id_fkey FOREIGN KEY (tese_id) REFERENCES tese(id) ON DELETE SET NULL;

alter table prazo add constraint prazo_caso_id_fkey FOREIGN KEY (caso_id) REFERENCES caso(id) ON DELETE SET NULL;

alter table prazo add constraint prazo_confirmado_por_fkey FOREIGN KEY (confirmado_por) REFERENCES usuario(id);

alter table prazo add constraint prazo_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table prazo add constraint prazo_intimacao_id_fkey FOREIGN KEY (intimacao_id) REFERENCES intimacao(id) ON DELETE SET NULL;

alter table prazo add constraint prazo_parceria_id_fkey FOREIGN KEY (parceria_id) REFERENCES parceria(id) ON DELETE SET NULL;

alter table prazo add constraint prazo_prazo_origem_id_fkey FOREIGN KEY (prazo_origem_id) REFERENCES prazo(id) ON DELETE SET NULL;

alter table prazo add constraint prazo_processo_id_fkey FOREIGN KEY (processo_id) REFERENCES processo(id) ON DELETE SET NULL;

alter table prazo add constraint prazo_responsavel_id_fkey FOREIGN KEY (responsavel_id) REFERENCES usuario(id) ON DELETE SET NULL;

alter table precedente add constraint precedente_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table preferencia add constraint preferencia_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table prev_analise add constraint prev_analise_caso_id_fkey FOREIGN KEY (caso_id) REFERENCES caso(id) ON DELETE CASCADE;

alter table prev_analise add constraint prev_analise_cliente_id_fkey FOREIGN KEY (cliente_id) REFERENCES cliente(id) ON DELETE SET NULL;

alter table prev_analise add constraint prev_analise_criado_por_fkey FOREIGN KEY (criado_por) REFERENCES usuario(id) ON DELETE SET NULL;

alter table prev_analise add constraint prev_analise_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table prev_atualizacao add constraint prev_atualizacao_decidido_por_fkey FOREIGN KEY (decidido_por) REFERENCES usuario(id) ON DELETE SET NULL;

alter table prev_documento add constraint prev_documento_analise_id_fkey FOREIGN KEY (analise_id) REFERENCES prev_analise(id) ON DELETE CASCADE;

alter table prev_documento add constraint prev_documento_criado_por_fkey FOREIGN KEY (criado_por) REFERENCES usuario(id) ON DELETE SET NULL;

alter table prev_documento add constraint prev_documento_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table prev_pendencia add constraint prev_pendencia_analise_id_fkey FOREIGN KEY (analise_id) REFERENCES prev_analise(id) ON DELETE CASCADE;

alter table prev_pendencia add constraint prev_pendencia_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table prev_pendencia add constraint prev_pendencia_vinculo_id_fkey FOREIGN KEY (vinculo_id) REFERENCES prev_vinculo(id) ON DELETE CASCADE;

alter table prev_remuneracao add constraint prev_remuneracao_analise_id_fkey FOREIGN KEY (analise_id) REFERENCES prev_analise(id) ON DELETE CASCADE;

alter table prev_remuneracao add constraint prev_remuneracao_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table prev_remuneracao add constraint prev_remuneracao_vinculo_id_fkey FOREIGN KEY (vinculo_id) REFERENCES prev_vinculo(id) ON DELETE CASCADE;

alter table prev_simulacao add constraint prev_simulacao_analise_id_fkey FOREIGN KEY (analise_id) REFERENCES prev_analise(id) ON DELETE CASCADE;

alter table prev_simulacao add constraint prev_simulacao_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table prev_vinculo add constraint prev_vinculo_analise_id_fkey FOREIGN KEY (analise_id) REFERENCES prev_analise(id) ON DELETE CASCADE;

alter table prev_vinculo add constraint prev_vinculo_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table processo add constraint processo_caso_id_fkey FOREIGN KEY (caso_id) REFERENCES caso(id) ON DELETE SET NULL;

alter table processo add constraint processo_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table processo add constraint processo_parceria_id_fkey FOREIGN KEY (parceria_id) REFERENCES parceria(id) ON DELETE SET NULL;

alter table processo add constraint processo_tribunal_sigla_fkey FOREIGN KEY (tribunal_sigla) REFERENCES tribunal(sigla);

alter table projeto add constraint projeto_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table projeto add constraint projeto_responsavel_id_fkey FOREIGN KEY (responsavel_id) REFERENCES usuario(id) ON DELETE SET NULL;

alter table projeto_nota add constraint projeto_nota_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table projeto_nota add constraint projeto_nota_projeto_id_fkey FOREIGN KEY (projeto_id) REFERENCES projeto(id) ON DELETE CASCADE;

alter table regra add constraint regra_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table tag add constraint tag_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table tese add constraint tese_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table tese_candidata add constraint tese_candidata_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table timesheet add constraint timesheet_caso_id_fkey FOREIGN KEY (caso_id) REFERENCES caso(id) ON DELETE SET NULL;

alter table timesheet add constraint timesheet_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table timesheet add constraint timesheet_usuario_id_fkey FOREIGN KEY (usuario_id) REFERENCES usuario(id) ON DELETE CASCADE;

alter table tipo_caso add constraint tipo_caso_checklist_id_fkey FOREIGN KEY (checklist_id) REFERENCES checklist_modelo(id) ON DELETE SET NULL;

alter table tipo_caso add constraint tipo_caso_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table tribunal_consulta add constraint tribunal_consulta_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table usuario add constraint usuario_escritorio_id_fkey FOREIGN KEY (escritorio_id) REFERENCES escritorio(id) ON DELETE CASCADE;

alter table usuario add constraint usuario_id_fkey FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE;


-- ============================================================ 4. ÍNDICES

CREATE INDEX achado_area_status_idx ON public.achado USING btree (escritorio_id, area, status, criado_em DESC);

CREATE INDEX ix_assin_caso ON public.assinatura USING btree (caso_id);

CREATE INDEX ix_aud_caso ON public.auditoria USING btree (caso_id, criado_em DESC) WHERE (caso_id IS NOT NULL);

CREATE INDEX ix_aud_data ON public.auditoria USING btree (criado_em DESC);

CREATE INDEX ix_aud_parceria ON public.auditoria USING btree (parceria_id, criado_em DESC) WHERE (parceria_id IS NOT NULL);

CREATE INDEX ix_aud_tabela ON public.auditoria USING btree (tabela);

CREATE INDEX banc_analise_caso_idx ON public.banc_analise USING btree (caso_id);

CREATE INDEX banc_analise_esc_idx ON public.banc_analise USING btree (escritorio_id, atualizado_em DESC);

CREATE UNIQUE INDEX banc_contrato_uidx ON public.banc_contrato USING btree (analise_id, numero, produto);

CREATE INDEX banc_desconto_idx ON public.banc_desconto USING btree (analise_id, competencia);

CREATE INDEX banc_doc_analise_idx ON public.banc_documento USING btree (analise_id, criado_em);

CREATE UNIQUE INDEX banc_doc_hash_uidx ON public.banc_documento USING btree (analise_id, hash) WHERE (hash IS NOT NULL);

CREATE INDEX banc_lancamento_idx ON public.banc_lancamento USING btree (analise_id, data);

CREATE INDEX banc_pedido_idx ON public.banc_pedido USING btree (analise_id, criado_em);

CREATE INDEX bot_clique_criado_idx ON public.bot_clique USING btree (criado_em);

CREATE INDEX bot_conversa_lead_idx ON public.bot_conversa USING btree (lead_id);

CREATE INDEX bot_conversao_quando_idx ON public.bot_conversao USING btree (quando);

CREATE INDEX bot_mensagem_conversa_idx ON public.bot_mensagem USING btree (conversa_id, criado_em);

CREATE INDEX bot_mensagem_direcao_idx ON public.bot_mensagem USING btree (conversa_id, direcao, criado_em DESC);

CREATE INDEX ix_cartrev_esc ON public.carteira_revisao USING btree (escritorio_id, situacao);

CREATE INDEX casa_item_amb_idx ON public.casa_item USING btree (ambiente_id);

CREATE INDEX casa_orcamento_item_idx ON public.casa_orcamento USING btree (item_id);

CREATE INDEX caso_certame_idx ON public.caso USING btree (certame_id);

CREATE INDEX caso_escritorio_id_coluna_id_idx ON public.caso USING btree (escritorio_id, coluna_id);

CREATE INDEX caso_ordem_idx ON public.caso USING btree (coluna_id, ordem);

CREATE INDEX caso_origem2_ix ON public.caso USING btree (origem2_id) WHERE (origem2_id IS NOT NULL);

CREATE INDEX caso_parceria_ix ON public.caso USING btree (parceria_id) WHERE (parceria_id IS NOT NULL);

CREATE INDEX caso_titulo_idx ON public.caso USING gin (titulo gin_trgm_ops);

CREATE INDEX idx_caso_prescricao ON public.caso USING btree (prescricao_em) WHERE (prescricao_em IS NOT NULL);

CREATE INDEX ix_caso_semcliente ON public.caso USING btree (escritorio_id) WHERE (cliente_id IS NULL);

CREATE INDEX ix_casodoc_caso ON public.caso_documento USING btree (caso_id);

CREATE UNIQUE INDEX certame_unico ON public.certame USING btree (escritorio_id, ente, edital);

CREATE INDEX certame_vencimento_idx ON public.certame USING btree (escritorio_id, data_vencimento);

CREATE INDEX cliente_cpf_cnpj_idx ON public.cliente USING btree (cpf_cnpj);

CREATE INDEX cliente_nome_idx ON public.cliente USING gin (nome gin_trgm_ops);

CREATE INDEX cliente_origem2_ix ON public.cliente USING btree (origem2_id) WHERE (origem2_id IS NOT NULL);

CREATE INDEX cliente_parceria_ix ON public.cliente USING btree (parceria_id) WHERE (parceria_id IS NOT NULL);

CREATE INDEX ix_credapi_esc ON public.credito_api USING btree (escritorio_id, data);

CREATE INDEX ix_decisao_tema ON public.decisao USING btree (escritorio_id, tema);

CREATE INDEX ix_deleg_caso ON public.delegacao USING btree (caso_id);

CREATE INDEX ix_deleg_parceiro ON public.delegacao USING btree (parceiro_id);

CREATE INDEX ix_deleg_situacao ON public.delegacao USING btree (situacao);

CREATE INDEX ix_doctexto_busca ON public.doc_texto USING gin (texto gin_trgm_ops);

CREATE INDEX ix_doctexto_caso ON public.doc_texto USING btree (caso_id);

CREATE INDEX escritorio_robo_token_ix ON public.escritorio USING btree (robo_token);

CREATE INDEX evento_caso_idx ON public.evento USING btree (caso_id) WHERE (caso_id IS NOT NULL);

CREATE INDEX evento_cliente_ix ON public.evento USING btree (cliente_id);

CREATE INDEX evento_escritorio_id_inicio_idx ON public.evento USING btree (escritorio_id, inicio);

CREATE INDEX evento_inicio_ix ON public.evento USING btree (escritorio_id, inicio);

CREATE INDEX evento_lead_idx ON public.evento USING btree (lead_id) WHERE (lead_id IS NOT NULL);

CREATE INDEX evento_parceria_ix ON public.evento USING btree (parceria_id) WHERE (parceria_id IS NOT NULL);

CREATE INDEX evento_projeto_idx ON public.evento USING btree (projeto_id) WHERE (projeto_id IS NOT NULL);

CREATE INDEX evento_responsavel_id_situacao_idx ON public.evento USING btree (responsavel_id, situacao);

CREATE UNIQUE INDEX familia_membro_email_idx ON public.familia_membro USING btree (familia_id, lower(email));

CREATE INDEX ix_fato_caso ON public.fato USING btree (caso_id, data);

CREATE INDEX feriado_data_idx ON public.feriado USING btree (data);

CREATE INDEX ficha_caso ON public.ficha USING btree (caso_id);

CREATE INDEX ficha_client ON public.ficha USING btree (cliente_id);

CREATE INDEX ficha_lead ON public.ficha USING btree (lead_id);

CREATE INDEX google_conta_nonce ON public.google_conta USING btree (nonce);

CREATE INDEX historico_entidade_entidade_id_data_idx ON public.historico USING btree (entidade, entidade_id, data DESC);

CREATE UNIQUE INDEX honorario_caso_uq ON public.honorario USING btree (caso_id);

CREATE INDEX honorario_esc_idx ON public.honorario USING btree (escritorio_id, atualizado_em DESC);

CREATE INDEX ix_rasc_status ON public.informativo_rascunho USING btree (escritorio_id, status, relevancia);

CREATE INDEX intimacao_caso_idx ON public.intimacao USING btree (caso_id) WHERE (caso_id IS NOT NULL);

CREATE INDEX intimacao_escritorio_id_situacao_data_disponibilizacao_idx ON public.intimacao USING btree (escritorio_id, situacao, data_disponibilizacao DESC);

CREATE INDEX intimacao_numero_processo_idx ON public.intimacao USING btree (numero_processo);

CREATE INDEX intimacao_parceria_ix ON public.intimacao USING btree (parceria_id) WHERE (parceria_id IS NOT NULL);

CREATE INDEX intimacao_processo_idx ON public.intimacao USING btree (processo_id) WHERE (processo_id IS NOT NULL);

CREATE INDEX intimacao_sem_triagem_idx ON public.intimacao USING btree (escritorio_id, data_disponibilizacao DESC) WHERE (triagem IS NULL);

CREATE INDEX ix_lanc_distrib ON public.lancamento USING btree (distribuicao_para, vencimento);

CREATE INDEX lancamento_caso_id_idx ON public.lancamento USING btree (caso_id);

CREATE INDEX lancamento_caso_idx ON public.lancamento USING btree (caso_id);

CREATE INDEX lancamento_escritorio_id_vencimento_idx ON public.lancamento USING btree (escritorio_id, vencimento);

CREATE INDEX lancamento_grupo_parcelas_idx ON public.lancamento USING btree (grupo_parcelas) WHERE (grupo_parcelas IS NOT NULL);

CREATE INDEX lancamento_honorario_idx ON public.lancamento USING btree (honorario_id);

CREATE INDEX lancamento_parceria_ix ON public.lancamento USING btree (parceria_id) WHERE (parceria_id IS NOT NULL);

CREATE UNIQUE INDEX lancamento_repasse_nota_uk ON public.lancamento USING btree (nota_fiscal_id) WHERE ((nota_fiscal_id IS NOT NULL) AND (tipo = 'saida'::tipo_lancamento));

CREATE INDEX lead_desfecho_idx ON public.lead USING btree (escritorio_id, desfecho) WHERE (desfecho IS NOT NULL);

CREATE INDEX lead_escritorio_id_etapa_proximo_contato_idx ON public.lead USING btree (escritorio_id, etapa, proximo_contato);

CREATE INDEX lead_origem2_ix ON public.lead USING btree (origem2_id) WHERE (origem2_id IS NOT NULL);

CREATE INDEX lead_parceria_ix ON public.lead USING btree (parceria_id) WHERE (parceria_id IS NOT NULL);

CREATE INDEX movimentacao_processo_id_data_idx ON public.movimentacao USING btree (processo_id, data DESC);

CREATE INDEX nota_fiscal_comp_idx ON public.nota_fiscal USING btree (escritorio_id, competencia DESC);

CREATE INDEX nota_fiscal_lanc_idx ON public.nota_fiscal USING btree (lancamento_id);

CREATE UNIQUE INDEX nota_fiscal_numero_uk ON public.nota_fiscal USING btree (escritorio_id, ambiente, origem, numero_nfse) WHERE (numero_nfse IS NOT NULL);

CREATE INDEX origem_captacao_parceria_ix ON public.origem_captacao USING btree (parceria_id) WHERE (parceria_id IS NOT NULL);

CREATE INDEX parceria_membro_auth_ix ON public.parceria_membro USING btree (usuario_auth) WHERE (usuario_auth IS NOT NULL);

CREATE UNIQUE INDEX parceria_membro_email_unq ON public.parceria_membro USING btree (parceria_id, lower(email));

CREATE INDEX parceria_recado_caso_ix ON public.parceria_recado USING btree (caso_id) WHERE (caso_id IS NOT NULL);

CREATE INDEX parceria_recado_ix ON public.parceria_recado USING btree (parceria_id, criado_em DESC);

CREATE UNIQUE INDEX pessoal_cartao_final_idx ON public.pessoal_cartao USING btree (familia_id, final);

CREATE INDEX pessoal_categoria_fam_idx ON public.pessoal_categoria USING btree (familia_id);

CREATE INDEX pessoal_conta_fam_idx ON public.pessoal_conta USING btree (familia_id);

CREATE INDEX ix_pessextrato ON public.pessoal_extrato USING btree (dono_id, criado_em DESC);

CREATE INDEX pessoal_extrato_fam_idx ON public.pessoal_extrato USING btree (familia_id);

CREATE INDEX ix_finparc ON public.pessoal_fin_parcela USING btree (dono_id, financiamento_id, competencia);

CREATE INDEX pessoal_fin_parcela_fam_idx ON public.pessoal_fin_parcela USING btree (familia_id);

CREATE INDEX pessoal_financiamento_fam_idx ON public.pessoal_financiamento USING btree (familia_id);

CREATE INDEX ix_pesslanc ON public.pessoal_lancamento USING btree (dono_id, data DESC);

CREATE INDEX ix_pesslanc_extrato ON public.pessoal_lancamento USING btree (extrato_id);

CREATE INDEX ix_pesslanc_hash ON public.pessoal_lancamento USING btree (dono_id, hash_origem);

CREATE INDEX pessoal_lancamento_casa_idx ON public.pessoal_lancamento USING btree (casa_item_id) WHERE (casa_item_id IS NOT NULL);

CREATE INDEX pessoal_lancamento_comp_idx ON public.pessoal_lancamento USING btree (familia_id, competencia);

CREATE INDEX pessoal_lancamento_fam_idx ON public.pessoal_lancamento USING btree (familia_id);

CREATE INDEX pessoal_lancamento_rec_idx ON public.pessoal_lancamento USING btree (recorrente_id) WHERE (recorrente_id IS NOT NULL);

CREATE INDEX pessoal_meta_fam_idx ON public.pessoal_meta USING btree (familia_id);

CREATE INDEX pessoal_projeto_fam_idx ON public.pessoal_projeto USING btree (familia_id);

CREATE INDEX pessoal_recorrente_fam_idx ON public.pessoal_recorrente USING btree (familia_id);

CREATE UNIQUE INDEX pessoal_regra_padrao_idx ON public.pessoal_regra USING btree (familia_id, padrao);

CREATE INDEX playbook_tese_idx ON public.playbook USING btree (tese_id);

CREATE INDEX prazo_caso_idx ON public.prazo USING btree (caso_id) WHERE (caso_id IS NOT NULL);

CREATE INDEX prazo_escritorio_id_situacao_data_fatal_idx ON public.prazo USING btree (escritorio_id, situacao, data_fatal);

CREATE INDEX prazo_parceria_ix ON public.prazo USING btree (parceria_id) WHERE (parceria_id IS NOT NULL);

CREATE INDEX prazo_responsavel_id_data_fatal_idx ON public.prazo USING btree (responsavel_id, data_fatal);

CREATE INDEX ix_prec_tema ON public.precedente USING btree (escritorio_id, tema);

CREATE INDEX prev_analise_caso_idx ON public.prev_analise USING btree (caso_id);

CREATE INDEX prev_analise_esc_idx ON public.prev_analise USING btree (escritorio_id, atualizado_em DESC);

CREATE INDEX prev_atualizacao_status_idx ON public.prev_atualizacao USING btree (status, criado_em DESC);

CREATE INDEX prev_doc_analise_idx ON public.prev_documento USING btree (analise_id, criado_em);

CREATE INDEX prev_norma_cat_idx ON public.prev_norma USING btree (categoria, data DESC);

CREATE INDEX prev_pend_analise_idx ON public.prev_pendencia USING btree (analise_id);

CREATE INDEX prev_remun_analise_idx ON public.prev_remuneracao USING btree (analise_id, competencia);

CREATE INDEX prev_remun_vinc_idx ON public.prev_remuneracao USING btree (vinculo_id, competencia);

CREATE INDEX prev_sim_analise_idx ON public.prev_simulacao USING btree (analise_id, criado_em DESC);

CREATE INDEX prev_vinculo_analise_idx ON public.prev_vinculo USING btree (analise_id, inicio);

CREATE INDEX processo_caso_idx ON public.processo USING btree (caso_id) WHERE (caso_id IS NOT NULL);

CREATE INDEX processo_escritorio_id_monitorar_idx ON public.processo USING btree (escritorio_id, monitorar);

CREATE INDEX processo_numero_cnj_idx ON public.processo USING btree (numero_cnj);

CREATE INDEX processo_parceria_ix ON public.processo USING btree (parceria_id) WHERE (parceria_id IS NOT NULL);

CREATE INDEX projeto_esc_fase_idx ON public.projeto USING btree (escritorio_id, fase);

CREATE INDEX projeto_nota_proj_idx ON public.projeto_nota USING btree (projeto_id, criado_em);

CREATE INDEX ix_tese_area ON public.tese USING btree (escritorio_id, area, ativo);


-- ============================================================ 5. FUNÇÕES

CREATE OR REPLACE FUNCTION public.anotar()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  reg jsonb; ant jsonb; nome text; esc uuid; rotulo text;
  v_caso uuid; v_parc uuid; v_proc uuid;
begin
  reg := case when tg_op = 'DELETE' then to_jsonb(old) else to_jsonb(new) end;
  ant := case when tg_op = 'UPDATE' then to_jsonb(old) else null end;

  select u.nome, u.escritorio_id into nome, esc from usuario u where u.id = auth.uid();
  if nome is null then
    select m.nome || ' (parceria)' into nome
      from parceria_membro m where m.usuario_auth = auth.uid() and m.ativo limit 1;
  end if;

  -- A que caso e a que parceria isto pertence. O carimbo da própria linha vale primeiro;
  -- o da linha antiga também, para que tirar um caso da parceria fique registrado nela.
  v_caso := case when tg_table_name = 'caso' then (reg->>'id')::uuid
                 else nullif(coalesce(reg->>'caso_id', ant->>'caso_id'), '')::uuid end;
  v_parc := nullif(coalesce(reg->>'parceria_id', ant->>'parceria_id'), '')::uuid;
  if v_parc is null and v_caso is not null then
    select c.parceria_id into v_parc from caso c where c.id = v_caso;
  end if;
  if v_parc is null then
    v_proc := nullif(coalesce(reg->>'processo_id', ant->>'processo_id'), '')::uuid;
    if v_proc is not null then
      select p.parceria_id, coalesce(v_caso, p.caso_id) into v_parc, v_caso from processo p where p.id = v_proc;
    end if;
  end if;
  -- `parte` não tem escritorio_id; sem isto, o que a parceira anota nela sumiria do lado de lá.
  if esc is null and reg->>'escritorio_id' is null and v_caso is not null then
    select c.escritorio_id into esc from caso c where c.id = v_caso;
  end if;

  rotulo := coalesce(reg->>'titulo', reg->>'nome', reg->>'descricao', reg->>'numero_formatado', reg->>'tipo', '');
  insert into auditoria (escritorio_id, usuario_id, usuario_nome, acao, tabela, registro_id,
                         descricao, antes, depois, parceria_id, caso_id)
  values (coalesce(esc, (reg->>'escritorio_id')::uuid), auth.uid(), coalesce(nome, 'robô/sistema'),
          lower(tg_op), tg_table_name, reg->>'id', left(rotulo, 300),
          case when tg_op = 'INSERT' then null else aud_enxugar(to_jsonb(old)) end,
          case when tg_op = 'DELETE' then null else aud_enxugar(to_jsonb(new)) end,
          v_parc, v_caso);
  return case when tg_op = 'DELETE' then old else new end;
end $function$
;

CREATE OR REPLACE FUNCTION public.aplicar_traducoes_padrao()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c int;
  n int := 0;
  regras constant text[][] := array[
    -- padrão (regex, sem acento)          categoria       relevante  texto ao cliente
    array['distribu',                      'entrada',      't', 'O processo foi distribuído e já está tramitando na vara.'],
    array['redistribu',                    'entrada',      't', 'O processo foi redistribuído para outra vara.'],
    array['audiencia.*design|design.*audiencia', 'audiencia','t','Foi designada audiência. Vou te avisar da data e do que levar.'],
    array['audiencia.*(realizad|encerrad)','audiencia',    't', 'A audiência foi realizada.'],
    array['audiencia.*(adiad|redesign)',   'audiencia',    't', 'A audiência foi adiada e será remarcada.'],
    array['audiencia.*cancel',             'audiencia',    't', 'A audiência foi cancelada.'],
    array['homologa.*acordo|acordo.*homolog','encerramento','t','O acordo foi homologado pelo juiz.'],
    array['^senten|proferid.*senten|julgament.*(merito|proced)','decisao','t','Saiu a sentença. Vou te explicar o resultado e os próximos passos.'],
    array['improced',                      'decisao',      't', 'Saiu a decisão. Preciso te explicar o resultado pessoalmente.'],
    array['proced',                        'decisao',      't', 'Saiu a decisão. Vou te explicar o resultado e os próximos passos.'],
    array['embargos de declara',           'recurso',      't', 'Foram opostos embargos de declaração para esclarecer pontos da decisão.'],
    array['recurso.*(interpost|recebid)|interpos.*recurso','recurso','t','Foi interposto recurso. O processo vai subir para instância superior.'],
    array['remessa|remetid',               'andamento',    'f', 'O processo foi enviado a outro setor ou instância.'],
    array['recebiment',                    'andamento',    'f', 'O processo foi recebido pelo setor responsável.'],
    array['pericia|perit',                 'andamento',    't', 'O processo está em fase de perícia.'],
    array['pagament|alvara|deposit|transferencia de valor','encerramento','t','Há movimentação de valores no processo. Vou te procurar sobre isso.'],
    array['penhora|bloqueio|sisbajud|bacenjud','andamento','t','Foi determinada busca de bens ou bloqueio de valores do devedor.'],
    array['citac|intimac.*(expedid|cumprid)','andamento','f','A parte contrária foi comunicada oficialmente do processo.'],
    array['contestac|defesa',              'andamento',    't', 'A parte contrária apresentou defesa. Vou responder no prazo.'],
    array['suspens|sobresta',              'andamento',    't', 'O processo está temporariamente suspenso.'],
    array['arquivament|baixa definitiva',  'encerramento', 't', 'O processo foi arquivado.'],
    array['desarquiv',                     'andamento',    't', 'O processo foi desarquivado e voltou a tramitar.'],
    array['transit',                       'encerramento', 't', 'A decisão transitou em julgado: não cabe mais recurso.'],
    array['conclus',                       'expediente',   'f', 'O processo foi para análise do juiz.'],
    array['despach|mero expediente',       'expediente',   'f', 'O juiz proferiu despacho de andamento.'],
    array['decisa',                        'decisao',      't', 'O juiz proferiu decisão no processo.'],
    array['juntad',                        'expediente',   'f', 'Foi juntado documento aos autos.'],
    array['publicac|disponibiliza',        'expediente',   'f', 'Houve publicação oficial no diário da justiça.'],
    array['expedic|expedid',               'expediente',   'f', 'Foi expedido documento pela vara.'],
    array['ato ordinat',                   'expediente',   'f', 'Andamento interno de cartório.'],
    array['decurso de prazo|certida',      'expediente',   'f', 'Andamento interno de cartório.']
  ];
begin
  for i in 1 .. array_length(regras, 1) loop
    update movimento_dicionario d
       set texto_cliente = regras[i][4],
           categoria     = regras[i][2],
           relevante     = regras[i][3]::boolean,
           atualizado_em = now()
     where d.texto_cliente is null
       and d.revisado = false
       and sem_acento(d.nome_cnj) ~ regras[i][1];
    get diagnostics c = row_count;
    n := n + c;
  end loop;
  -- o que sobrou sem tradução fica visível para revisão manual
  update movimento_dicionario
     set categoria = coalesce(categoria, 'outro')
   where categoria is null;
  return n;
end $function$
;

CREATE OR REPLACE FUNCTION public.aud_enxugar(j jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case when j is null then null else (
    select coalesce(jsonb_object_agg(k,
             case when jsonb_typeof(v) = 'string' and length(v #>> '{}') > 2000
                  then to_jsonb('(texto de ' || length(v #>> '{}') || ' caracteres)')
                  else v end), '{}'::jsonb)
      from jsonb_each(j) as e(k, v)) end
$function$
;

CREATE OR REPLACE FUNCTION public.bot_leads_parados(p_min_pago integer DEFAULT 45, p_min_geral integer DEFAULT 180, p_pausa_h integer DEFAULT 12)
 RETURNS TABLE(conversa_id uuid, telefone text, wa_nome text, lead_id uuid, ficha_id uuid, estado text, urgencia text, origem text, pago boolean, pendente_desde timestamp with time zone, parada_min integer, limite_min integer, audios integer)
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  with marco as (
    select c.id as cid,
           max(m.criado_em)                                      as ultima,
           max(m.criado_em) filter (where m.direcao = 'entrada') as entrada,
           max(m.criado_em) filter (where m.direcao = 'saida'
                                      and m.tipo = 'humano')     as humana
      from public.bot_conversa c
      join public.bot_mensagem m on m.conversa_id = c.id
     where c.estado <> 'encerrada'
     group by c.id
  ),
  resp as (
    select k.cid, k.ultima, k.entrada,
           greatest(coalesce(k.humana, '-infinity'::timestamptz),
                    coalesce(c.pausada_ate - make_interval(hours => p_pausa_h),
                             '-infinity'::timestamptz)) as atendida,
           c.gclid is not null as pago
      from marco k join public.bot_conversa c on c.id = k.cid
     where k.ultima is not null
  )
  select c.id, c.telefone, c.wa_nome, c.lead_id, c.ficha_id,
         c.estado, c.urgencia, c.origem, r.pago, r.ultima,
         (extract(epoch from (now() - r.ultima)) / 60)::int,
         case when r.pago then p_min_pago else p_min_geral end,
         aud.n
    from resp r
    join public.bot_conversa c on c.id = r.cid
   cross join lateral (
     select count(*)::int as n from public.bot_mensagem a
      where a.conversa_id = c.id and a.direcao = 'entrada'
        and a.tipo = 'audio' and a.criado_em > r.atendida
   ) aud
   where r.ultima > r.atendida
     and r.ultima > now() - interval '7 days'
     and r.ultima < now() - make_interval(mins => case when r.pago then p_min_pago else p_min_geral end)
     and (c.parado_avisado_em is null or c.parado_avisado_em < r.ultima)
     and (   r.entrada = r.ultima      -- 1. o cliente falou por ultimo
          or c.estado = 'humano'       -- 2. a assistente passou para voce
          or aud.n > 0                 -- 3. audio que ninguem ouviu
          or (c.triagem_concluida_em is not null   -- 4. triado e sem consulta na agenda
              and not exists (select 1 from public.evento ev
                               where ev.lead_id = c.lead_id
                                 and ev.situacao <> 'cancelada')) )
   order by r.pago desc, r.ultima;
$function$
;

CREATE OR REPLACE FUNCTION public.bot_travar_conversa(p_conversa uuid, p_trava text)
 RETURNS boolean
 LANGUAGE sql
AS $function$
  with t as (
    update public.bot_conversa
       set processando_ate = now() + interval '5 minutes', trava = p_trava
     where id = p_conversa
       and (processando_ate is null or processando_ate < now())
    returning 1)
  select exists (select 1 from t);
$function$
;

CREATE OR REPLACE FUNCTION public.classificar_ato(tipo_doc text, texto text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case
    when coalesce(tipo_doc,'') ~* 'senten'
      or coalesce(texto,'') ~* 'ci[eê]ncia d[ao] senten[cç]a'
      or coalesce(texto,'') ~* '\mjulg[oa]\s+(totalmente\s+|parcialmente\s+)?(procedente|improcedente|extint)'
      or coalesce(texto,'') ~* '\mextingo\s+o\s+processo'
      then 'sentenca'
      -- "SENTENÇA" sozinho, em maiúsculas, NÃO entra: é o nome da classe "Cumprimento de
      -- sentença" no cabeçalho de quase toda publicação de execução. Alarme falso em série.
    when coalesce(tipo_doc,'') ~* 'ac[oó]rd[aã]o'
      or coalesce(texto,'') ~* 'ci[eê]ncia do ac[oó]rd[aã]o'
      or coalesce(texto,'') ~* '\macordam\M'
      then 'acordao'
    when coalesce(tipo_doc,'') ~* 'monocr[aá]tica'
      then 'monocratica'
    when coalesce(texto,'') ~* 'embargos de declara[cç][aã]o.{0,120}(rejeit|acolh|conhe[cç]o|n[aã]o conhe[cç]o|provid)'
      then 'embargos'
    when coalesce(texto,'') ~* '(defiro|indefiro|concedo|nego|deferida|indeferida|concedida|negada).{0,80}(tutela|liminar)'
      or coalesce(texto,'') ~* '(tutela|liminar).{0,60}(deferid|indeferid|concedid|negad)'
      then 'tutela'
    when coalesce(texto,'') ~* '\mhomologo\M.{0,60}(acordo|c[aá]lculo)'
      then 'homologacao'
  end
$function$
;

CREATE OR REPLACE FUNCTION public.criar_prazo_protocolo(p_caso uuid, p_desde date)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c record;
  novo uuid;
begin
  select id, escritorio_id, parceria_id, encerrado_em into c from public.caso where id = p_caso;
  if c.id is null or c.encerrado_em is not null then return null; end if;
  if exists (select 1 from public.processo where caso_id = p_caso) then return null; end if;
  if exists (select 1 from public.prazo where caso_id = p_caso and regime = 'protocolo') then return null; end if;

  insert into public.prazo (escritorio_id, parceria_id, caso_id, descricao, providencia,
                            data_inicio, dias, dias_uteis, regime, data_fatal,
                            origem, situacao, fatal, urgencia)
  values (c.escritorio_id, c.parceria_id, p_caso, 'Protocolar a ação',
          'Meta do escritório: protocolar em até 15 dias úteis depois que o lead virou caso.',
          p_desde, 15, true, 'protocolo', public.somar_dias_uteis(p_desde, 15),
          'manual', 'confirmado', false, 'alta')
  returning id into novo;
  return novo;
end $function$
;

CREATE OR REPLACE FUNCTION public.entrar_na_familia()
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare f uuid;
begin
  update public.familia_membro set usuario_auth = auth.uid()
   where usuario_auth is null
     and lower(email) = lower(coalesce(auth.jwt() ->> 'email', ''))
   returning familia_id into f;
  return coalesce(f, public.minha_familia());
end $function$
;

CREATE OR REPLACE FUNCTION public.entrar_na_parceria()
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare alvo uuid;
begin
  update public.parceria_membro
     set usuario_auth = auth.uid()
   where usuario_auth is null
     and lower(email) = lower(coalesce(auth.jwt() ->> 'email', ''))
  returning parceria_id into alvo;
  return coalesce(alvo, public.minha_parceria());
end $function$
;

CREATE OR REPLACE FUNCTION public.escritorio_da_minha_parceria()
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p.escritorio_id
    from public.parceria p
   where p.id = public.minha_parceria()
     and p.ativa
   limit 1
$function$
;

CREATE OR REPLACE FUNCTION public.escritorio_pelo_caso()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v uuid;
begin
  if new.escritorio_id is not null then return new; end if;

  v := (to_jsonb(new) ->> 'caso_id')::uuid;
  if v is not null then
    select escritorio_id into new.escritorio_id from public.caso where id = v;
  end if;

  if new.escritorio_id is null then
    v := (to_jsonb(new) ->> 'processo_id')::uuid;
    if v is not null then
      select escritorio_id into new.escritorio_id from public.processo where id = v;
    end if;
  end if;

  /* A ficha da captação ainda não tem caso: pendura no lead. */
  if new.escritorio_id is null then
    v := (to_jsonb(new) ->> 'lead_id')::uuid;
    if v is not null then
      select escritorio_id into new.escritorio_id from public.lead where id = v;
    end if;
  end if;

  return new;
end $function$
;

CREATE OR REPLACE FUNCTION public.marcar_ato_critico()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  new.critico := public.classificar_ato(new.tipo_documento, new.texto);
  return new;
end $function$
;

CREATE OR REPLACE FUNCTION public.meu_escritorio()
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ select escritorio_id from usuario where id = auth.uid() $function$
;

CREATE OR REPLACE FUNCTION public.meu_perfil()
 RETURNS perfil_acesso
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ select perfil from usuario where id = auth.uid() $function$
;

CREATE OR REPLACE FUNCTION public.minha_familia()
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select m.familia_id
    from public.familia_membro m
   where m.usuario_auth = auth.uid()
      or lower(m.email) = lower(coalesce(auth.jwt() ->> 'email', ''))
   order by (m.usuario_auth = auth.uid()) desc nulls last
   limit 1
$function$
;

CREATE OR REPLACE FUNCTION public.minha_parceria()
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select m.parceria_id
    from public.parceria_membro m
    join public.parceria p on p.id = m.parceria_id
   where m.ativo and p.ativa
     and (m.usuario_auth = auth.uid()
          or lower(m.email) = lower(coalesce(auth.jwt() ->> 'email', '')))
   order by (m.usuario_auth = auth.uid()) desc nulls last
   limit 1
$function$
;

CREATE OR REPLACE FUNCTION public.nfse_reservar_numero(p_escritorio uuid, p_ambiente smallint)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare n bigint;
begin
  if p_ambiente = 1 then
    update nfse_config set proximo_dps_producao = proximo_dps_producao + 1
      where escritorio_id = p_escritorio returning proximo_dps_producao - 1 into n;
  else
    update nfse_config set proximo_dps_teste = proximo_dps_teste + 1
      where escritorio_id = p_escritorio returning proximo_dps_teste - 1 into n;
  end if;
  if n is null then raise exception 'nfse_config não encontrada para o escritório'; end if;
  return n;
end $function$
;

CREATE OR REPLACE FUNCTION public.norm_nome(t text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select regexp_replace(
           trim(split_part(split_part(split_part(split_part(
             upper(unaccent(coalesce(t,''))), ' X ', 1), '(', 1), ' PROCESSO', 1), '.', 1)),
           '\s+', ' ', 'g');
$function$
;

CREATE OR REPLACE FUNCTION public.parceria_guarda()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_pai uuid;
begin
  if tg_op = 'INSERT' then
    if new.parceria_id is null then
      v_pai := (to_jsonb(new) ->> 'caso_id')::uuid;
      if v_pai is not null then
        select parceria_id into new.parceria_id from public.caso where id = v_pai;
      end if;
    end if;
    -- sem caso, ou caso sem parceria: tenta pelo processo
    if new.parceria_id is null then
      v_pai := (to_jsonb(new) ->> 'processo_id')::uuid;
      if v_pai is not null then
        select parceria_id into new.parceria_id from public.processo where id = v_pai;
      end if;
    end if;
    if new.escritorio_id is null and new.parceria_id is not null then
      select escritorio_id into new.escritorio_id from public.parceria where id = new.parceria_id;
    end if;
    -- O quadro de casos do escritório agrupa por etapa e descarta quem não tem
    -- nenhuma: um caso aberto pela porta da parceria ficaria invisível lá. Ele
    -- entra na primeira etapa, como qualquer caso novo.
    if tg_table_name = 'caso' then
      if new.parceria_id is not null and (to_jsonb(new) ->> 'coluna_id') is null then
        select id into new.coluna_id from public.coluna_caso
         where escritorio_id = new.escritorio_id order by ordem limit 1;
      end if;
    end if;
  elsif old.parceria_id is not null and public.sou_parceira() then
    -- a condição do carimbo vem antes de propósito: linha sem parceria a
    -- parceira nem enxerga, e assim a alteração comum não paga duas consultas.
    new.escritorio_id := old.escritorio_id;
  end if;
  return new;
end $function$
;

CREATE OR REPLACE FUNCTION public.parceria_marcar_caso(p_caso uuid, p_parceria uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_cliente uuid;
begin
  if not exists (select 1 from public.caso where id = p_caso and escritorio_id = meu_escritorio()) then
    raise exception 'caso não é deste escritório';
  end if;
  if p_parceria is not null
     and not exists (select 1 from public.parceria where id = p_parceria and escritorio_id = meu_escritorio()) then
    raise exception 'parceria não é deste escritório';
  end if;

  select cliente_id into v_cliente from public.caso where id = p_caso;

  update public.caso       set parceria_id = p_parceria where id = p_caso;
  update public.processo   set parceria_id = p_parceria where caso_id = p_caso;
  update public.lancamento set parceria_id = p_parceria where caso_id = p_caso;
  update public.lead       set parceria_id = p_parceria where caso_id = p_caso;

  /* pelo caso ou pelo processo do caso: o robô grava de um jeito ou de outro,
     conforme o processo tenha caso amarrado ou não */
  update public.evento    set parceria_id = p_parceria
   where caso_id = p_caso or processo_id in (select id from public.processo where caso_id = p_caso);
  update public.prazo     set parceria_id = p_parceria
   where caso_id = p_caso or processo_id in (select id from public.processo where caso_id = p_caso);
  update public.intimacao set parceria_id = p_parceria
   where caso_id = p_caso or processo_id in (select id from public.processo where caso_id = p_caso);

  if v_cliente is not null then
    if p_parceria is not null then
      update public.cliente set parceria_id = p_parceria where id = v_cliente;
    elsif not exists (select 1 from public.caso
                       where cliente_id = v_cliente and parceria_id is not null and id <> p_caso) then
      update public.cliente set parceria_id = null where id = v_cliente;
    end if;
  end if;
end $function$
;

CREATE OR REPLACE FUNCTION public.parceria_pela_origem()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_par uuid;
begin
  if new.parceria_id is not null then return new; end if;   -- já é de alguém: não mexe

  select o.parceria_id into v_par
    from public.origem_captacao o
   where o.id in (new.origem_id, new.origem2_id)
     and o.parceria_id is not null
   limit 1;

  if v_par is null then return new; end if;

  new.parceria_id := v_par;
  if new.escritorio_id is null then
    select escritorio_id into new.escritorio_id from public.parceria where id = v_par;
  end if;
  return new;
end $function$
;

CREATE OR REPLACE FUNCTION public.pessoal_lancamento_competencia()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if new.competencia is null then
    new.competencia := date_trunc('month', new.data)::date;
  elsif tg_op = 'UPDATE' and new.data is distinct from old.data
        and new.competencia = old.competencia
        and not exists (select 1 from public.pessoal_extrato x
                         where x.id = new.extrato_id and x.tipo = 'fatura') then
    new.competencia := date_trunc('month', new.data)::date;
  else
    new.competencia := date_trunc('month', new.competencia)::date;
  end if;
  return new;
end $function$
;

CREATE OR REPLACE FUNCTION public.pode(chave text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(
    (select (u.permissoes ->> chave)::boolean from usuario u where u.id = auth.uid()),
    (select u.perfil = 'titular' from usuario u where u.id = auth.uid()),
    false);
$function$
;

CREATE OR REPLACE FUNCTION public.protocolo_cumprido_pelo_processo()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.caso_id is not null then
    update public.prazo
       set situacao = 'cumprido', cumprido_em = now()
     where caso_id = new.caso_id
       and regime = 'protocolo'
       and situacao in ('sugerido', 'confirmado');
  end if;
  return new;
end $function$
;

CREATE OR REPLACE FUNCTION public.protocolo_quando_vira_caso()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.caso_id is not null and new.caso_id is distinct from old.caso_id then
    perform public.criar_prazo_protocolo(new.caso_id, (now() at time zone 'America/Recife')::date);
  end if;
  return new;
end $function$
;

CREATE OR REPLACE FUNCTION public.provisionar_usuario()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare esc uuid; begin
  select id into esc from escritorio order by criado_em limit 1;
  if new.email = 'brenos.amorim.adv@gmail.com' then
    insert into usuario (id, escritorio_id, nome, email, perfil)
      values (new.id, esc, 'Breno S. Amorim', new.email, 'titular')
      on conflict (id) do nothing;
    update oab set usuario_id = new.id
      where numero = '45776' and uf = 'PE' and usuario_id is null;
  end if;
  return new;
end $function$
;

CREATE OR REPLACE FUNCTION public.quadro_arrumar(p_aplicar boolean DEFAULT false)
 RETURNS TABLE(caso text, coluna_atual text, vai_para text, motivo text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c record; v_chave text; v_motivo text; v_atual text; v_destino text; v_aud boolean;
  rx_rec constant text := '(recurso|apelacao).{0,40}(interpost|recebid)|(interpost|recebid)[oa]s? .{0,25}(recurso|apelacao)|interposicao de (recurso|apelacao)|remessa.{0,40}(tribunal|instancia superior|2. grau|segundo grau|turma recursal)';
  rx_jul constant text := 'provimento|provido|acordao|nao conhecid|recurso.{0,30}julgad';
begin
  for c in
    select k.id, k.titulo, k.escritorio_id, k.encerrado_em, col.nome as col_nome,
           public.quadro_chave_coluna(col.nome) as chave_atual
      from caso k left join coluna_caso col on col.id = k.coluna_id
     where k.encerrado_em is null
     order by k.titulo
  loop
    v_chave := null; v_motivo := null;
    v_aud := exists (select 1 from evento e where e.caso_id = c.id and e.tipo = 'audiencia'
                      and e.situacao not in ('concluida', 'cancelada') and e.inicio >= now() - interval '1 day');

    if exists (select 1 from processo p where p.caso_id = c.id)
          and not exists (select 1 from processo p where p.caso_id = c.id and p.fase <> 'arquivado') then
      v_chave := 'encerrado'; v_motivo := 'arrumação: processos arquivados';
    elsif exists (select 1 from processo p where p.caso_id = c.id and p.fase <> 'arquivado'
                    and (p.fase = 'execucao' or public.sem_acento(coalesce(p.classe, '')) ~ 'cumprimento de senten|execuc')) then
      v_chave := 'execucao'; v_motivo := 'arrumação: processo em execução';
    elsif exists (select 1 from processo p where p.caso_id = c.id and p.fase = 'recurso') then
      v_chave := 'recurso'; v_motivo := 'arrumação: processo em fase de recurso';
    elsif exists (select 1 from movimentacao m join processo p on p.id = m.processo_id
                   where p.caso_id = c.id and p.fase <> 'arquivado' and m.data >= now() - interval '180 days'
                     and public.sem_acento(m.descricao) ~ rx_rec
                     and not exists (select 1 from movimentacao j where j.processo_id = m.processo_id
                                      and j.data > m.data and public.sem_acento(j.descricao) ~ rx_jul)) then
      v_chave := 'recurso'; v_motivo := 'arrumação: recurso no tribunal';
    elsif v_aud then
      v_chave := 'audiencia'; v_motivo := 'arrumação: audiência marcada';
    elsif exists (select 1 from prazo z where z.caso_id = c.id and z.situacao in ('sugerido', 'confirmado')
                    and public.sem_acento(z.descricao) ~ 'contestac') then
      v_chave := 'iniciais'; v_motivo := 'arrumação: contestação pendente';
    elsif exists (select 1 from processo p where p.caso_id = c.id) then
      v_chave := 'atendimento'; v_motivo := 'arrumação: processo cadastrado';
    end if;

    v_atual := c.chave_atual; v_destino := null;
    if v_chave is not null and coalesce(public.quadro_nivel(v_chave), 0) > coalesce(public.quadro_nivel(v_atual), 0) then
      v_destino := v_chave;
    elsif v_atual = 'audiencia' and not v_aud then
      v_destino := 'atendimento'; v_motivo := 'arrumação: sem audiência marcada';
    end if;
    if v_destino is null or public.quadro_coluna(c.escritorio_id, v_destino) is null then continue; end if;

    caso := c.titulo; coluna_atual := coalesce(c.col_nome, '(sem coluna)');
    vai_para := (select nome from coluna_caso where id = public.quadro_coluna(c.escritorio_id, v_destino));
    motivo := v_motivo;
    if p_aplicar then
      if v_destino = 'atendimento' and v_atual = 'audiencia' then
        perform public.quadro_mover(c.id, 'atendimento', v_motivo, 'audiencia');
      else
        perform public.quadro_mover(c.id, v_destino, v_motivo);
      end if;
    end if;
    return next;
  end loop;
end $function$
;

CREATE OR REPLACE FUNCTION public.quadro_caso_encerrado()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if old.encerrado_em is null and new.encerrado_em is not null then
    perform public.quadro_mover(new.id, 'encerrado', 'caso encerrado');
  elsif old.encerrado_em is not null and new.encerrado_em is null then
    perform public.quadro_voltar(new.id, 'encerrado', 'caso reaberto');
  end if;
  return null;
end $function$
;

CREATE OR REPLACE FUNCTION public.quadro_caso_mao()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  if new.coluna_id is distinct from old.coluna_id
     and coalesce(current_setting('quadro.auto', true), '') <> '1' then
    new.quadro_auto_em := null; new.quadro_auto_motivo := null;
  end if;
  return new;
end $function$
;

CREATE OR REPLACE FUNCTION public.quadro_caso_novo()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.coluna_id is null then
    new.coluna_id := coalesce(public.quadro_coluna(new.escritorio_id, 'iniciais'),
      (select id from coluna_caso where escritorio_id = new.escritorio_id order by ordem limit 1));
  end if;
  return new;
end $function$
;

CREATE OR REPLACE FUNCTION public.quadro_chave_coluna(nome text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case
    when n ~ 'encerrad'                    then 'encerrado'
    when n ~ 'execu'                       then 'execucao'
    when n ~ 'recurso'                     then 'recurso'
    when n ~ 'audiencia'                   then 'audiencia'
    when n ~ 'atendimento'                 then 'atendimento'
    when n ~ 'inicia|contesta'             then 'iniciais'
    when n ~ 'prospec'                     then 'prospeccao'
  end
  from (select lower(public.sem_acento(coalesce(nome, ''))) as n) x
$function$
;

CREATE OR REPLACE FUNCTION public.quadro_coluna(p_esc uuid, p_chave text)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select id from coluna_caso
   where escritorio_id = p_esc and public.quadro_chave_coluna(nome) = p_chave
   order by ordem limit 1
$function$
;

CREATE OR REPLACE FUNCTION public.quadro_evento()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_caso uuid;
begin
  if tg_op = 'DELETE' then v_caso := old.caso_id; else v_caso := new.caso_id; end if;
  if v_caso is null then return null; end if;

  if tg_op <> 'DELETE' and new.tipo = 'audiencia'
     and new.situacao not in ('concluida', 'cancelada')
     and new.inicio >= now() - interval '1 day' then
    perform public.quadro_mover(v_caso, 'audiencia', 'audiência marcada para ' || to_char(new.inicio at time zone 'America/Recife', 'DD/MM'));
    return null;
  end if;

  -- audiência saiu (baixa, cancelamento, troca de tipo, apagada): volta se não sobrou outra
  if (tg_op = 'DELETE' and old.tipo = 'audiencia')
     or (tg_op = 'UPDATE' and old.tipo = 'audiencia') then
    if not exists (select 1 from evento e
                    where e.caso_id = v_caso and e.tipo = 'audiencia'
                      and e.situacao not in ('concluida', 'cancelada')
                      and e.inicio >= now() - interval '1 day') then
      perform public.quadro_mover(v_caso, 'atendimento',
        case when tg_op = 'UPDATE' and new.situacao = 'concluida' then 'audiência realizada' else 'audiência desmarcada' end,
        'audiencia');
    end if;
  end if;
  return null;
end $function$
;

CREATE OR REPLACE FUNCTION public.quadro_mover(p_caso uuid, p_chave text, p_motivo text, p_so_se_em text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_esc uuid; v_atual uuid; v_chave_atual text; v_destino uuid;
begin
  if p_caso is null then return; end if;
  select c.escritorio_id, c.coluna_id, public.quadro_chave_coluna(col.nome)
    into v_esc, v_atual, v_chave_atual
    from caso c left join coluna_caso col on col.id = c.coluna_id
   where c.id = p_caso;
  if v_esc is null then return; end if;

  v_destino := public.quadro_coluna(v_esc, p_chave);
  if v_destino is null or v_destino = v_atual then return; end if;

  if p_so_se_em is not null then
    if v_chave_atual is distinct from p_so_se_em then return; end if;
  elsif coalesce(public.quadro_nivel(v_chave_atual), 0) >= public.quadro_nivel(p_chave) then
    return;
  end if;

  -- a marca avisa o gatilho quadro_caso_mao de que este movimento não foi à mão
  perform set_config('quadro.auto', '1', true);
  update caso set coluna_id = v_destino, ordem = null, atualizado_em = now(),
                  quadro_auto_em = now(), quadro_auto_motivo = p_motivo
   where id = p_caso;
  perform set_config('quadro.auto', '', true);
end $function$
;

CREATE OR REPLACE FUNCTION public.quadro_movimentacao()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_caso uuid; d text;
begin
  if new.data < now() - interval '30 days' then return null; end if;
  select caso_id into v_caso from processo where id = new.processo_id;
  if v_caso is null then return null; end if;
  d := public.sem_acento(coalesce(new.descricao, '') || ' ' || coalesce(new.complementos::text, ''));

  if d ~ 'arquivamento definitivo|baixa definitiva|arquivad[oa]s? definitivamente' then
    perform public.quadro_mover(v_caso, 'encerrado', 'arquivamento definitivo');
  elsif d ~ 'cumprimento de senten|inicio da execuc|execucao (definitiva|provisoria)|liquidacao de senten' then
    perform public.quadro_mover(v_caso, 'execucao', 'início da execução');
  elsif d ~ '(recurso|apelacao).{0,40}(interpost|recebid)|(interpost|recebid)[oa]s? .{0,25}(recurso|apelacao)|interposicao de (recurso|apelacao)|remessa.{0,40}(tribunal|instancia superior|2. grau|segundo grau|turma recursal)' then
    -- só sobe se não houver julgamento de recurso registrado depois desta movimentação
    if not exists (select 1 from movimentacao m where m.processo_id = new.processo_id and m.data > new.data
                    and public.sem_acento(m.descricao) ~ 'provimento|provido|acordao|nao conhecid|recurso.{0,30}julgad') then
      perform public.quadro_mover(v_caso, 'recurso', 'recurso no tribunal');
    end if;
  elsif d ~ 'provimento|provido|acordao|nao conhecid|recurso.{0,30}julgad' then
    perform public.quadro_voltar(v_caso, 'recurso', 'recurso julgado');
  end if;
  return null;
end $function$
;

CREATE OR REPLACE FUNCTION public.quadro_nivel(chave text)
 RETURNS integer
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case chave
    when 'prospeccao'  then 0 when 'iniciais'  then 1
    when 'atendimento' then 2 when 'audiencia' then 3
    when 'recurso'     then 4 when 'execucao'  then 5
    when 'encerrado'   then 6 end
$function$
;

CREATE OR REPLACE FUNCTION public.quadro_prazo()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.caso_id is null or public.sem_acento(coalesce(new.descricao, '')) !~ 'contestac' then return null; end if;
  if new.situacao in ('sugerido', 'confirmado') then
    perform public.quadro_mover(new.caso_id, 'iniciais', 'prazo de contestação até ' || to_char(new.data_fatal, 'DD/MM'));
  elsif new.situacao = 'cumprido' and not exists (
      select 1 from prazo p where p.caso_id = new.caso_id and p.id <> new.id
         and p.situacao in ('sugerido', 'confirmado') and public.sem_acento(p.descricao) ~ 'contestac') then
    perform public.quadro_mover(new.caso_id, 'atendimento', 'contestação protocolada', 'iniciais');
  end if;
  return null;
end $function$
;

CREATE OR REPLACE FUNCTION public.quadro_processo()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.caso_id is null then return null; end if;

  -- Processo cadastrado no caso: a inicial foi protocolada. Se for o cliente que se
  -- defende e a contestação ainda estiver aberta, espera ela ser cumprida (ver quadro_prazo).
  if (tg_op = 'INSERT' or old.caso_id is distinct from new.caso_id)
     and not exists (select 1 from prazo p where p.caso_id = new.caso_id
                       and p.situacao in ('sugerido', 'confirmado') and public.sem_acento(p.descricao) ~ 'contestac') then
    perform public.quadro_mover(new.caso_id, 'atendimento', 'processo cadastrado');
  end if;

  if new.fase = 'recurso' then
    perform public.quadro_mover(new.caso_id, 'recurso', 'fase do processo: recurso');
  elsif new.fase = 'execucao'
     or (tg_op = 'INSERT' and public.sem_acento(coalesce(new.classe, '')) ~ 'cumprimento de senten|execuc') then
    perform public.quadro_mover(new.caso_id, 'execucao', 'fase do processo: execução');
  elsif new.fase = 'arquivado' then
    if not exists (select 1 from processo p where p.caso_id = new.caso_id and p.fase <> 'arquivado') then
      perform public.quadro_mover(new.caso_id, 'encerrado', 'processos arquivados');
    end if;
  elsif tg_op = 'UPDATE' and old.fase = 'recurso' and new.fase = 'conhecimento' then
    perform public.quadro_voltar(new.caso_id, 'recurso', 'recurso decidido');
  end if;
  return null;
end $function$
;

CREATE OR REPLACE FUNCTION public.quadro_voltar(p_caso uuid, p_de text, p_motivo text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.quadro_mover(p_caso, 'atendimento', p_motivo, p_de);
  if exists (select 1 from evento e where e.caso_id = p_caso and e.tipo = 'audiencia'
              and e.situacao not in ('concluida', 'cancelada') and e.inicio >= now() - interval '1 day') then
    perform public.quadro_mover(p_caso, 'audiencia', p_motivo || '; há audiência marcada');
  end if;
end $function$
;

CREATE OR REPLACE FUNCTION public.sem_acento(t text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE STRICT
AS $function$
  select lower(unaccent(t));
$function$
;

CREATE OR REPLACE FUNCTION public.sincronizar_dicionario()
 RETURNS TABLE(novos integer, total integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare n int;
begin
  with base as (
    select codigo, mode() within group (order by descricao) as nome, count(*)::int as qtd
      from movimentacao
     where codigo is not null
     group by codigo
  )
  insert into movimento_dicionario (codigo, nome_cnj, ocorrencias)
  select codigo, nome, qtd from base
  on conflict (codigo) do update
     set ocorrencias   = excluded.ocorrencias,
         nome_cnj      = case when movimento_dicionario.revisado then movimento_dicionario.nome_cnj
                              else excluded.nome_cnj end,
         atualizado_em = now();
  get diagnostics n = row_count;
  return query select n, (select count(*)::int from movimento_dicionario);
end $function$
;

CREATE OR REPLACE FUNCTION public.somar_dias_uteis(desde date, n integer, p_uf text DEFAULT 'PE'::text)
 RETURNS date
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  d date := desde;
  contados integer := 0;
begin
  while contados < n loop
    d := d + 1;
    if extract(isodow from d) in (6, 7) then continue; end if;
    if exists (select 1 from public.feriado f
                where f.data = d
                  and (f.ambito::text not in ('estadual', 'municipal') or f.uf = p_uf)) then
      continue;
    end if;
    contados := contados + 1;
  end loop;
  return d;
end $function$
;

CREATE OR REPLACE FUNCTION public.sou_advogado()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ select meu_perfil() in ('titular', 'advogado') $function$
;

CREATE OR REPLACE FUNCTION public.sou_parceira()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.meu_escritorio() is null and public.minha_parceria() is not null
$function$
;

CREATE OR REPLACE FUNCTION public.tabelas_do_backup()
 RETURNS SETOF text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select table_name::text
    from information_schema.tables
   where table_schema = 'public'
     and table_type = 'BASE TABLE'
     and table_name not like '\_bk%'
     and table_name <> 'google_conta'
   order by table_name;
$function$
;

CREATE OR REPLACE FUNCTION public.vejo_financeiro()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ select meu_perfil() in ('titular', 'administrativo') $function$
;


-- ============================================================ 6. VISÕES

create or replace view public.caso_competencia as
 SELECT id,
    titulo,
    area_id,
    origem_id,
    encerrado_em,
    resultado,
    criado_em,
    ( SELECT min(p.data_ajuizamento) AS min
           FROM processo p
          WHERE ((p.caso_id = c.id) AND (p.data_ajuizamento IS NOT NULL))) AS primeira_distribuicao,
    LEAST((criado_em)::date, COALESCE(( SELECT min(p.data_ajuizamento) AS min
           FROM processo p
          WHERE ((p.caso_id = c.id) AND (p.data_ajuizamento IS NOT NULL))), (criado_em)::date)) AS competencia
   FROM caso c;

create or replace view public.caso_quadro as
 SELECT c.id,
    c.titulo,
    c.area,
    c.polo,
    c.resultado,
    c.encerrado_em,
    c.criado_em,
    cl.nome AS cliente_nome,
    COALESCE(cl.whatsapp, cl.telefone) AS fone,
    col.id AS coluna_id,
    col.nome AS coluna_nome,
    col.cor AS coluna_cor,
    col.ordem AS coluna_ordem,
    a.nome AS area_nome,
    ( SELECT count(*) AS count
           FROM processo p
          WHERE (p.caso_id = c.id)) AS processos,
    ( SELECT min(z.data_fatal) AS min
           FROM prazo z
          WHERE ((z.caso_id = c.id) AND (z.situacao = ANY (ARRAY['sugerido'::situacao_prazo, 'confirmado'::situacao_prazo])))) AS proximo_prazo,
    GREATEST(( SELECT max(m.data) AS max
           FROM (movimentacao m
             JOIN processo p ON ((p.id = m.processo_id)))
          WHERE (p.caso_id = c.id)), ( SELECT (max(i.data_disponibilizacao))::timestamp with time zone AS max
           FROM intimacao i
          WHERE ((i.caso_id = c.id) OR (i.processo_id IN ( SELECT p.id
                   FROM processo p
                  WHERE (p.caso_id = c.id)))))) AS ultima_movimentacao,
    ( SELECT min(p.data_ajuizamento) AS min
           FROM processo p
          WHERE ((p.caso_id = c.id) AND (p.data_ajuizamento IS NOT NULL))) AS primeira_distribuicao
   FROM (((caso c
     LEFT JOIN cliente cl ON ((cl.id = c.cliente_id)))
     LEFT JOIN coluna_caso col ON ((col.id = c.coluna_id)))
     LEFT JOIN area_atuacao a ON ((a.id = c.area_id)));

create or replace view public.cliente_painel as
 SELECT cl.id,
    cl.nome,
    cl.telefone,
    cl.whatsapp,
    cl.email,
    cl.criado_em,
    c.id AS caso_id,
    c.titulo AS caso_titulo,
    c.area,
    c.polo,
    c.area_id,
    c.origem_id,
    c.prescricao_em,
    c.prescricao_obs,
    c.encerrado_em,
    c.criado_em AS caso_criado_em,
    a.nome AS area_nome,
    o.nome AS origem_nome,
    ( SELECT count(*) AS count
           FROM processo p
          WHERE (p.caso_id = c.id)) AS processos,
    GREATEST(( SELECT max(m.data) AS max
           FROM (movimentacao m
             JOIN processo p ON ((p.id = m.processo_id)))
          WHERE (p.caso_id = c.id)), ( SELECT (max(i.data_disponibilizacao))::timestamp with time zone AS max
           FROM intimacao i
          WHERE ((i.caso_id = c.id) OR (i.processo_id IN ( SELECT p.id
                   FROM processo p
                  WHERE (p.caso_id = c.id)))))) AS ultima_movimentacao
   FROM (((cliente cl
     LEFT JOIN caso c ON ((c.cliente_id = cl.id)))
     LEFT JOIN area_atuacao a ON ((a.id = c.area_id)))
     LEFT JOIN origem_captacao o ON ((o.id = c.origem_id)));

create or replace view public.google_conta_visao as
 SELECT id,
    dono_id,
    email,
    calendar_id,
    ativo,
    ultimo_sync,
    ultimo_erro,
    criado_em,
    (refresh_token IS NOT NULL) AS conectada
   FROM google_conta;

create or replace view public.mensageria_painel as
 SELECT c.id AS caso_id,
    c.titulo,
    c.area,
    cl.id AS cliente_id,
    cl.nome,
    COALESCE(cl.whatsapp, cl.telefone) AS fone,
    ( SELECT max(i.data) AS max
           FROM interacao i
          WHERE (i.caso_id = c.id)) AS ultimo_contato,
    ( SELECT max(mt.data) AS max
           FROM (movimentacao_traduzida mt
             JOIN processo p ON ((p.id = mt.processo_id)))
          WHERE (p.caso_id = c.id)) AS ultima_movimentacao,
    ( SELECT count(*) AS count
           FROM (movimentacao_traduzida mt
             JOIN processo p ON ((p.id = mt.processo_id)))
          WHERE ((p.caso_id = c.id) AND mt.relevante AND (mt.data > COALESCE(( SELECT max(i.data) AS max
                   FROM interacao i
                  WHERE (i.caso_id = c.id)), (c.criado_em - '90 days'::interval))))) AS novidades,
    ( SELECT count(*) AS count
           FROM interacao i
          WHERE ((i.caso_id = c.id) AND (i.tipo = 'informativo'::text))) AS informativos
   FROM (caso c
     JOIN cliente cl ON ((cl.id = c.cliente_id)))
  WHERE (c.encerrado_em IS NULL);

create or replace view public.movimentacao_traduzida as
 SELECT m.id,
    m.processo_id,
    m.data,
    m.codigo,
    m.descricao,
    COALESCE(d.texto_cliente, m.descricao) AS texto_cliente,
    COALESCE(d.categoria, 'outro'::text) AS categoria,
    COALESCE(d.relevante, false) AS relevante
   FROM (movimentacao m
     LEFT JOIN movimento_dicionario d ON ((d.codigo = m.codigo)));

create or replace view public.playbook_trabalhista as
 SELECT id,
    area,
    tema,
    tese,
    quando_usar,
    texto_padrao,
    contra,
    fundamento,
    ordem,
    tese_id
   FROM playbook p
  WHERE ((escritorio_id = escritorio_da_minha_parceria()) AND (area = 'Trabalhista'::text) AND ativo);

create or replace view public.precedente_trabalhista as
 SELECT id,
    tribunal,
    tipo_recurso,
    numero,
    relator,
    orgao,
    julgamento,
    publicacao,
    tema,
    ementa,
    tese_codigo,
    confirmado,
    link,
    autoridade,
    situacao,
    verificado_em
   FROM precedente r
  WHERE ((escritorio_id = escritorio_da_minha_parceria()) AND (EXISTS ( SELECT 1
           FROM tese t
          WHERE ((t.escritorio_id = r.escritorio_id) AND (t.codigo = r.tese_codigo) AND (t.area = 'Trabalhista'::text)))));

create or replace view public.processo_painel as
 SELECT p.id,
    p.numero_cnj,
    p.numero_formatado,
    p.tribunal_sigla,
    p.orgao,
    p.classe,
    p.grau,
    p.assunto,
    p.data_ajuizamento,
    p.ultima_sync,
    p.monitorar,
    c.id AS caso_id,
    c.titulo AS caso_titulo,
    c.area,
    c.polo,
    c.criado_em AS caso_criado_em,
    cl.id AS cliente_id,
    cl.nome AS cliente_nome,
    cl.telefone,
    cl.whatsapp,
    GREATEST(( SELECT max(m.data) AS max
           FROM movimentacao m
          WHERE (m.processo_id = p.id)), ( SELECT (max(i.data_disponibilizacao))::timestamp with time zone AS max
           FROM intimacao i
          WHERE (i.processo_id = p.id))) AS ultima_movimentacao,
    ( SELECT count(*) AS count
           FROM movimentacao m
          WHERE (m.processo_id = p.id)) AS movimentacoes
   FROM ((processo p
     LEFT JOIN caso c ON ((c.id = p.caso_id)))
     LEFT JOIN cliente cl ON ((cl.id = c.cliente_id)));

create or replace view public.tese_trabalhista as
 SELECT id,
    area,
    codigo,
    titulo,
    rubrica,
    gatilho,
    texto_base,
    pedido_modelo,
    provas
   FROM tese t
  WHERE ((escritorio_id = escritorio_da_minha_parceria()) AND (area = 'Trabalhista'::text) AND ativo AND (codigo !~~ '\_%'::text));


-- ============================================================ 7. RLS LIGADO

alter table public._bk20_playbook enable row level security;

alter table public._bk20_tese enable row level security;

alter table public._bk21_caso enable row level security;

alter table public.achado enable row level security;

alter table public.area_atuacao enable row level security;

alter table public.assinatura enable row level security;

alter table public.auditoria enable row level security;

alter table public.banc_analise enable row level security;

alter table public.banc_contrato enable row level security;

alter table public.banc_desconto enable row level security;

alter table public.banc_documento enable row level security;

alter table public.banc_lancamento enable row level security;

alter table public.banc_media enable row level security;

alter table public.banc_pedido enable row level security;

alter table public.bot_clique enable row level security;

alter table public.bot_conversa enable row level security;

alter table public.bot_conversao enable row level security;

alter table public.bot_mensagem enable row level security;

alter table public.carteira_revisao enable row level security;

alter table public.casa_ambiente enable row level security;

alter table public.casa_item enable row level security;

alter table public.casa_orcamento enable row level security;

alter table public.caso enable row level security;

alter table public.caso_documento enable row level security;

alter table public.caso_tag enable row level security;

alter table public.categoria_financeira enable row level security;

alter table public.certame enable row level security;

alter table public.checklist_modelo enable row level security;

alter table public.cliente enable row level security;

alter table public.coluna_caso enable row level security;

alter table public.config_api enable row level security;

alter table public.credito_api enable row level security;

alter table public.decisao enable row level security;

alter table public.delegacao enable row level security;

alter table public.doc_texto enable row level security;

alter table public.documento enable row level security;

alter table public.escritorio enable row level security;

alter table public.evento enable row level security;

alter table public.familia enable row level security;

alter table public.familia_membro enable row level security;

alter table public.fato enable row level security;

alter table public.feriado enable row level security;

alter table public.ficha enable row level security;

alter table public.ficha_modelo enable row level security;

alter table public.google_conta enable row level security;

alter table public.google_link enable row level security;

alter table public.historico enable row level security;

alter table public.honorario enable row level security;

alter table public.informativo_rascunho enable row level security;

alter table public.interacao enable row level security;

alter table public.intimacao enable row level security;

alter table public.lancamento enable row level security;

alter table public.lead enable row level security;

alter table public.meta enable row level security;

alter table public.minuta enable row level security;

alter table public.movimentacao enable row level security;

alter table public.movimento_dicionario enable row level security;

alter table public.nfse_config enable row level security;

alter table public.nota_fiscal enable row level security;

alter table public.oab enable row level security;

alter table public.origem_captacao enable row level security;

alter table public.parceiro enable row level security;

alter table public.parceria enable row level security;

alter table public.parceria_membro enable row level security;

alter table public.parceria_recado enable row level security;

alter table public.parte enable row level security;

alter table public.peca_absorvida enable row level security;

alter table public.pessoal_cartao enable row level security;

alter table public.pessoal_cartao_credito enable row level security;

alter table public.pessoal_categoria enable row level security;

alter table public.pessoal_conta enable row level security;

alter table public.pessoal_extrato enable row level security;

alter table public.pessoal_fin_parcela enable row level security;

alter table public.pessoal_financiamento enable row level security;

alter table public.pessoal_lancamento enable row level security;

alter table public.pessoal_meta enable row level security;

alter table public.pessoal_pontos enable row level security;

alter table public.pessoal_projeto enable row level security;

alter table public.pessoal_recorrente enable row level security;

alter table public.pessoal_regra enable row level security;

alter table public.planejamento enable row level security;

alter table public.plano_investimento enable row level security;

alter table public.playbook enable row level security;

alter table public.prazo enable row level security;

alter table public.precedente enable row level security;

alter table public.preferencia enable row level security;

alter table public.prev_analise enable row level security;

alter table public.prev_atualizacao enable row level security;

alter table public.prev_cnj_visto enable row level security;

alter table public.prev_documento enable row level security;

alter table public.prev_indice enable row level security;

alter table public.prev_norma enable row level security;

alter table public.prev_parametro enable row level security;

alter table public.prev_pendencia enable row level security;

alter table public.prev_remuneracao enable row level security;

alter table public.prev_robo_execucao enable row level security;

alter table public.prev_simulacao enable row level security;

alter table public.prev_sobrevida enable row level security;

alter table public.prev_vinculo enable row level security;

alter table public.processo enable row level security;

alter table public.projeto enable row level security;

alter table public.projeto_nota enable row level security;

alter table public.regra enable row level security;

alter table public.tag enable row level security;

alter table public.tese enable row level security;

alter table public.tese_candidata enable row level security;

alter table public.timesheet enable row level security;

alter table public.tipo_caso enable row level security;

alter table public.tribunal enable row level security;

alter table public.tribunal_consulta enable row level security;

alter table public.usuario enable row level security;


-- ============================================================ 8. POLÍTICAS DE ACESSO (public e storage)

create policy achado_all on public.achado as permissive for all to public
  using ((escritorio_id IN ( SELECT usuario.escritorio_id
   FROM usuario
  WHERE (usuario.id = ( SELECT auth.uid() AS uid)))))
  with check ((escritorio_id IN ( SELECT usuario.escritorio_id
   FROM usuario
  WHERE (usuario.id = ( SELECT auth.uid() AS uid)))));

create policy area_membro on public.area_atuacao as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy area_parceria on public.area_atuacao as permissive for select to public
  using ((escritorio_id IN ( SELECT parceria.escritorio_id
   FROM parceria
  WHERE (parceria.id = ( SELECT minha_parceria() AS minha_parceria)))));

create policy assin_membro on public.assinatura as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)))
  with check ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy assinatura_parceria on public.assinatura as permissive for all to public
  using ((caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))))
  with check ((caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))));

create policy assinatura_sem_apagar on public.assinatura as restrictive for delete to public
  using ((( SELECT meu_escritorio() AS meu_escritorio) IS NOT NULL));

create policy aud_gravar on public.auditoria as permissive for insert to public
  with check ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy aud_ler on public.auditoria as permissive for select to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy aud_parceria on public.auditoria as permissive for select to public
  using ((parceria_id = ( SELECT minha_parceria() AS minha_parceria)));

create policy banc_analise_membro on public.banc_analise as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)))
  with check ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy banc_contrato_membro on public.banc_contrato as permissive for all to public
  using (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (EXISTS ( SELECT 1
   FROM banc_analise a
  WHERE (a.id = banc_contrato.analise_id)))))
  with check (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (EXISTS ( SELECT 1
   FROM banc_analise a
  WHERE (a.id = banc_contrato.analise_id)))));

create policy banc_desconto_membro on public.banc_desconto as permissive for all to public
  using (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (EXISTS ( SELECT 1
   FROM banc_analise a
  WHERE (a.id = banc_desconto.analise_id)))))
  with check (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (EXISTS ( SELECT 1
   FROM banc_analise a
  WHERE (a.id = banc_desconto.analise_id)))));

create policy banc_doc_membro on public.banc_documento as permissive for all to public
  using (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (EXISTS ( SELECT 1
   FROM banc_analise a
  WHERE (a.id = banc_documento.analise_id)))))
  with check (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (EXISTS ( SELECT 1
   FROM banc_analise a
  WHERE (a.id = banc_documento.analise_id)))));

create policy banc_lancamento_membro on public.banc_lancamento as permissive for all to public
  using (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (EXISTS ( SELECT 1
   FROM banc_analise a
  WHERE (a.id = banc_lancamento.analise_id)))))
  with check (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (EXISTS ( SELECT 1
   FROM banc_analise a
  WHERE (a.id = banc_lancamento.analise_id)))));

create policy banc_media_corrigir on public.banc_media as permissive for update to authenticated
  using ((( SELECT meu_escritorio() AS meu_escritorio) IS NOT NULL))
  with check ((( SELECT meu_escritorio() AS meu_escritorio) IS NOT NULL));

create policy banc_media_gravar on public.banc_media as permissive for insert to authenticated
  with check ((( SELECT meu_escritorio() AS meu_escritorio) IS NOT NULL));

create policy banc_media_ler on public.banc_media as permissive for select to authenticated
  using (true);

create policy banc_pedido_membro on public.banc_pedido as permissive for all to public
  using (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (EXISTS ( SELECT 1
   FROM banc_analise a
  WHERE (a.id = banc_pedido.analise_id)))))
  with check (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (EXISTS ( SELECT 1
   FROM banc_analise a
  WHERE (a.id = banc_pedido.analise_id)))));

create policy bot_conversa_membro on public.bot_conversa as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy bot_conversa_parceria on public.bot_conversa as permissive for select to public
  using ((lead_id IN ( SELECT lead.id
   FROM lead
  WHERE (lead.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))));

create policy bot_mensagem_membro on public.bot_mensagem as permissive for all to public
  using ((EXISTS ( SELECT 1
   FROM bot_conversa c
  WHERE ((c.id = bot_mensagem.conversa_id) AND (c.escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio))))));

create policy bot_mensagem_parceria on public.bot_mensagem as permissive for select to public
  using ((conversa_id IN ( SELECT c.id
   FROM bot_conversa c
  WHERE (c.lead_id IN ( SELECT lead.id
           FROM lead
          WHERE (lead.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))))));

create policy carteira_revisao_parceria on public.carteira_revisao as permissive for all to public
  using ((caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))))
  with check ((caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))));

create policy carteira_revisao_sem_apagar on public.carteira_revisao as restrictive for delete to public
  using ((( SELECT meu_escritorio() AS meu_escritorio) IS NOT NULL));

create policy cartrev_membro on public.carteira_revisao as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)))
  with check ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy casa_ambiente_familia on public.casa_ambiente as permissive for all to authenticated
  using ((familia_id = ( SELECT minha_familia() AS minha_familia)))
  with check ((familia_id = ( SELECT minha_familia() AS minha_familia)));

create policy casa_item_familia on public.casa_item as permissive for all to authenticated
  using ((familia_id = ( SELECT minha_familia() AS minha_familia)))
  with check ((familia_id = ( SELECT minha_familia() AS minha_familia)));

create policy casa_orcamento_familia on public.casa_orcamento as permissive for all to authenticated
  using ((familia_id = ( SELECT minha_familia() AS minha_familia)))
  with check ((familia_id = ( SELECT minha_familia() AS minha_familia)));

create policy caso_alterar on public.caso as permissive for update to authenticated
  using (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (( SELECT meu_perfil() AS meu_perfil) <> 'administrativo'::perfil_acesso) AND ((privado = false) OR (responsavel_id = ( SELECT auth.uid() AS uid)) OR (( SELECT meu_perfil() AS meu_perfil) = 'titular'::perfil_acesso))))
  with check (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (( SELECT meu_perfil() AS meu_perfil) <> 'administrativo'::perfil_acesso)));

create policy caso_apagar on public.caso as permissive for delete to authenticated
  using (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (( SELECT meu_perfil() AS meu_perfil) <> 'administrativo'::perfil_acesso) AND ((privado = false) OR (responsavel_id = ( SELECT auth.uid() AS uid)) OR (( SELECT meu_perfil() AS meu_perfil) = 'titular'::perfil_acesso))));

create policy caso_del_restrito on public.caso as restrictive for delete to public
  using (( SELECT pode('excluir_caso'::text) AS pode));

create policy caso_inserir on public.caso as permissive for insert to authenticated
  with check (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (( SELECT meu_perfil() AS meu_perfil) <> 'administrativo'::perfil_acesso)));

create policy caso_leitura on public.caso as permissive for select to public
  using (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND ((privado = false) OR (responsavel_id = ( SELECT auth.uid() AS uid)) OR (( SELECT meu_perfil() AS meu_perfil) = 'titular'::perfil_acesso))));

create policy caso_parceria on public.caso as permissive for all to public
  using ((parceria_id = ( SELECT minha_parceria() AS minha_parceria)));

create policy caso_documento_parceria on public.caso_documento as permissive for all to public
  using ((caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))))
  with check ((caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))));

create policy caso_documento_sem_apagar on public.caso_documento as restrictive for delete to public
  using ((( SELECT meu_escritorio() AS meu_escritorio) IS NOT NULL));

create policy casodoc_membro on public.caso_documento as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)))
  with check ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy caso_tag_parceria on public.caso_tag as permissive for all to public
  using ((caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))))
  with check ((caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))));

create policy caso_tag_sem_apagar on public.caso_tag as restrictive for delete to public
  using ((( SELECT meu_escritorio() AS meu_escritorio) IS NOT NULL));

create policy casotag_membro on public.caso_tag as permissive for all to public
  using ((EXISTS ( SELECT 1
   FROM caso c
  WHERE ((c.id = caso_tag.caso_id) AND (c.escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio))))))
  with check ((EXISTS ( SELECT 1
   FROM caso c
  WHERE ((c.id = caso_tag.caso_id) AND (c.escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio))))));

create policy catfin_restrito on public.categoria_financeira as permissive for all to public
  using (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND ( SELECT vejo_financeiro() AS vejo_financeiro)));

create policy certame_esc on public.certame as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)))
  with check ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy checklist_parceria on public.checklist_modelo as permissive for select to public
  using (((( SELECT minha_parceria() AS minha_parceria) IS NOT NULL) AND (escritorio_id IN ( SELECT parceria.escritorio_id
   FROM parceria
  WHERE (parceria.id = ( SELECT minha_parceria() AS minha_parceria))))));

create policy chkm_membro on public.checklist_modelo as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)))
  with check ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy cli_membro on public.cliente as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy cliente_del_restrito on public.cliente as restrictive for delete to public
  using (( SELECT pode('excluir_cliente'::text) AS pode));

create policy cliente_parceria on public.cliente as permissive for all to public
  using ((parceria_id = ( SELECT minha_parceria() AS minha_parceria)));

create policy col_membro on public.coluna_caso as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy coluna_parceria on public.coluna_caso as permissive for select to public
  using ((escritorio_id IN ( SELECT parceria.escritorio_id
   FROM parceria
  WHERE (parceria.id = ( SELECT minha_parceria() AS minha_parceria)))));

create policy cfgapi_membro on public.config_api as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)))
  with check ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy credapi_membro on public.credito_api as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)))
  with check ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy decisao_membro on public.decisao as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)))
  with check ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy deleg_membro on public.delegacao as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)))
  with check ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy delegacao_parceria on public.delegacao as permissive for all to public
  using (((caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))) OR (processo_id IN ( SELECT processo.id
   FROM processo
  WHERE (processo.parceria_id = ( SELECT minha_parceria() AS minha_parceria))))))
  with check (((caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))) OR (processo_id IN ( SELECT processo.id
   FROM processo
  WHERE (processo.parceria_id = ( SELECT minha_parceria() AS minha_parceria))))));

create policy delegacao_sem_apagar on public.delegacao as restrictive for delete to public
  using ((( SELECT meu_escritorio() AS meu_escritorio) IS NOT NULL));

create policy doc_texto_parceria on public.doc_texto as permissive for all to public
  using ((caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))))
  with check ((caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))));

create policy doc_texto_sem_apagar on public.doc_texto as restrictive for delete to public
  using ((( SELECT meu_escritorio() AS meu_escritorio) IS NOT NULL));

create policy doctexto_membro on public.doc_texto as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)))
  with check ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy doc_membro on public.documento as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy documento_parceria on public.documento as permissive for all to public
  using (((caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))) OR (processo_id IN ( SELECT processo.id
   FROM processo
  WHERE (processo.parceria_id = ( SELECT minha_parceria() AS minha_parceria))))))
  with check (((caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))) OR (processo_id IN ( SELECT processo.id
   FROM processo
  WHERE (processo.parceria_id = ( SELECT minha_parceria() AS minha_parceria))))));

create policy documento_sem_apagar on public.documento as restrictive for delete to public
  using ((( SELECT meu_escritorio() AS meu_escritorio) IS NOT NULL));

create policy esc_membro on public.escritorio as permissive for select to public
  using ((id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy evento_parceria on public.evento as permissive for all to public
  using ((parceria_id = ( SELECT minha_parceria() AS minha_parceria)));

create policy evt_membro on public.evento as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy familia_minha on public.familia as permissive for all to authenticated
  using ((id = ( SELECT minha_familia() AS minha_familia)))
  with check ((id = ( SELECT minha_familia() AS minha_familia)));

create policy familia_membro_minha on public.familia_membro as permissive for all to authenticated
  using ((familia_id = ( SELECT minha_familia() AS minha_familia)))
  with check ((familia_id = ( SELECT minha_familia() AS minha_familia)));

create policy fato_membro on public.fato as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)))
  with check ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy fato_parceria on public.fato as permissive for all to public
  using ((caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))))
  with check ((caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))));

create policy fato_sem_apagar on public.fato as restrictive for delete to public
  using ((( SELECT meu_escritorio() AS meu_escritorio) IS NOT NULL));

create policy fer_leitura on public.feriado as permissive for select to authenticated
  using (true);

create policy fi_esc on public.ficha as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)))
  with check ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy ficha_parceria on public.ficha as permissive for all to public
  using (((caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))) OR (lead_id IN ( SELECT lead.id
   FROM lead
  WHERE (lead.parceria_id = ( SELECT minha_parceria() AS minha_parceria))))))
  with check (((caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))) OR (lead_id IN ( SELECT lead.id
   FROM lead
  WHERE (lead.parceria_id = ( SELECT minha_parceria() AS minha_parceria))))));

create policy ficha_sem_apagar on public.ficha as restrictive for delete to public
  using ((( SELECT meu_escritorio() AS meu_escritorio) IS NOT NULL));

create policy ficha_modelo_parceria on public.ficha_modelo as permissive for select to public
  using (((escritorio_id IS NULL) OR (escritorio_id IN ( SELECT parceria.escritorio_id
   FROM parceria
  WHERE (parceria.id = ( SELECT minha_parceria() AS minha_parceria))))));

create policy fm_esc on public.ficha_modelo as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)))
  with check ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy gc_dono on public.google_conta as permissive for all to public
  using ((dono_id = ( SELECT auth.uid() AS uid)))
  with check ((dono_id = ( SELECT auth.uid() AS uid)));

create policy gl_dono on public.google_link as permissive for all to public
  using ((dono_id = ( SELECT auth.uid() AS uid)))
  with check ((dono_id = ( SELECT auth.uid() AS uid)));

create policy hist_leitura on public.historico as permissive for select to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy hon_parceria on public.honorario as permissive for all to public
  using ((caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))));

create policy hon_restrito on public.honorario as permissive for all to public
  using (((caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)))) AND ( SELECT vejo_financeiro() AS vejo_financeiro)));

create policy informativo_rascunho_parceria on public.informativo_rascunho as permissive for all to public
  using (((caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))) OR (processo_id IN ( SELECT processo.id
   FROM processo
  WHERE (processo.parceria_id = ( SELECT minha_parceria() AS minha_parceria))))))
  with check (((caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))) OR (processo_id IN ( SELECT processo.id
   FROM processo
  WHERE (processo.parceria_id = ( SELECT minha_parceria() AS minha_parceria))))));

create policy informativo_rascunho_sem_apagar on public.informativo_rascunho as restrictive for delete to public
  using ((( SELECT meu_escritorio() AS meu_escritorio) IS NOT NULL));

create policy rasc_all on public.informativo_rascunho as permissive for all to authenticated
  using ((escritorio_id IN ( SELECT usuario.escritorio_id
   FROM usuario
  WHERE (usuario.id = ( SELECT auth.uid() AS uid)))))
  with check ((escritorio_id IN ( SELECT usuario.escritorio_id
   FROM usuario
  WHERE (usuario.id = ( SELECT auth.uid() AS uid)))));

create policy inter_membro on public.interacao as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy interacao_parceria on public.interacao as permissive for all to public
  using ((caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))))
  with check ((caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))));

create policy interacao_sem_apagar on public.interacao as restrictive for delete to public
  using ((( SELECT meu_escritorio() AS meu_escritorio) IS NOT NULL));

create policy int_membro on public.intimacao as permissive for select to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy int_triagem on public.intimacao as permissive for update to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy intimacao_parceria_alt on public.intimacao as permissive for update to public
  using ((parceria_id = ( SELECT minha_parceria() AS minha_parceria)));

create policy intimacao_parceria_ler on public.intimacao as permissive for select to public
  using ((parceria_id = ( SELECT minha_parceria() AS minha_parceria)));

create policy fin_restrito on public.lancamento as permissive for all to public
  using (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND ( SELECT vejo_financeiro() AS vejo_financeiro)));

create policy lanc_del_restrito on public.lancamento as restrictive for delete to public
  using (( SELECT pode('excluir_lancamento'::text) AS pode));

create policy lancamento_parceria on public.lancamento as permissive for all to public
  using ((parceria_id = ( SELECT minha_parceria() AS minha_parceria)));

create policy lead_membro on public.lead as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy lead_parceria on public.lead as permissive for all to public
  using ((parceria_id = ( SELECT minha_parceria() AS minha_parceria)));

create policy meta_membro on public.meta as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy minuta_all on public.minuta as permissive for all to authenticated
  using ((escritorio_id IN ( SELECT usuario.escritorio_id
   FROM usuario
  WHERE (usuario.id = ( SELECT auth.uid() AS uid)))))
  with check ((escritorio_id IN ( SELECT usuario.escritorio_id
   FROM usuario
  WHERE (usuario.id = ( SELECT auth.uid() AS uid)))));

create policy minuta_parceria on public.minuta as permissive for all to public
  using ((caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))))
  with check ((caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))));

create policy minuta_sem_apagar on public.minuta as restrictive for delete to public
  using ((( SELECT meu_escritorio() AS meu_escritorio) IS NOT NULL));

create policy mov_membro on public.movimentacao as permissive for select to public
  using ((processo_id IN ( SELECT processo.id
   FROM processo
  WHERE (processo.escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)))));

create policy mov_parceria on public.movimentacao as permissive for select to public
  using ((processo_id IN ( SELECT processo.id
   FROM processo
  WHERE (processo.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))));

create policy dic_escrita on public.movimento_dicionario as permissive for all to authenticated
  using (( SELECT sou_advogado() AS sou_advogado))
  with check (( SELECT sou_advogado() AS sou_advogado));

create policy dic_leitura on public.movimento_dicionario as permissive for select to authenticated
  using (true);

create policy nfse_cfg_criar on public.nfse_config as permissive for insert to public
  with check (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (( SELECT meu_perfil() AS meu_perfil) = 'titular'::perfil_acesso)));

create policy nfse_cfg_ler on public.nfse_config as permissive for select to public
  using (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND ( SELECT vejo_financeiro() AS vejo_financeiro)));

create policy nfse_cfg_titular on public.nfse_config as permissive for update to public
  using (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (( SELECT meu_perfil() AS meu_perfil) = 'titular'::perfil_acesso)))
  with check (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (( SELECT meu_perfil() AS meu_perfil) = 'titular'::perfil_acesso)));

create policy nf_importar on public.nota_fiscal as permissive for insert to public
  with check (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND ( SELECT vejo_financeiro() AS vejo_financeiro) AND (origem = 'importada'::text) AND (situacao = ANY (ARRAY['emitida'::text, 'cancelada'::text])) AND (criado_por = ( SELECT auth.uid() AS uid))));

create policy nf_ler on public.nota_fiscal as permissive for select to public
  using (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND ( SELECT vejo_financeiro() AS vejo_financeiro)));

create policy nf_portal_registrar on public.nota_fiscal as permissive for insert to public
  with check (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND ( SELECT vejo_financeiro() AS vejo_financeiro) AND (origem = 'portal'::text) AND (situacao = 'emitida'::text) AND (criado_por = ( SELECT auth.uid() AS uid))));

create policy nf_portal_titular on public.nota_fiscal as permissive for update to public
  using (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (( SELECT meu_perfil() AS meu_perfil) = 'titular'::perfil_acesso) AND (origem = ANY (ARRAY['portal'::text, 'importada'::text]))))
  with check (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (( SELECT meu_perfil() AS meu_perfil) = 'titular'::perfil_acesso) AND (origem = ANY (ARRAY['portal'::text, 'importada'::text]))));

create policy nf_rascunho_apagar on public.nota_fiscal as permissive for delete to public
  using (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND ( SELECT vejo_financeiro() AS vejo_financeiro) AND (situacao = 'rascunho'::text)));

create policy nf_rascunho_criar on public.nota_fiscal as permissive for insert to public
  with check (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND ( SELECT vejo_financeiro() AS vejo_financeiro) AND (situacao = 'rascunho'::text) AND (criado_por = ( SELECT auth.uid() AS uid))));

create policy nf_rascunho_editar on public.nota_fiscal as permissive for update to public
  using (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND ( SELECT vejo_financeiro() AS vejo_financeiro) AND (situacao = 'rascunho'::text)))
  with check (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND ( SELECT vejo_financeiro() AS vejo_financeiro) AND (situacao = 'rascunho'::text)));

create policy oab_membro on public.oab as permissive for select to public
  using (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) OR (usuario_id IN ( SELECT usuario.id
   FROM usuario
  WHERE (usuario.escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio))))));

create policy orig_membro on public.origem_captacao as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy origem_parceria on public.origem_captacao as permissive for select to public
  using (((( SELECT minha_parceria() AS minha_parceria) IS NOT NULL) AND (escritorio_id IN ( SELECT parceria.escritorio_id
   FROM parceria
  WHERE (parceria.id = ( SELECT minha_parceria() AS minha_parceria)))) AND (na_parceria OR (parceria_id = ( SELECT minha_parceria() AS minha_parceria)))));

create policy parc_membro on public.parceiro as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)))
  with check ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy parceria_dono on public.parceria as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy parceria_vejo on public.parceria as permissive for select to public
  using (((id = ( SELECT minha_parceria() AS minha_parceria)) OR (escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio))));

create policy parceria_membro_dono on public.parceria_membro as permissive for all to public
  using ((parceria_id IN ( SELECT parceria.id
   FROM parceria
  WHERE (parceria.escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)))));

create policy parceria_membro_vejo on public.parceria_membro as permissive for select to public
  using (((parceria_id = ( SELECT minha_parceria() AS minha_parceria)) OR (parceria_id IN ( SELECT parceria.id
   FROM parceria
  WHERE (parceria.escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio))))));

create policy recado_parceria on public.parceria_recado as permissive for all to public
  using (((parceria_id = ( SELECT minha_parceria() AS minha_parceria)) OR (parceria_id IN ( SELECT parceria.id
   FROM parceria
  WHERE (parceria.escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio))))));

create policy parte_membro on public.parte as permissive for all to public
  using (((processo_id IN ( SELECT processo.id
   FROM processo
  WHERE (processo.escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)))) OR (caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio))))));

create policy parte_parceria on public.parte as permissive for all to public
  using (((caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))) OR (processo_id IN ( SELECT processo.id
   FROM processo
  WHERE (processo.parceria_id = ( SELECT minha_parceria() AS minha_parceria))))))
  with check (((caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))) OR (processo_id IN ( SELECT processo.id
   FROM processo
  WHERE (processo.parceria_id = ( SELECT minha_parceria() AS minha_parceria))))));

create policy parte_sem_apagar on public.parte as restrictive for delete to public
  using ((( SELECT meu_escritorio() AS meu_escritorio) IS NOT NULL));

create policy peca_membro on public.peca_absorvida as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)))
  with check ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy pessoal_cartao_familia on public.pessoal_cartao as permissive for all to authenticated
  using ((familia_id = ( SELECT minha_familia() AS minha_familia)))
  with check ((familia_id = ( SELECT minha_familia() AS minha_familia)));

create policy pessoal_cartao_credito_familia on public.pessoal_cartao_credito as permissive for all to authenticated
  using ((familia_id = ( SELECT minha_familia() AS minha_familia)))
  with check ((familia_id = ( SELECT minha_familia() AS minha_familia)));

create policy pessoal_categoria_familia on public.pessoal_categoria as permissive for all to authenticated
  using ((familia_id = ( SELECT minha_familia() AS minha_familia)))
  with check ((familia_id = ( SELECT minha_familia() AS minha_familia)));

create policy pessoal_conta_familia on public.pessoal_conta as permissive for all to authenticated
  using ((familia_id = ( SELECT minha_familia() AS minha_familia)))
  with check ((familia_id = ( SELECT minha_familia() AS minha_familia)));

create policy pessoal_extrato_familia on public.pessoal_extrato as permissive for all to authenticated
  using ((familia_id = ( SELECT minha_familia() AS minha_familia)))
  with check ((familia_id = ( SELECT minha_familia() AS minha_familia)));

create policy pessoal_fin_parcela_familia on public.pessoal_fin_parcela as permissive for all to authenticated
  using ((familia_id = ( SELECT minha_familia() AS minha_familia)))
  with check ((familia_id = ( SELECT minha_familia() AS minha_familia)));

create policy pessoal_financiamento_familia on public.pessoal_financiamento as permissive for all to authenticated
  using ((familia_id = ( SELECT minha_familia() AS minha_familia)))
  with check ((familia_id = ( SELECT minha_familia() AS minha_familia)));

create policy pessoal_lancamento_familia on public.pessoal_lancamento as permissive for all to authenticated
  using ((familia_id = ( SELECT minha_familia() AS minha_familia)))
  with check ((familia_id = ( SELECT minha_familia() AS minha_familia)));

create policy pessoal_meta_familia on public.pessoal_meta as permissive for all to authenticated
  using ((familia_id = ( SELECT minha_familia() AS minha_familia)))
  with check ((familia_id = ( SELECT minha_familia() AS minha_familia)));

create policy pessoal_pontos_familia on public.pessoal_pontos as permissive for all to authenticated
  using ((familia_id = ( SELECT minha_familia() AS minha_familia)))
  with check ((familia_id = ( SELECT minha_familia() AS minha_familia)));

create policy pessoal_projeto_familia on public.pessoal_projeto as permissive for all to authenticated
  using ((familia_id = ( SELECT minha_familia() AS minha_familia)))
  with check ((familia_id = ( SELECT minha_familia() AS minha_familia)));

create policy pessoal_recorrente_familia on public.pessoal_recorrente as permissive for all to authenticated
  using ((familia_id = ( SELECT minha_familia() AS minha_familia)))
  with check ((familia_id = ( SELECT minha_familia() AS minha_familia)));

create policy pessoal_regra_familia on public.pessoal_regra as permissive for all to authenticated
  using ((familia_id = ( SELECT minha_familia() AS minha_familia)))
  with check ((familia_id = ( SELECT minha_familia() AS minha_familia)));

create policy planejamento_escritorio on public.planejamento as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)))
  with check ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy planoinv_membro on public.plano_investimento as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)))
  with check ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy playbook_membro on public.playbook as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)))
  with check ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy prazo_advogado_altera on public.prazo as permissive for update to public
  using (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND ( SELECT sou_advogado() AS sou_advogado)));

create policy prazo_advogado_escreve on public.prazo as permissive for insert to public
  with check (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND ( SELECT sou_advogado() AS sou_advogado)));

create policy prazo_advogado_exclui on public.prazo as permissive for delete to public
  using (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (( SELECT meu_perfil() AS meu_perfil) = 'titular'::perfil_acesso)));

create policy prazo_leitura on public.prazo as permissive for select to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy prazo_parceria on public.prazo as permissive for all to public
  using ((parceria_id = ( SELECT minha_parceria() AS minha_parceria)));

create policy prec_all on public.precedente as permissive for all to authenticated
  using ((escritorio_id IN ( SELECT usuario.escritorio_id
   FROM usuario
  WHERE (usuario.id = ( SELECT auth.uid() AS uid)))))
  with check ((escritorio_id IN ( SELECT usuario.escritorio_id
   FROM usuario
  WHERE (usuario.id = ( SELECT auth.uid() AS uid)))));

create policy pref_membro on public.preferencia as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)))
  with check ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy prev_analise_membro on public.prev_analise as permissive for all to public
  using (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (EXISTS ( SELECT 1
   FROM caso c
  WHERE (c.id = prev_analise.caso_id)))))
  with check (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (EXISTS ( SELECT 1
   FROM caso c
  WHERE (c.id = prev_analise.caso_id)))));

create policy prev_atual_ler on public.prev_atualizacao as permissive for select to authenticated
  using (true);

create policy prev_atual_titular on public.prev_atualizacao as permissive for all to authenticated
  using ((( SELECT meu_perfil() AS meu_perfil) = 'titular'::perfil_acesso))
  with check ((( SELECT meu_perfil() AS meu_perfil) = 'titular'::perfil_acesso));

create policy prev_doc_membro on public.prev_documento as permissive for all to public
  using (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (EXISTS ( SELECT 1
   FROM prev_analise a
  WHERE (a.id = prev_documento.analise_id)))))
  with check (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (EXISTS ( SELECT 1
   FROM prev_analise a
  WHERE (a.id = prev_documento.analise_id)))));

create policy prev_indice_ler on public.prev_indice as permissive for select to authenticated
  using (true);

create policy prev_indice_titular on public.prev_indice as permissive for all to authenticated
  using ((( SELECT meu_perfil() AS meu_perfil) = 'titular'::perfil_acesso))
  with check ((( SELECT meu_perfil() AS meu_perfil) = 'titular'::perfil_acesso));

create policy prev_norma_ler on public.prev_norma as permissive for select to authenticated
  using (true);

create policy prev_norma_titular on public.prev_norma as permissive for all to authenticated
  using ((( SELECT meu_perfil() AS meu_perfil) = 'titular'::perfil_acesso))
  with check ((( SELECT meu_perfil() AS meu_perfil) = 'titular'::perfil_acesso));

create policy prev_param_ler on public.prev_parametro as permissive for select to authenticated
  using (true);

create policy prev_param_titular on public.prev_parametro as permissive for all to authenticated
  using ((( SELECT meu_perfil() AS meu_perfil) = 'titular'::perfil_acesso))
  with check ((( SELECT meu_perfil() AS meu_perfil) = 'titular'::perfil_acesso));

create policy prev_pend_membro on public.prev_pendencia as permissive for all to public
  using (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (EXISTS ( SELECT 1
   FROM prev_analise a
  WHERE (a.id = prev_pendencia.analise_id)))))
  with check (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (EXISTS ( SELECT 1
   FROM prev_analise a
  WHERE (a.id = prev_pendencia.analise_id)))));

create policy prev_remun_membro on public.prev_remuneracao as permissive for all to public
  using (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (EXISTS ( SELECT 1
   FROM prev_analise a
  WHERE (a.id = prev_remuneracao.analise_id)))))
  with check (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (EXISTS ( SELECT 1
   FROM prev_analise a
  WHERE (a.id = prev_remuneracao.analise_id)))));

create policy prev_robo_ler on public.prev_robo_execucao as permissive for select to authenticated
  using (true);

create policy prev_sim_membro on public.prev_simulacao as permissive for all to public
  using (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (EXISTS ( SELECT 1
   FROM prev_analise a
  WHERE (a.id = prev_simulacao.analise_id)))))
  with check (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (EXISTS ( SELECT 1
   FROM prev_analise a
  WHERE (a.id = prev_simulacao.analise_id)))));

create policy prev_sobrevida_ler on public.prev_sobrevida as permissive for select to authenticated
  using (true);

create policy prev_sobrevida_titular on public.prev_sobrevida as permissive for all to authenticated
  using ((( SELECT meu_perfil() AS meu_perfil) = 'titular'::perfil_acesso))
  with check ((( SELECT meu_perfil() AS meu_perfil) = 'titular'::perfil_acesso));

create policy prev_vinculo_membro on public.prev_vinculo as permissive for all to public
  using (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (EXISTS ( SELECT 1
   FROM prev_analise a
  WHERE (a.id = prev_vinculo.analise_id)))))
  with check (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (EXISTS ( SELECT 1
   FROM prev_analise a
  WHERE (a.id = prev_vinculo.analise_id)))));

create policy proc_membro on public.processo as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy processo_del_restrito on public.processo as restrictive for delete to public
  using (( SELECT pode('excluir_processo'::text) AS pode));

create policy processo_parceria on public.processo as permissive for all to public
  using ((parceria_id = ( SELECT minha_parceria() AS minha_parceria)));

create policy projeto_escritorio on public.projeto as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)))
  with check ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy projeto_nota_escritorio on public.projeto_nota as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)))
  with check ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy regra_membro on public.regra as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)))
  with check ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy tag_membro on public.tag as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)))
  with check ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy tag_parceria on public.tag as permissive for select to public
  using ((escritorio_id IN ( SELECT parceria.escritorio_id
   FROM parceria
  WHERE (parceria.id = ( SELECT minha_parceria() AS minha_parceria)))));

create policy tese_all on public.tese as permissive for all to authenticated
  using ((escritorio_id IN ( SELECT usuario.escritorio_id
   FROM usuario
  WHERE (usuario.id = ( SELECT auth.uid() AS uid)))))
  with check ((escritorio_id IN ( SELECT usuario.escritorio_id
   FROM usuario
  WHERE (usuario.id = ( SELECT auth.uid() AS uid)))));

create policy cand_all on public.tese_candidata as permissive for all to authenticated
  using ((escritorio_id IN ( SELECT usuario.escritorio_id
   FROM usuario
  WHERE (usuario.id = ( SELECT auth.uid() AS uid)))))
  with check ((escritorio_id IN ( SELECT usuario.escritorio_id
   FROM usuario
  WHERE (usuario.id = ( SELECT auth.uid() AS uid)))));

create policy timesheet_parceria on public.timesheet as permissive for all to public
  using ((caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))))
  with check ((caso_id IN ( SELECT caso.id
   FROM caso
  WHERE (caso.parceria_id = ( SELECT minha_parceria() AS minha_parceria)))));

create policy timesheet_sem_apagar on public.timesheet as restrictive for delete to public
  using ((( SELECT meu_escritorio() AS meu_escritorio) IS NOT NULL));

create policy ts_proprio on public.timesheet as permissive for all to public
  using (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND ((usuario_id = ( SELECT auth.uid() AS uid)) OR (( SELECT meu_perfil() AS meu_perfil) = 'titular'::perfil_acesso))));

create policy tipo_caso_parceria on public.tipo_caso as permissive for select to public
  using (((( SELECT minha_parceria() AS minha_parceria) IS NOT NULL) AND (escritorio_id IN ( SELECT parceria.escritorio_id
   FROM parceria
  WHERE (parceria.id = ( SELECT minha_parceria() AS minha_parceria))))));

create policy tipocaso_membro on public.tipo_caso as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)))
  with check ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy trib_leitura on public.tribunal as permissive for select to authenticated
  using (true);

create policy tribunal_consulta_membro on public.tribunal_consulta as permissive for all to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)))
  with check ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy usr_membro on public.usuario as permissive for select to public
  using ((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)));

create policy usr_titular_gerencia on public.usuario as permissive for all to public
  using (((escritorio_id = ( SELECT meu_escritorio() AS meu_escritorio)) AND (( SELECT meu_perfil() AS meu_perfil) = 'titular'::perfil_acesso)));

create policy backup_limpar on storage.objects as permissive for delete to authenticated
  using (((bucket_id = 'backup'::text) AND (( SELECT meu_perfil() AS meu_perfil) = 'titular'::perfil_acesso)));

create policy backup_ver on storage.objects as permissive for select to authenticated
  using (((bucket_id = 'backup'::text) AND (( SELECT meu_perfil() AS meu_perfil) = 'titular'::perfil_acesso)));

create policy banc_arq_apagar on storage.objects as permissive for delete to authenticated
  using (((bucket_id = 'bancario'::text) AND ((storage.foldername(name))[1] = (meu_escritorio())::text)));

create policy banc_arq_gravar on storage.objects as permissive for insert to authenticated
  with check (((bucket_id = 'bancario'::text) AND ((storage.foldername(name))[1] = (meu_escritorio())::text)));

create policy banc_arq_ler on storage.objects as permissive for select to authenticated
  using (((bucket_id = 'bancario'::text) AND ((storage.foldername(name))[1] = (meu_escritorio())::text)));

create policy casa_arq_apagar on storage.objects as permissive for delete to authenticated
  using (((bucket_id = 'casa'::text) AND ((storage.foldername(name))[1] = (minha_familia())::text)));

create policy casa_arq_gravar on storage.objects as permissive for insert to authenticated
  with check (((bucket_id = 'casa'::text) AND ((storage.foldername(name))[1] = (minha_familia())::text)));

create policy casa_arq_ler on storage.objects as permissive for select to authenticated
  using (((bucket_id = 'casa'::text) AND ((storage.foldername(name))[1] = (minha_familia())::text)));

create policy casa_arq_trocar on storage.objects as permissive for update to authenticated
  using (((bucket_id = 'casa'::text) AND ((storage.foldername(name))[1] = (minha_familia())::text)));

create policy contrato_arq_apagar on storage.objects as permissive for delete to authenticated
  using (((bucket_id = 'contratos'::text) AND ((storage.foldername(name))[1] = (meu_escritorio())::text) AND vejo_financeiro()));

create policy contrato_arq_gravar on storage.objects as permissive for insert to authenticated
  with check (((bucket_id = 'contratos'::text) AND ((storage.foldername(name))[1] = (meu_escritorio())::text) AND vejo_financeiro()));

create policy contrato_arq_ler on storage.objects as permissive for select to authenticated
  using (((bucket_id = 'contratos'::text) AND ((storage.foldername(name))[1] = (meu_escritorio())::text) AND vejo_financeiro()));

create policy contrato_arq_trocar on storage.objects as permissive for update to authenticated
  using (((bucket_id = 'contratos'::text) AND ((storage.foldername(name))[1] = (meu_escritorio())::text) AND vejo_financeiro()));

create policy contratos_parceria_gravar on storage.objects as permissive for insert to authenticated
  with check (((bucket_id = 'contratos'::text) AND ((storage.foldername(name))[2] IN ( SELECT (caso.id)::text AS id
   FROM caso
  WHERE (caso.parceria_id = minha_parceria())))));

create policy contratos_parceria_ler on storage.objects as permissive for select to authenticated
  using (((bucket_id = 'contratos'::text) AND ((storage.foldername(name))[2] IN ( SELECT (caso.id)::text AS id
   FROM caso
  WHERE (caso.parceria_id = minha_parceria())))));

create policy fichas_apagar on storage.objects as permissive for delete to authenticated
  using (((bucket_id = 'fichas'::text) AND ((storage.foldername(name))[1] = (meu_escritorio())::text)));

create policy fichas_gravar on storage.objects as permissive for insert to authenticated
  with check (((bucket_id = 'fichas'::text) AND ((storage.foldername(name))[1] = (meu_escritorio())::text)));

create policy fichas_ler on storage.objects as permissive for select to authenticated
  using (((bucket_id = 'fichas'::text) AND ((storage.foldername(name))[1] = (meu_escritorio())::text)));

create policy fichas_parceria_gravar on storage.objects as permissive for insert to authenticated
  with check (((bucket_id = 'fichas'::text) AND ((storage.foldername(name))[2] IN ( SELECT (f.id)::text AS id
   FROM ficha f
  WHERE ((f.caso_id IN ( SELECT caso.id
           FROM caso
          WHERE (caso.parceria_id = minha_parceria()))) OR (f.lead_id IN ( SELECT lead.id
           FROM lead
          WHERE (lead.parceria_id = minha_parceria()))))))));

create policy fichas_parceria_ler on storage.objects as permissive for select to authenticated
  using (((bucket_id = 'fichas'::text) AND ((storage.foldername(name))[2] IN ( SELECT (f.id)::text AS id
   FROM ficha f
  WHERE ((f.caso_id IN ( SELECT caso.id
           FROM caso
          WHERE (caso.parceria_id = minha_parceria()))) OR (f.lead_id IN ( SELECT lead.id
           FROM lead
          WHERE (lead.parceria_id = minha_parceria()))))))));

create policy fichas_trocar on storage.objects as permissive for update to authenticated
  using (((bucket_id = 'fichas'::text) AND ((storage.foldername(name))[1] = (meu_escritorio())::text)));

create policy fin_apagar on storage.objects as permissive for delete to authenticated
  using (((bucket_id = 'financeiro'::text) AND ((storage.foldername(name))[1] = (auth.uid())::text)));

create policy fin_gravar on storage.objects as permissive for insert to authenticated
  with check (((bucket_id = 'financeiro'::text) AND ((storage.foldername(name))[1] = (auth.uid())::text)));

create policy fin_ler on storage.objects as permissive for select to authenticated
  using (((bucket_id = 'financeiro'::text) AND ((storage.foldername(name))[1] = (auth.uid())::text)));

create policy financeiro_fam_apagar on storage.objects as permissive for delete to authenticated
  using (((bucket_id = 'financeiro'::text) AND ((storage.foldername(name))[1] = (minha_familia())::text)));

create policy financeiro_fam_gravar on storage.objects as permissive for insert to authenticated
  with check (((bucket_id = 'financeiro'::text) AND ((storage.foldername(name))[1] = (minha_familia())::text)));

create policy financeiro_fam_ler on storage.objects as permissive for select to authenticated
  using (((bucket_id = 'financeiro'::text) AND ((storage.foldername(name))[1] = (minha_familia())::text)));

create policy modelos_leitura_autenticada on storage.objects as permissive for select to authenticated
  using ((bucket_id = 'modelos'::text));

create policy prev_arq_apagar on storage.objects as permissive for delete to authenticated
  using (((bucket_id = 'previdenciario'::text) AND ((storage.foldername(name))[1] = (meu_escritorio())::text)));

create policy prev_arq_gravar on storage.objects as permissive for insert to authenticated
  with check (((bucket_id = 'previdenciario'::text) AND ((storage.foldername(name))[1] = (meu_escritorio())::text)));

create policy prev_arq_ler on storage.objects as permissive for select to authenticated
  using (((bucket_id = 'previdenciario'::text) AND ((storage.foldername(name))[1] = (meu_escritorio())::text)));

create policy prev_arq_trocar on storage.objects as permissive for update to authenticated
  using (((bucket_id = 'previdenciario'::text) AND ((storage.foldername(name))[1] = (meu_escritorio())::text)));


-- ============================================================ 9. GATILHOS

CREATE TRIGGER a_escritorio_pelo_caso BEFORE INSERT ON public.assinatura FOR EACH ROW EXECUTE FUNCTION escritorio_pelo_caso();

CREATE TRIGGER aud_assinatura AFTER INSERT OR DELETE OR UPDATE ON public.assinatura FOR EACH ROW EXECUTE FUNCTION anotar();

CREATE TRIGGER aud_banc_analise AFTER INSERT OR DELETE OR UPDATE ON public.banc_analise FOR EACH ROW EXECUTE FUNCTION anotar();

CREATE TRIGGER a_escritorio_pelo_caso BEFORE INSERT ON public.carteira_revisao FOR EACH ROW EXECUTE FUNCTION escritorio_pelo_caso();

CREATE TRIGGER a_parceria_pela_origem BEFORE INSERT OR UPDATE OF origem_id, origem2_id, parceria_id ON public.caso FOR EACH ROW EXECUTE FUNCTION parceria_pela_origem();

CREATE TRIGGER aud_caso AFTER INSERT OR DELETE OR UPDATE ON public.caso FOR EACH ROW EXECUTE FUNCTION anotar();

CREATE TRIGGER quadro_caso_encerrado AFTER UPDATE OF encerrado_em ON public.caso FOR EACH ROW EXECUTE FUNCTION quadro_caso_encerrado();

CREATE TRIGGER quadro_caso_mao BEFORE UPDATE OF coluna_id ON public.caso FOR EACH ROW EXECUTE FUNCTION quadro_caso_mao();

CREATE TRIGGER quadro_caso_novo BEFORE INSERT ON public.caso FOR EACH ROW EXECUTE FUNCTION quadro_caso_novo();

CREATE TRIGGER tg_parceria_guarda_caso BEFORE INSERT OR UPDATE ON public.caso FOR EACH ROW EXECUTE FUNCTION parceria_guarda();

CREATE TRIGGER a_escritorio_pelo_caso BEFORE INSERT ON public.caso_documento FOR EACH ROW EXECUTE FUNCTION escritorio_pelo_caso();

CREATE TRIGGER aud_caso_documento AFTER INSERT OR DELETE OR UPDATE ON public.caso_documento FOR EACH ROW EXECUTE FUNCTION anotar();

CREATE TRIGGER a_parceria_pela_origem BEFORE INSERT OR UPDATE OF origem_id, origem2_id, parceria_id ON public.cliente FOR EACH ROW EXECUTE FUNCTION parceria_pela_origem();

CREATE TRIGGER aud_cliente AFTER INSERT OR DELETE OR UPDATE ON public.cliente FOR EACH ROW EXECUTE FUNCTION anotar();

CREATE TRIGGER tg_parceria_guarda_cliente BEFORE INSERT OR UPDATE ON public.cliente FOR EACH ROW EXECUTE FUNCTION parceria_guarda();

CREATE TRIGGER a_escritorio_pelo_caso BEFORE INSERT ON public.delegacao FOR EACH ROW EXECUTE FUNCTION escritorio_pelo_caso();

CREATE TRIGGER aud_delegacao AFTER INSERT OR DELETE OR UPDATE ON public.delegacao FOR EACH ROW EXECUTE FUNCTION anotar();

CREATE TRIGGER a_escritorio_pelo_caso BEFORE INSERT ON public.doc_texto FOR EACH ROW EXECUTE FUNCTION escritorio_pelo_caso();

CREATE TRIGGER a_escritorio_pelo_caso BEFORE INSERT ON public.documento FOR EACH ROW EXECUTE FUNCTION escritorio_pelo_caso();

CREATE TRIGGER aud_documento AFTER INSERT OR DELETE OR UPDATE ON public.documento FOR EACH ROW EXECUTE FUNCTION anotar();

CREATE TRIGGER aud_evento AFTER INSERT OR DELETE OR UPDATE ON public.evento FOR EACH ROW EXECUTE FUNCTION anotar();

CREATE TRIGGER quadro_evento AFTER INSERT OR DELETE OR UPDATE OF tipo, situacao, caso_id, inicio ON public.evento FOR EACH ROW EXECUTE FUNCTION quadro_evento();

CREATE TRIGGER tg_parceria_guarda_evento BEFORE INSERT OR UPDATE ON public.evento FOR EACH ROW EXECUTE FUNCTION parceria_guarda();

CREATE TRIGGER a_escritorio_pelo_caso BEFORE INSERT ON public.fato FOR EACH ROW EXECUTE FUNCTION escritorio_pelo_caso();

CREATE TRIGGER aud_fato AFTER INSERT OR DELETE OR UPDATE ON public.fato FOR EACH ROW EXECUTE FUNCTION anotar();

CREATE TRIGGER a_escritorio_pelo_caso BEFORE INSERT ON public.ficha FOR EACH ROW EXECUTE FUNCTION escritorio_pelo_caso();

CREATE TRIGGER aud_ficha AFTER INSERT OR DELETE OR UPDATE ON public.ficha FOR EACH ROW EXECUTE FUNCTION anotar();

CREATE TRIGGER aud_honorario AFTER INSERT OR DELETE OR UPDATE ON public.honorario FOR EACH ROW EXECUTE FUNCTION anotar();

CREATE TRIGGER a_escritorio_pelo_caso BEFORE INSERT ON public.informativo_rascunho FOR EACH ROW EXECUTE FUNCTION escritorio_pelo_caso();

CREATE TRIGGER a_escritorio_pelo_caso BEFORE INSERT ON public.interacao FOR EACH ROW EXECUTE FUNCTION escritorio_pelo_caso();

CREATE TRIGGER aud_interacao AFTER INSERT OR DELETE OR UPDATE ON public.interacao FOR EACH ROW EXECUTE FUNCTION anotar();

CREATE TRIGGER marcar_ato_critico BEFORE INSERT OR UPDATE OF texto, tipo_documento ON public.intimacao FOR EACH ROW EXECUTE FUNCTION marcar_ato_critico();

CREATE TRIGGER tg_parceria_guarda_intimacao BEFORE INSERT OR UPDATE ON public.intimacao FOR EACH ROW EXECUTE FUNCTION parceria_guarda();

CREATE TRIGGER aud_lancamento AFTER INSERT OR DELETE OR UPDATE ON public.lancamento FOR EACH ROW EXECUTE FUNCTION anotar();

CREATE TRIGGER tg_parceria_guarda_lancamento BEFORE INSERT OR UPDATE ON public.lancamento FOR EACH ROW EXECUTE FUNCTION parceria_guarda();

CREATE TRIGGER a_parceria_pela_origem BEFORE INSERT OR UPDATE OF origem_id, origem2_id, parceria_id ON public.lead FOR EACH ROW EXECUTE FUNCTION parceria_pela_origem();

CREATE TRIGGER aud_lead AFTER INSERT OR DELETE OR UPDATE ON public.lead FOR EACH ROW EXECUTE FUNCTION anotar();

CREATE TRIGGER protocolo_quando_vira_caso AFTER UPDATE OF caso_id ON public.lead FOR EACH ROW EXECUTE FUNCTION protocolo_quando_vira_caso();

CREATE TRIGGER tg_parceria_guarda_lead BEFORE INSERT OR UPDATE ON public.lead FOR EACH ROW EXECUTE FUNCTION parceria_guarda();

CREATE TRIGGER a_escritorio_pelo_caso BEFORE INSERT ON public.minuta FOR EACH ROW EXECUTE FUNCTION escritorio_pelo_caso();

CREATE TRIGGER aud_minuta AFTER INSERT OR DELETE OR UPDATE ON public.minuta FOR EACH ROW EXECUTE FUNCTION anotar();

CREATE TRIGGER quadro_movimentacao AFTER INSERT ON public.movimentacao FOR EACH ROW EXECUTE FUNCTION quadro_movimentacao();

CREATE TRIGGER aud_nota_fiscal AFTER INSERT OR DELETE OR UPDATE ON public.nota_fiscal FOR EACH ROW EXECUTE FUNCTION anotar();

CREATE TRIGGER aud_parceiro AFTER INSERT OR DELETE OR UPDATE ON public.parceiro FOR EACH ROW EXECUTE FUNCTION anotar();

CREATE TRIGGER aud_parceria_recado AFTER INSERT OR DELETE OR UPDATE ON public.parceria_recado FOR EACH ROW EXECUTE FUNCTION anotar();

CREATE TRIGGER aud_parte AFTER INSERT OR DELETE OR UPDATE ON public.parte FOR EACH ROW EXECUTE FUNCTION anotar();

CREATE TRIGGER pessoal_lancamento_competencia BEFORE INSERT OR UPDATE ON public.pessoal_lancamento FOR EACH ROW EXECUTE FUNCTION pessoal_lancamento_competencia();

CREATE TRIGGER aud_prazo AFTER INSERT OR DELETE OR UPDATE ON public.prazo FOR EACH ROW EXECUTE FUNCTION anotar();

CREATE TRIGGER quadro_prazo AFTER INSERT OR UPDATE OF situacao, caso_id, descricao ON public.prazo FOR EACH ROW EXECUTE FUNCTION quadro_prazo();

CREATE TRIGGER tg_parceria_guarda_prazo BEFORE INSERT OR UPDATE ON public.prazo FOR EACH ROW EXECUTE FUNCTION parceria_guarda();

CREATE TRIGGER aud_prev_analise AFTER INSERT OR DELETE OR UPDATE ON public.prev_analise FOR EACH ROW EXECUTE FUNCTION anotar();

CREATE TRIGGER aud_processo AFTER INSERT OR DELETE OR UPDATE ON public.processo FOR EACH ROW EXECUTE FUNCTION anotar();

CREATE TRIGGER protocolo_cumprido_pelo_processo AFTER INSERT OR UPDATE OF caso_id ON public.processo FOR EACH ROW EXECUTE FUNCTION protocolo_cumprido_pelo_processo();

CREATE TRIGGER quadro_processo AFTER INSERT OR UPDATE OF fase, caso_id ON public.processo FOR EACH ROW EXECUTE FUNCTION quadro_processo();

CREATE TRIGGER tg_parceria_guarda_processo BEFORE INSERT OR UPDATE ON public.processo FOR EACH ROW EXECUTE FUNCTION parceria_guarda();

CREATE TRIGGER a_escritorio_pelo_caso BEFORE INSERT ON public.timesheet FOR EACH ROW EXECUTE FUNCTION escritorio_pelo_caso();

CREATE TRIGGER aud_timesheet AFTER INSERT OR DELETE OR UPDATE ON public.timesheet FOR EACH ROW EXECUTE FUNCTION anotar();

CREATE TRIGGER aud_usuario AFTER INSERT OR DELETE OR UPDATE ON public.usuario FOR EACH ROW EXECUTE FUNCTION anotar();


-- ============================================================ 10. BUCKETS DO STORAGE

insert into storage.buckets (id, name, public) values ('app', 'app', t) on conflict (id) do nothing;

insert into storage.buckets (id, name, public) values ('backup', 'backup', f) on conflict (id) do nothing;

insert into storage.buckets (id, name, public) values ('bancario', 'bancario', f) on conflict (id) do nothing;

insert into storage.buckets (id, name, public) values ('casa', 'casa', f) on conflict (id) do nothing;

insert into storage.buckets (id, name, public) values ('contratos', 'contratos', f) on conflict (id) do nothing;

insert into storage.buckets (id, name, public) values ('fichas', 'fichas', f) on conflict (id) do nothing;

insert into storage.buckets (id, name, public) values ('financeiro', 'financeiro', f) on conflict (id) do nothing;

insert into storage.buckets (id, name, public) values ('modelos', 'modelos', f) on conflict (id) do nothing;

insert into storage.buckets (id, name, public) values ('previdenciario', 'previdenciario', f) on conflict (id) do nothing;


-- ============================================================ 11. FUNÇÕES FECHADAS PARA A CHAVE PÚBLICA

revoke execute on function bot_leads_parados(integer,integer,integer) from public, anon, authenticated;

revoke execute on function bot_travar_conversa(uuid,text) from public, anon, authenticated;

revoke execute on function criar_prazo_protocolo(uuid,date) from public, anon, authenticated;

revoke execute on function nfse_reservar_numero(uuid,smallint) from public, anon, authenticated;

revoke execute on function quadro_arrumar(boolean) from public, anon, authenticated;

revoke execute on function quadro_coluna(uuid,text) from public, anon, authenticated;

revoke execute on function quadro_mover(uuid,text,text,text) from public, anon, authenticated;

revoke execute on function quadro_voltar(uuid,text,text) from public, anon, authenticated;


-- ============================================================ 12. TAREFAS AGENDADAS (pg_cron)
-- Só nome e horário. O comando de cada uma leva a chave dos robôs e não vem para cá: para
-- recriar, veja o arquivo numerado que a criou (procure pelo nome da tarefa em banco/).

-- aviso-prazos                        0 10 * * 1-5
-- backup-diario                       30 7 * * *
-- backup-semanal                      0 11 * * 0
-- dicionario-movimentos               30 6 * * *
-- planejamento-semanal                0 21 * * 0
-- redigir-informativo                 0 13 * * 1-5
-- robo-datajud                        */20 * * * *
-- robo-djen-manha                     0 12 * * 1-5
-- robo-djen-tarde                     0 18 * * 1-5
-- robo-previdencia-cjf                15 10 * * 1
-- robo-previdencia-cnj                10 10 * * 1
-- robo-previdencia-dou                5 10 * * 1
-- robo-previdencia-ibge               0 10 * * 1
-- triar-intimacao                     */30 * * * *
-- vigia-lead-parado                   */15 * * * *
