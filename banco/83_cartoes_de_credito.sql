-- 83_cartoes_de_credito.sql — cada cartão com seu espaço, e a fatura prévia
--
-- Pedido do Breno em 02/12/2026: ver as despesas por cartão (o Black do Itaú, o Nubank), com o
-- nome de quem é cada um, e um lembrete nas datas certas para mandar a fatura — a prévia,
-- com a fatura ainda aberta, e a definitiva, depois do fechamento.
--
-- 1. `pessoal_cartao_credito`: o cartão como conta (uma fatura por mês), com o titular e os
--    dias de fechamento e de vencimento. É desses dias que a tela tira as datas dos lembretes
--    e o vencimento da fatura que chega sem ele (OFX e CSV). Não confundir com
--    `pessoal_cartao` (banco/81), que é o plástico: o final de 4 dígitos de cada pessoa,
--    titular ou adicional, dentro de uma mesma fatura.
-- 2. `pessoal_extrato.cartao_id` diz de qual cartão é a fatura; `previa` marca a fatura
--    ainda aberta. A definitiva do mesmo cartão e mês aproveita os lançamentos da prévia, com
--    os nomes e categorias já dados, e acrescenta só o que faltava.
-- 3. `pessoal_pontos.cartao_id` liga o programa de pontos ao cartão; o rótulo de texto do
--    banco/82 continua valendo para quem já cadastrou assim.
--
-- Rodar no SQL Editor do Supabase ANTES de publicar o familia/index.html que usa estas
-- colunas. Pode rodar de novo sem estragar nada.

create table if not exists public.pessoal_cartao_credito (
  id              uuid primary key default gen_random_uuid(),
  familia_id      uuid not null default public.minha_familia() references public.familia(id) on delete cascade,
  nome            text not null,
  titular_id      uuid references public.familia_membro(id) on delete set null,
  dia_fechamento  integer check (dia_fechamento between 1 and 31),
  dia_vencimento  integer check (dia_vencimento between 1 and 31),
  ativo           boolean not null default true,
  criado_em       timestamptz not null default now()
);

alter table public.pessoal_cartao_credito enable row level security;
drop policy if exists pessoal_cartao_credito_familia on public.pessoal_cartao_credito;
create policy pessoal_cartao_credito_familia on public.pessoal_cartao_credito for all to authenticated
  using (familia_id = (select public.minha_familia()))
  with check (familia_id = (select public.minha_familia()));

alter table public.pessoal_extrato add column if not exists cartao_id uuid
  references public.pessoal_cartao_credito(id) on delete set null;
alter table public.pessoal_extrato add column if not exists previa boolean not null default false;
alter table public.pessoal_pontos add column if not exists cartao_id uuid
  references public.pessoal_cartao_credito(id) on delete set null;

select 'ok: cartões de crédito, prévia e vínculos' as resultado;
