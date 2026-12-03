-- 81_revisar_e_quem_gastou.sql — compra a revisar e de quem é cada compra
--
-- Pedido do Breno em 02/12/2026 (item 6 do controle pela fatura).
--
-- 1. DE QUEM É. `pessoal_lancamento.pessoa_id` aponta para quem da família fez a compra;
--    vazio é "da casa". Na fatura com cartão adicional, cada bloco vem sob o final de um
--    cartão: `cartao_final` guarda esse final (ou o nome do portador, quando o CSV traz o
--    nome em vez do número) e `pessoal_cartao` diz de quem é cada cartão. Assim, uma vez
--    dito que o final 1234 é da Amanda, as compras dele entram com ela nas faturas seguintes.
--
-- 2. A REVISAR. `revisado` marca a compra que alguém já olhou e achou certa como está. A
--    lista "a revisar" é o que ainda não foi marcado e está sem categoria ou com o nome do
--    jeito do banco. Dar nome e categoria tira a compra da lista sem precisar marcar nada.
--    Ficam de fora o que já tem dono por construção: guardado em meta, gasto de projeto,
--    parcela de financiamento e pagamento de conta fixa.
--
-- Rodar no SQL Editor do Supabase ANTES de publicar o familia/index.html que usa estas
-- colunas. Pode rodar de novo sem estragar nada.

alter table public.pessoal_lancamento add column if not exists pessoa_id uuid
  references public.familia_membro(id) on delete set null;
alter table public.pessoal_lancamento add column if not exists cartao_final text;
alter table public.pessoal_lancamento add column if not exists revisado boolean not null default false;

create table if not exists public.pessoal_cartao (
  id          uuid primary key default gen_random_uuid(),
  familia_id  uuid not null default public.minha_familia() references public.familia(id) on delete cascade,
  final       text not null,
  pessoa_id   uuid references public.familia_membro(id) on delete set null,
  criado_em   timestamptz not null default now()
);
create unique index if not exists pessoal_cartao_final_idx on public.pessoal_cartao (familia_id, final);

alter table public.pessoal_cartao enable row level security;
drop policy if exists pessoal_cartao_familia on public.pessoal_cartao;
create policy pessoal_cartao_familia on public.pessoal_cartao for all to authenticated
  using (familia_id = (select public.minha_familia()))
  with check (familia_id = (select public.minha_familia()));

select 'ok: pessoa da compra, cartões e revisado' as resultado,
       (select count(*) from public.pessoal_lancamento
         where not revisado and tipo = 'saida'
           and meta_id is null and projeto_id is null and financiamento_id is null and recorrente_id is null
           and (categoria_id is null or descricao = descricao_original)) as compras_a_revisar_hoje;
