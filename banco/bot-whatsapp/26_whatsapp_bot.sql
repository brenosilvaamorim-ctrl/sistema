-- 26_whatsapp_bot.sql
-- A assistente do WhatsApp faz a triagem inicial dos leads (por ora, PAD e sindicância)
-- e, fora do expediente, marca a consulta sozinha. Ela grava no que o sistema já tem:
-- o lead vai para a Captação, as respostas para uma ficha e a consulta para a Agenda.
-- Esta migração só acrescenta o que faltava: onde guardar a conversa, o registro de
-- cada mensagem e o modelo de ficha da triagem de PAD.

-- ------------------------------------------------------------ conversa
-- Uma linha por número de WhatsApp. `mensagens` é o histórico no formato da API do
-- Claude (é reenviado a cada turno); `estado` diz se a assistente ainda responde.
create table if not exists public.bot_conversa (
  id uuid primary key default gen_random_uuid(),
  escritorio_id uuid not null references public.escritorio(id) on delete cascade,
  telefone text not null,
  wa_nome text,
  lead_id uuid references public.lead(id) on delete set null,
  ficha_id uuid references public.ficha(id) on delete set null,
  mensagens jsonb not null default '[]'::jsonb,
  estado text not null default 'ativa'
    check (estado in ('ativa', 'humano', 'encerrada')),
  urgencia text not null default 'normal'
    check (urgencia in ('normal', 'alta', 'urgente')),
  urgencia_avisada_em timestamptz,
  triagem_concluida_em timestamptz,
  origem text,
  referral jsonb,
  pausada_ate timestamptz,
  processando_ate timestamptz,
  trava text,
  ultima_msg_em timestamptz not null default now(),
  criado_em timestamptz not null default now(),
  atualizado_em timestamptz not null default now(),
  unique (escritorio_id, telefone)
);

comment on table public.bot_conversa is
  'Conversa da assistente do WhatsApp com um número. estado=humano: o Dr. Breno assumiu e a assistente fica em silêncio.';
comment on column public.bot_conversa.pausada_ate is
  'Quando o escritório responde pelo app do WhatsApp Business, a assistente se cala até esta hora.';
comment on column public.bot_conversa.processando_ate is
  'Trava curta para duas mensagens seguidas do mesmo número não serem respondidas em paralelo.';

create index if not exists bot_conversa_lead_idx on public.bot_conversa(lead_id);

-- ------------------------------------------------------------ mensagem
-- Registro bruto de tudo o que entrou e saiu. `wamid` único impede responder duas
-- vezes quando a Meta reenvia o mesmo aviso.
create table if not exists public.bot_mensagem (
  id uuid primary key default gen_random_uuid(),
  conversa_id uuid not null references public.bot_conversa(id) on delete cascade,
  wamid text unique,
  direcao text not null check (direcao in ('entrada', 'saida')),
  tipo text not null default 'text',
  texto text,
  midia_path text,
  processada boolean not null default false,
  criado_em timestamptz not null default now()
);

comment on column public.bot_mensagem.processada is
  'Mensagem de entrada já entregue à assistente. As não processadas são respondidas juntas no próximo turno.';

create index if not exists bot_mensagem_conversa_idx
  on public.bot_mensagem(conversa_id, criado_em);

-- ------------------------------------------------------------ trava
-- Pega a vez de responder a uma conversa. A trava vale 5 minutos e é renovada a cada
-- volta do turno; se a função cair no meio, ela expira sozinha. `p_trava` identifica
-- quem está com a vez, para ninguém soltar a trava de outro.
create or replace function public.bot_travar_conversa(p_conversa uuid, p_trava text)
returns boolean language sql as $$
  with t as (
    update public.bot_conversa
       set processando_ate = now() + interval '5 minutes', trava = p_trava
     where id = p_conversa
       and (processando_ate is null or processando_ate < now())
    returning 1)
  select exists (select 1 from t);
$$;
revoke execute on function public.bot_travar_conversa(uuid, text) from public, anon, authenticated;
grant execute on function public.bot_travar_conversa(uuid, text) to service_role;

-- ------------------------------------------------------------ acesso
-- A função do bot usa a chave de serviço (não passa pelo RLS). Estas regras são para
-- a tela do sistema poder mostrar as conversas a quem é do escritório.
alter table public.bot_conversa enable row level security;
alter table public.bot_mensagem enable row level security;

drop policy if exists bot_conversa_membro on public.bot_conversa;
create policy bot_conversa_membro on public.bot_conversa
  for all using (escritorio_id = meu_escritorio());

drop policy if exists bot_mensagem_membro on public.bot_mensagem;
create policy bot_mensagem_membro on public.bot_mensagem
  for all using (exists (
    select 1 from public.bot_conversa c
    where c.id = bot_mensagem.conversa_id and c.escritorio_id = meu_escritorio()));

-- ------------------------------------------------------------ ficha da triagem
-- Mesmo formato dos modelos da tela de fichas ({s: seção, c: campos}), para a ficha
-- preenchida pela assistente abrir e poder ser corrigida à mão como qualquer outra.
insert into public.ficha_modelo (escritorio_id, nome, area, ordem, estrutura)
select e.id, 'Triagem WhatsApp — PAD e sindicância', 'Servidor público', 20, $json$
[
 {"s":"Triagem feita pela assistente do WhatsApp","c":[
  {"k":"z_nota","r":"Preenchida automaticamente a partir da conversa. Confira as datas antes de concluir qualquer coisa: o cliente pode ter informado de memória.","t":"info"},
  {"k":"urgencia","r":"Classificação de urgência (calculada pelo sistema)","t":"esc","op":["normal","alta","urgente"]},
  {"k":"urgencia_motivo","r":"Por que","t":"long"},
  {"k":"alertas_internos","r":"Indicativos para conferir (prescrição, decadência do MS, prazo de recurso)","t":"long"}]},
 {"s":"1. Quem é","c":[
  {"k":"nome","r":"Nome","t":"txt"},
  {"k":"fone","r":"WhatsApp","t":"txt"},
  {"k":"cidade","r":"Cidade","t":"txt"},
  {"k":"uf","r":"UF","t":"txt"},
  {"k":"consentimento","r":"Consentiu com o uso dos dados (LGPD)?","t":"sn"},
  {"k":"area_triagem","r":"Área","t":"esc","op":["PAD/sindicância","Outra área"]},
  {"k":"papel","r":"Quem está falando","t":"esc","op":["Servidor acusado/investigado","Familiar do servidor","Membro de comissão / chefia / denunciante","Outro"]}]},
 {"s":"2. Vínculo","c":[
  {"k":"ente","r":"Ente","t":"esc","op":["Federal","Estadual","Municipal","Militar estadual (PM/BM)","Empresa pública / economia mista","Outro"]},
  {"k":"orgao","r":"Órgão / estado / município","t":"txt"},
  {"k":"cargo","r":"Cargo","t":"txt"},
  {"k":"estavel","r":"Situação funcional","t":"esc","op":["Estável","Estágio probatório","Não sabe"]}]},
 {"s":"3. Procedimento","c":[
  {"k":"fase","r":"Fase","t":"esc","op":["Ainda não há processo","Sindicância","PAD instaurado, sem citação","Citado/indiciado — prazo de defesa correndo","Interrogatório ou audiência marcados","Relatório final / aguardando julgamento","Já punido","Afastado preventivamente"]},
  {"k":"penalidade","r":"Penalidade aplicada (se houver)","t":"esc","op":["Advertência","Suspensão","Demissão","Cassação de aposentadoria","Destituição de cargo em comissão","Exclusão / perda do posto","Outra"]},
  {"k":"acusacao","r":"Do que é acusado (relato do cliente)","t":"long"},
  {"k":"tem_advogado","r":"Já tem advogado no caso?","t":"sn"},
  {"k":"documentos","r":"Documentos que diz ter / enviou","t":"long"}]},
 {"s":"4. Datas","c":[
  {"k":"data_fato","r":"Data do fato","t":"data"},
  {"k":"data_ciencia","r":"Quando a administração soube","t":"data"},
  {"k":"data_portaria","r":"Portaria de instauração","t":"data"},
  {"k":"data_citacao","r":"Citação / indiciação","t":"data"},
  {"k":"prazo_defesa_fim","r":"Fim do prazo de defesa (se informado)","t":"data"},
  {"k":"data_audiencia","r":"Interrogatório / audiência","t":"data"},
  {"k":"data_punicao","r":"Publicação da punição","t":"data"},
  {"k":"data_afastamento","r":"Início do afastamento preventivo","t":"data"},
  {"k":"datas_aproximadas","r":"Alguma data foi dada de forma aproximada?","t":"long"}]},
 {"s":"5. Encaminhamento","c":[
  {"k":"formato","r":"Formato preferido","t":"esc","op":["Presencial","Online"]},
  {"k":"encaminhamento","r":"O que a assistente fez","t":"esc","op":["Agendou automaticamente","Só triagem — aguardando o Dr. Breno","Urgente — Dr. Breno avisado","Encaminhado a atendimento humano","Outra área / fora do perfil"]},
  {"k":"resumo","r":"Resumo da assistente","t":"long"}]}
]
$json$::jsonb
from public.escritorio e
where not exists (
  select 1 from public.ficha_modelo m
  where m.escritorio_id = e.id and m.nome = 'Triagem WhatsApp — PAD e sindicância');

-- ------------------------------------------------------------ origens da captação
-- Para o lead já nascer com a origem certa na Captação.
insert into public.origem_captacao (escritorio_id, nome, tipo)
select e.id, o.nome, 'anuncio'
from public.escritorio e
cross join (values ('Instagram (anúncio)'), ('Google Ads'), ('WhatsApp direto')) as o(nome)
where not exists (
  select 1 from public.origem_captacao c
  where c.escritorio_id = e.id and c.nome = o.nome);
