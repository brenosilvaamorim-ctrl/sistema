-- 82_pontos_do_cartao.sql — os pontos que o cartão rende
--
-- Pedido do Breno em 02/12/2026: usar o cartão para tudo é, em parte, para ganhar pontos. Até
-- aqui o sistema não sabia nada disso. Cada linha de `pessoal_pontos` é um programa (Livelo,
-- Esfera, Smiles, o do próprio banco) ligado a um cartão — pelo mesmo rótulo "banco · conta"
-- que as faturas lidas trazem — ou a todas as faturas, quando `cartao` fica vazio.
--
-- A tela ESTIMA os pontos de cada fatura (compras menos estornos, sem IOF, anuidade, juros e
-- tarifas, que em regra não pontuam) com a regra daqui: tantos pontos por dólar, à cotação
-- informada, ou por real. É estimativa e a tela diz isso. O número oficial é o `saldo` que
-- alguém conferiu no site do programa, com a data em `saldo_em`.
--
-- Rodar no SQL Editor do Supabase ANTES de publicar o familia/index.html que usa esta tabela.
-- Pode rodar de novo sem estragar nada.

create table if not exists public.pessoal_pontos (
  id              uuid primary key default gen_random_uuid(),
  familia_id      uuid not null default public.minha_familia() references public.familia(id) on delete cascade,
  nome            text not null,
  cartao          text,
  unidade         text not null default 'dolar' check (unidade in ('dolar','real')),
  pts_por_unidade numeric(8,3) not null default 1,
  dolar           numeric(8,4) not null default 5.50,
  valor_milheiro  numeric(10,2),
  validade_meses  integer,
  saldo           numeric(14,0),
  saldo_em        date,
  ativo           boolean not null default true,
  criado_em       timestamptz not null default now()
);

alter table public.pessoal_pontos enable row level security;
drop policy if exists pessoal_pontos_familia on public.pessoal_pontos;
create policy pessoal_pontos_familia on public.pessoal_pontos for all to authenticated
  using (familia_id = (select public.minha_familia()))
  with check (familia_id = (select public.minha_familia()));

select 'ok: programas de pontos' as resultado;
