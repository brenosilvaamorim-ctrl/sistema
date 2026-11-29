-- 75_prazo_anotacao.sql — anotação e desfecho no prazo, e o prazo que nasce de outro
--
-- O prazo só sabia dizer o que vence e quando. Mas boa parte deles é uma decisão lida
-- (sentença, acórdão), e o que importa guardar é o que se decidiu: ganhamos, perdemos,
-- ganhamos em parte. Com a sentença favorável, o nosso prazo de recorrer deixa de importar e
-- o que passa a importar é o da outra parte — acompanhar se ela recorreu, para contrarrazoar.
-- Sem lugar para isso, a anotação ia para a cabeça de quem leu, e o acompanhamento, para
-- lugar nenhum.
--
-- anotacao        — texto livre de quem tratou o prazo (o que a decisão disse, o que fazer).
-- resultado       — o desfecho da decisão que gerou o prazo, quando ela for de mérito.
-- prazo_origem_id — no prazo de acompanhamento, o prazo da decisão que o originou: é o que
--                   permite, do acompanhamento, voltar à sentença e ao que foi anotado nela.
--
-- O acompanhamento nasce com fatal = false: perder o dia de olhar se a outra parte recorreu
-- não faz perder direito nenhum, e o painel não deve tratá-lo como prazo peremptório.
-- Pode rodar de novo: tudo é "if not exists".

alter table public.prazo add column if not exists anotacao text;
alter table public.prazo add column if not exists resultado text;
alter table public.prazo add column if not exists prazo_origem_id uuid
  references public.prazo(id) on delete set null;

do $$ begin
  alter table public.prazo add constraint prazo_resultado_check
    check (resultado in ('favoravel', 'parcial', 'desfavoravel'));
exception when duplicate_object then null; end $$;

select 'ok: prazo com anotacao, resultado e prazo_origem_id' as resultado;
