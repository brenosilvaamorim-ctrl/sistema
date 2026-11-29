-- 78_listas_na_parceria.sql — a parceria lê as listas de documentos e os tipos de caso
--
-- Pedido do Breno em 29/11/2026: as listas de documentos por área e por tipo de caso (tela
-- Documentos, tabela checklist_modelo) também na porta da parceria. Lá, o "Pedir documentos"
-- da Captação só sabia o bloco "Documentos" da ficha trabalhista, e o caso só aceitava pedir
-- documento um a um.
--
-- A Paula não tem linha em `usuario`, então as regras que já existem nessas duas tabelas
-- (escritorio_id = meu_escritorio()) a negam. Abre-se só a LEITURA, do mesmo jeito que o
-- banco/44 abriu as áreas e as colunas do quadro: são modelos de texto ("RG e CPF", "Carteira
-- de trabalho"…) e nomes de tipo, sem dado de cliente nenhum. Escrever continua sendo só do
-- escritório: a lista é uma só para as duas portas, e quem a mantém é o Breno.
--
-- A chamada vai embrulhada em (select …), como o banco/74 ensinou: assim o Postgres calcula
-- minha_parceria() uma vez por consulta, não uma por linha.
--
-- Rodar no SQL Editor do Supabase. Pode rodar de novo sem estragar nada.

drop policy if exists checklist_parceria on public.checklist_modelo;
create policy checklist_parceria on public.checklist_modelo for select to public
  using ((select minha_parceria()) is not null
     and escritorio_id in (select escritorio_id from public.parceria where id = (select minha_parceria())));

drop policy if exists tipo_caso_parceria on public.tipo_caso;
create policy tipo_caso_parceria on public.tipo_caso for select to public
  using ((select minha_parceria()) is not null
     and escritorio_id in (select escritorio_id from public.parceria where id = (select minha_parceria())));

select 'ok: a parceria lê checklist_modelo e tipo_caso' as resultado;
