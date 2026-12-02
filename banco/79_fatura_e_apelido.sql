-- 79_fatura_e_apelido.sql — a fatura do cartão manda no mês, e a compra ganha nome de gente
--
-- Pedido do Breno em 02/12/2026: usar o cartão para tudo (pelos pontos) e controlar a casa pela
-- fatura, podendo dar nome às compras que vêm escritas do jeito do banco ("PG *XPTO 0193").
-- Por fora, só os boletos fixos.
--
-- 1. COMPETÊNCIA. Até aqui o mês de um lançamento era o mês da data da compra. Para quem paga
--    tudo no cartão isso mente: a compra de 28/11 sai da conta em janeiro, no vencimento da
--    fatura. A coluna nova `competencia` (sempre o dia 1º do mês) diz em que mês a despesa
--    conta. Para compra de fatura, é o mês do vencimento; para todo o resto, o mês da data,
--    como antes. O gatilho preenche sozinho quando a tela não manda, e recalcula se a data
--    de um lançamento avulso mudar. Compra de fatura não se mexe pela data: ela segue a
--    fatura, e quem a move é a tela, ao trocar o vencimento.
--
-- 2. APELIDO. `descricao` passa a ser o nome que a família lê; `descricao_original` guarda o
--    que veio escrito no arquivo do banco, intocado — é por ele que as regras reconhecem a
--    compra na fatura seguinte. `obs` é a nota livre ("presente da Maria").
--
-- 3. REGRA. `pessoal_regra` guarda "toda vez que a descrição do banco contiver X, chame de Y e
--    ponha na categoria Z". `padrao` vai normalizado pela tela (minúsculas, sem acento, sem o
--    "3/10" da parcela). Uma regra por trecho, por família.
--
-- 4. FATURA PAGA. `pessoal_extrato.paga_em` marca a fatura como paga.
--
-- Atenção: ao rodar, as compras de faturas já importadas MUDAM DE MÊS (passam para o mês do
-- vencimento). É o objetivo, mas o mês passado vai parecer diferente na tela.
--
-- Rodar no SQL Editor do Supabase ANTES de publicar o familia/index.html que usa estas
-- colunas. Pode rodar de novo sem estragar nada.

alter table public.pessoal_lancamento add column if not exists competencia date;
alter table public.pessoal_lancamento add column if not exists descricao_original text;
alter table public.pessoal_lancamento add column if not exists obs text;
alter table public.pessoal_extrato    add column if not exists paga_em date;

-- O que veio de arquivo guarda a descrição do banco como original.
update public.pessoal_lancamento
   set descricao_original = descricao
 where descricao_original is null and extrato_id is not null;

-- Compras de fatura: o mês do vencimento; sem vencimento, uns dez dias depois do fechamento
-- (a mesma conta que o painel de parcelas já faz).
update public.pessoal_lancamento l
   set competencia = date_trunc('month', coalesce(
         x.vencimento,
         x.periodo_fim + 10,
         (select max(l2.data) from public.pessoal_lancamento l2 where l2.extrato_id = x.id) + 10
       ))::date
  from public.pessoal_extrato x
 where l.extrato_id = x.id and x.tipo = 'fatura' and l.competencia is null;

-- Todo o resto: o mês da data, como sempre foi.
update public.pessoal_lancamento
   set competencia = date_trunc('month', data)::date
 where competencia is null;

create or replace function public.pessoal_lancamento_competencia() returns trigger
language plpgsql set search_path = public as $$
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
end $$;

drop trigger if exists pessoal_lancamento_competencia on public.pessoal_lancamento;
create trigger pessoal_lancamento_competencia
  before insert or update on public.pessoal_lancamento
  for each row execute function public.pessoal_lancamento_competencia();

alter table public.pessoal_lancamento alter column competencia set not null;
create index if not exists pessoal_lancamento_comp_idx
  on public.pessoal_lancamento (familia_id, competencia);

-- ------------------------------------------------------------------ regras de nome
create table if not exists public.pessoal_regra (
  id            uuid primary key default gen_random_uuid(),
  familia_id    uuid not null default public.minha_familia() references public.familia(id) on delete cascade,
  dono_id       uuid default auth.uid(),
  padrao        text not null,
  apelido       text,
  categoria_id  uuid references public.pessoal_categoria(id) on delete set null,
  criado_em     timestamptz not null default now()
);
create unique index if not exists pessoal_regra_padrao_idx on public.pessoal_regra (familia_id, padrao);

alter table public.pessoal_regra enable row level security;
drop policy if exists pessoal_regra_familia on public.pessoal_regra;
create policy pessoal_regra_familia on public.pessoal_regra for all to authenticated
  using (familia_id = (select public.minha_familia()))
  with check (familia_id = (select public.minha_familia()));

select 'ok: competência, apelido e regras' as resultado,
       (select count(*) from public.pessoal_lancamento l join public.pessoal_extrato x on x.id = l.extrato_id
         where x.tipo = 'fatura') as compras_de_fatura,
       (select count(*) from public.pessoal_lancamento l join public.pessoal_extrato x on x.id = l.extrato_id
         where x.tipo = 'fatura' and l.tipo = 'entrada') as creditos_de_fatura_lancados_como_entrada;
