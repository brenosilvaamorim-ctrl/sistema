-- 76_bancario_juros.sql — módulo Bancário: revisional de juros em empréstimo pessoal (e veículo)
--
-- A tese de juros em empréstimo pessoal a aposentado não sai do Extrato de Empréstimos do
-- INSS (o contrato fica fora da margem): sai do contrato que o cliente baixa no aplicativo do
-- banco. Esta migração guarda, em cada contrato, o que a triagem e a prova precisam:
--   - a data da contratação e o CET (a taxa já existia em banc_contrato);
--   - a média do Banco Central da modalidade no mês da contratação (série do SGS e valor),
--     para a régua de triagem: só vale ajuizar por juros com a taxa em 1,5 × a média ou mais,
--     e o pedido é a fixação na média exata;
--   - os marcadores de risco concreto (portabilidade do benefício, débito no dia do crédito,
--     débito em outras contas, prestamista, renovações em cadeia, hipervulnerabilidade), que
--     sustentam a tese mesmo que o Tema 1.378/STJ diga que a média sozinha não basta.
-- Com as taxas de todos os clientes no mesmo lugar, a tela monta o quadro "taxas por banco":
-- a prova de que o banco cobra a mesma taxa de todo mundo, qualquer que seja o perfil — o que
-- derruba a defesa de que o juro alto remunera o risco.
--
-- banc_media é cache das séries do SGS (dado público do Bacen, igual para qualquer escritório):
-- a função media-bacen busca no Bacen e grava aqui; a tela lê daqui antes de chamar a função.

alter table public.banc_contrato
  add column if not exists data_contrato date,
  add column if not exists cet_mensal    numeric(8,4),
  add column if not exists serie_bacen   int,
  add column if not exists media_bacen   numeric(8,4),
  add column if not exists media_mes     date,               -- primeiro dia do mês da média usada
  add column if not exists risco         text[] not null default '{}';

create table if not exists public.banc_media (
  serie       int  not null,
  mes         date not null,                                 -- primeiro dia do mês
  taxa        numeric(8,4) not null,                         -- % ao mês, como o SGS publica
  buscado_em  timestamptz not null default now(),
  primary key (serie, mes)
);

alter table public.banc_media enable row level security;
drop policy if exists banc_media_ler on public.banc_media;
create policy banc_media_ler on public.banc_media for select to authenticated using (true);
drop policy if exists banc_media_gravar on public.banc_media;
create policy banc_media_gravar on public.banc_media for insert to authenticated with check (true);
drop policy if exists banc_media_corrigir on public.banc_media;
create policy banc_media_corrigir on public.banc_media for update to authenticated using (true) with check (true);
