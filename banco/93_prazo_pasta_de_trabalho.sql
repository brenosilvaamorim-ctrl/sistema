-- 93 · A pasta de trabalho de cada prazo, no Google Drive
--
-- Por quê (18/12/2026): o Breno juntou tudo o que é de prazo no Proust, a tarefa agendada que
-- roda no Mac. Toda segunda o Proust entra nos PJe com o certificado do Breno, baixa os autos
-- completos de cada prazo em aberto e monta uma pasta em "Escritório/Prazos em aberto" com os
-- autos, o roteiro e a primeira minuta. Quando o prazo recebe baixa, a pasta é apagada para não
-- ocupar o Drive, e o comprovante de protocolo vai para a pasta do cliente.
--
-- O sistema precisa saber qual pasta é de qual prazo, para não montar duas vezes a mesma e para
-- apagar a certa depois da baixa. Por isso:
--   pasta_drive       caminho da pasta a partir de "Meu Drive" (ex.: "Escritório/Prazos em
--                     aberto/2026-12-22 · Fulano · Embargos de declaração")
--   pasta_apagada_em  quando o Proust apagou a pasta, depois da baixa; nulo enquanto ela existe.
--
-- Quem grava: o Proust, pelo login do escritório aberto no Chrome (as regras de acesso de
-- sempre valem). A tela não muda: o caminho também vai escrito na anotação do prazo.

alter table public.prazo add column if not exists pasta_drive text;
alter table public.prazo add column if not exists pasta_apagada_em timestamptz;

comment on column public.prazo.pasta_drive is
  'Pasta de trabalho do prazo no Google Drive, caminho a partir de "Meu Drive". Montada pelo Proust (banco/93).';
comment on column public.prazo.pasta_apagada_em is
  'Quando o Proust apagou a pasta de trabalho, depois da baixa do prazo (banco/93).';

-- Conferência: as duas colunas devem aparecer.
select column_name, data_type
  from information_schema.columns
 where table_schema = 'public' and table_name = 'prazo'
   and column_name in ('pasta_drive', 'pasta_apagada_em');
