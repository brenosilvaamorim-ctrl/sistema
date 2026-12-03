-- 27_medicao_clique.sql
-- Liga o clique do anúncio ao que aconteceu depois dele.
--
-- O Google carimba cada clique com um `gclid`. O WhatsApp não carrega nada do
-- navegador, então o código precisa viajar dentro da mensagem: a landing guarda
-- o gclid aqui sob um apelido curto e põe só o apelido no texto pronto. Quando a
-- triagem termina ou a consulta é marcada, a conversão entra na fila e o Google
-- Ads busca sozinho o arquivo que a função publica.

-- ------------------------------------------------------------ clique
-- Escrito pela landing, sem login (a página não pode carregar segredo), e lido
-- só pela função, que entra com a chave de serviço. Linha pequena e descartável.
create table if not exists public.bot_clique (
  codigo text primary key,
  gclid text not null,
  pagina text,
  criado_em timestamptz not null default now()
);

comment on table public.bot_clique is
  'Clique de anúncio esperando a mensagem no WhatsApp. O apelido curto viaja no texto pronto do link.';

create index if not exists bot_clique_criado_idx on public.bot_clique(criado_em);

alter table public.bot_clique enable row level security;  -- sem policy: só a chave de serviço

-- ------------------------------------------------------------ conversa
alter table public.bot_conversa add column if not exists gclid text;

comment on column public.bot_conversa.gclid is
  'Clique do Google que trouxe esta pessoa, quando ela veio pelo anúncio.';

-- ------------------------------------------------------------ conversões
-- Fila do que o Google Ads vem buscar. Uma linha por conversa e etapa: o unique
-- impede que uma retriagem conte a mesma pessoa duas vezes.
create table if not exists public.bot_conversao (
  id uuid primary key default gen_random_uuid(),
  conversa_id uuid not null references public.bot_conversa(id) on delete cascade,
  gclid text not null,
  nome text not null,
  quando timestamptz not null default now(),
  unique (conversa_id, nome)
);

comment on table public.bot_conversao is
  'Conversões offline à espera do Google Ads. `nome` casa com a ação de conversão criada lá.';

create index if not exists bot_conversao_quando_idx on public.bot_conversao(quando);

alter table public.bot_conversao enable row level security;  -- sem policy: só a chave de serviço
