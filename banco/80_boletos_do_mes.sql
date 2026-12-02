-- 80_boletos_do_mes.sql — conta fixa paga por fora é uma coisa; assinatura no cartão é outra
--
-- Pedido do Breno em 02/12/2026: tudo no cartão, e por fora só os boletos fixos (plano de saúde,
-- energia, internet). As "despesas fixas" do sistema misturavam as duas coisas: Spotify, HBO e
-- iCloud estavam cadastrados como recorrentes iguais ao plano de saúde. Isso dava dois defeitos.
-- (a) A assinatura contava duas vezes: uma como "fixa ainda não paga" e outra quando a fatura
--     do cartão era lançada.
-- (b) Na conferência da fatura, qualquer compra de valor parecido (um Uber de R$ 23,50 contra o
--     Spotify de R$ 23,90) era acusada de "o painel já conta isto sozinho".
--
-- 1. `pessoal_recorrente.forma`: 'boleto' (paga por fora: boleto, débito automático, Pix) ou
--    'cartao' (vem na fatura). Só o boleto entra como pendente no mês; a assinatura no cartão
--    passa a ser só a lista do que se espera ver na fatura. O padrão é 'boleto', que é como
--    todas funcionavam até hoje; a troca é feita na tela, uma a uma.
-- 2. `pessoal_recorrente.valor_variavel`: energia e água mudam todo mês. Nelas o valor
--    esperado passa a ser o do último pagamento, e o "paguei" pede o valor da conta.
-- 3. `pessoal_lancamento.recorrente_id`: o pagamento fica ligado à conta fixa. Até aqui a
--    ligação era pelo texto da descrição, e editar a descrição desfazia o pagamento.
--
-- Rodar no SQL Editor do Supabase ANTES de publicar o familia/index.html que usa estas
-- colunas. Pode rodar de novo sem estragar nada.

alter table public.pessoal_recorrente add column if not exists forma text not null default 'boleto';
alter table public.pessoal_recorrente add column if not exists valor_variavel boolean not null default false;
alter table public.pessoal_recorrente drop constraint if exists pessoal_recorrente_forma_check;
alter table public.pessoal_recorrente add constraint pessoal_recorrente_forma_check
  check (forma in ('boleto','cartao'));

alter table public.pessoal_lancamento add column if not exists recorrente_id uuid
  references public.pessoal_recorrente(id) on delete set null;
create index if not exists pessoal_lancamento_rec_idx
  on public.pessoal_lancamento (recorrente_id) where recorrente_id is not null;

-- Os pagamentos já registrados ganham o vínculo pela descrição, que era como a tela os achava.
-- Se houver duas recorrentes com o mesmo nome (a HBO tem uma antiga, desativada), vale a ativa.
update public.pessoal_lancamento l
   set recorrente_id = r.id
  from (select distinct on (familia_id, descricao) id, familia_id, descricao
          from public.pessoal_recorrente
         order by familia_id, descricao, ativo desc, inicio desc) r
 where l.origem = 'recorrente' and l.recorrente_id is null
   and l.familia_id = r.familia_id and l.descricao = r.descricao;

select 'ok: forma, valor variável e vínculo do pagamento' as resultado,
       (select count(*) from public.pessoal_lancamento where origem = 'recorrente') as pagamentos_registrados,
       (select count(*) from public.pessoal_lancamento where origem = 'recorrente' and recorrente_id is not null) as ligados;
