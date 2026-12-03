-- 89_datajud_tentativa.sql — o processo que o CNJ recusa não fica mais na frente da fila
--
-- Medido em 03/12/2026: o robo-datajud consultava de 0 a 2 processos por rodada, e o
-- processo mais desatualizado estava parado desde 23/11. Causa: a fila é ordenada por
-- `ultima_sync`, que só muda quando a consulta dá certo. O processo que o CNJ recusava
-- (HTTP 429, a busca deles sobrecarregada) continuava o mais velho e abria a rodada
-- seguinte, e a seguinte — 12 rodadas seguidas começando pelo mesmo número.
--
-- Esta coluna guarda a última TENTATIVA, deu certo ou não. O robô ordena por ela: quem
-- acabou de ser tentado vai para o fim, e a fila anda mesmo quando o CNJ recusa.
-- `ultima_sync` continua dizendo a verdade — a última consulta que de fato voltou.
--
-- Rodar no SQL Editor do Supabase ANTES de implantar o robo-datajud novo (ele ordena por
-- esta coluna; sem ela a consulta da fila falha). Pode rodar de novo.

alter table public.processo add column if not exists datajud_tentativa_em timestamptz;

comment on column public.processo.datajud_tentativa_em is
  'Última vez que o robo-datajud tentou consultar o processo, com ou sem sucesso. Ordena a fila.';

-- Conferência: a coluna existe e ainda está vazia.
select count(*) as monitorados, count(datajud_tentativa_em) as ja_tentados
  from public.processo where monitorar;
