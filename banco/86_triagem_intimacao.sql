-- 86_triagem_intimacao.sql — a IA lê cada intimação e diz se exige ato nosso
--
-- Medido em 03/12/2026 com o login do escritório: 226 intimações não lidas e 33 prazos
-- sugeridos, 26 deles já vencidos sem ninguém conferir. O robô do DJEN cria prazo sempre que
-- acha "N dias" no texto, então entram também os prazos da OUTRA parte ("intime-se a parte
-- executada para se manifestar em 5 dias") e as notificações de rotina. A fila virou ruído, e
-- é no ruído que um prazo de verdade se perde.
--
-- A função `triar-intimacao` lê cada intimação com o Sonnet 5.5 e grava aqui:
--   triagem            exige_ato | prazo_outra_parte | so_ciencia | duplicada | indefinida
--   triagem_resumo     uma linha dizendo o que a publicação pede
--   triagem_parte      de quem é a vez de agir (nossa / outra / ambas / juizo / ninguem)
--   triagem_dias       prazo em dias que a IA leu, quando há prazo para a nossa parte
--   triagem_providencia o que fazer, em poucas palavras
--   triagem_trecho     a frase do texto em que ela se apoiou
--
-- Decisão do Breno (03/12/2026): a IA SÓ ROTULA E SUGERE. Não cria prazo, não cancela prazo e
-- não dá baixa em nada. "Só ciência" e "prazo da outra parte" ficam na lista com o rótulo, e ele
-- dá baixa — uma a uma ou todas de uma vez. Prazo sugerido cuja intimação a IA leu como da outra
-- parte ganha na tela a marca "provável descarte", e ele confirma.
--
-- Rodar no SQL Editor do Supabase ANTES de publicar a função e a tela. Pode rodar de novo.

alter table public.intimacao
  add column if not exists triagem             text,
  add column if not exists triagem_resumo      text,
  add column if not exists triagem_parte       text,
  add column if not exists triagem_dias        integer,
  add column if not exists triagem_providencia text,
  add column if not exists triagem_trecho      text,
  add column if not exists triagem_em          timestamptz,
  add column if not exists triagem_modelo      text,
  add column if not exists triagem_erro        text;

alter table public.intimacao drop constraint if exists intimacao_triagem_valida;
alter table public.intimacao add constraint intimacao_triagem_valida
  check (triagem is null or triagem in ('exige_ato','prazo_outra_parte','so_ciencia','duplicada','indefinida'));

-- A função busca "o que ainda não foi triado", do mais novo para o mais velho.
create index if not exists intimacao_sem_triagem_idx
  on public.intimacao (escritorio_id, data_disponibilizacao desc) where triagem is null;

-- O agendamento: a cada 30 minutos, com a chave dos robôs no cabeçalho, copiando o comando
-- do aviso-prazos (como o banco/62 fez com o plano da semana). Quando não há nada para triar,
-- a função só consulta o banco e volta — não chama a IA.
do $$
declare cmd text;
begin
  select command into cmd from cron.job
   where command like '%functions/v1/aviso-prazos%' order by jobid limit 1;
  if cmd is null then raise exception 'não achei a tarefa do aviso-prazos para copiar o comando'; end if;
  if cmd not like '%x-chave-robo%' then
    raise exception 'a tarefa do aviso-prazos não manda a chave no cabeçalho; rode o 49 antes';
  end if;
  cmd := replace(cmd, 'functions/v1/aviso-prazos', 'functions/v1/triar-intimacao');
  perform cron.unschedule(jobid) from cron.job where jobname = 'triar-intimacao';
  perform cron.schedule('triar-intimacao', '*/30 * * * *', cmd);
end $$;

-- Conferência: as colunas novas e a tarefa, com a chave no cabeçalho.
select (select count(*) from information_schema.columns
         where table_name = 'intimacao' and column_name like 'triagem%') as colunas_triagem,
       (select count(*) from public.intimacao where triagem is null) as a_triar,
       (select command like '%x-chave-robo%' from cron.job where jobname = 'triar-intimacao') as tarefa_com_chave;
