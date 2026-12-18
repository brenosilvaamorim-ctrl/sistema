-- 92_google_agenda_automatico.sql — a agenda vai sozinha para o Google, a cada 15 minutos
--
-- O Breno perguntou em 18/12/2026 por que a agenda do sistema não ia sozinha para o Google
-- Agenda. Conferido no banco: a conta do Google estava conectada e sem erro, mas a última
-- troca era de 24/08/2026, o dia em que foi conectada. A função `google-sync` só rodava
-- quando alguém apertava "Sincronizar agora" em Configurações: nunca houve tarefa agendada
-- para ela, e ela nem aceitava a chave dos robôs com que o agendador chama as outras. O que
-- chegou ao Google depois disso foram os eventos com sala do Meet, que a `consulta-meet`
-- manda direto — e isso dava a impressão de que a ligação funcionava.
--
-- A função passou a aceitar a chave dos robôs (funcoes/google-sync.ts). Aqui ela ganha a
-- tarefa: a cada 15 minutos, prazos, audiências, tarefas e prescrições vão para o Google, o
-- que levou baixa sai de lá, e o que foi criado no Google entra aqui como reunião. Erro de uma
-- rodada fica em google_conta.ultimo_erro e aparece em Configurações.
--
-- O comando é copiado da tarefa do `aviso-prazos`, que já manda a chave no cabeçalho, trocando
-- só o nome da função — o mesmo jeito do banco/62. A chave continua sem aparecer em lugar nenhum.
--
-- Implantar a função nova ANTES de rodar isto: a versão antiga recusa a chave e cada rodada
-- falharia calada. Pode rodar de novo sem estragar nada.

do $$
declare cmd text;
begin
  select command into cmd
    from cron.job
   where command like '%functions/v1/aviso-prazos%'
   order by jobid
   limit 1;
  if cmd is null then
    raise exception 'não achei a tarefa do aviso-prazos para copiar o comando';
  end if;
  if cmd not like '%x-chave-robo%' then
    raise exception 'a tarefa do aviso-prazos não manda a chave no cabeçalho; rode o 49 antes';
  end if;
  cmd := replace(cmd, 'functions/v1/aviso-prazos', 'functions/v1/google-sync');
  perform cron.schedule('google-sync', '*/15 * * * *', cmd);
  raise notice 'tarefa google-sync agendada: a cada 15 minutos';
end $$;

-- Conferência: deve sair uma linha, ativa e com a chave no cabeçalho.
select jobname, schedule, active,
       command like '%x-chave-robo%' as manda_a_chave
  from cron.job
 where jobname = 'google-sync';
