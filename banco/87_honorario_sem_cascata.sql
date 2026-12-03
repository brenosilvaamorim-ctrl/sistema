-- 87_honorario_sem_cascata.sql — apagar um caso não apaga mais o contrato de honorários dele
--
-- Varredura de 03/12/2026. `honorario.caso_id` apontava para o caso com ON DELETE CASCADE (e
-- por duas chaves: a do retrato, `honorario_caso_id_fkey`, e a do banco/40, `honorario_caso_fk`).
-- A tela não apaga caso, mas um `delete` no SQL Editor, numa limpeza ou numa importação
-- refeita, levava junto o contrato — valor, percentuais, parcelas — sem aviso nenhum. O
-- lançamento no Financeiro sobrevive (lancamento.caso_id é SET NULL); o contrato que explica
-- aquele dinheiro, não.
--
-- Agora fica uma chave só, sem cascata: apagar um caso que tem contrato dá erro, e quem
-- apaga decide antes o que fazer com o contrato.
--
-- Rodar no SQL Editor do Supabase. Pode rodar de novo. Não depende de mudança na tela.

alter table public.honorario drop constraint if exists honorario_caso_id_fkey;
alter table public.honorario drop constraint if exists honorario_caso_fk;
alter table public.honorario add constraint honorario_caso_fk
  foreign key (caso_id) references public.caso(id) on delete restrict;

-- Conferência: deve sair uma linha só, com confdeltype = 'r' (restrict).
select conname, confdeltype from pg_constraint
 where conrelid = 'public.honorario'::regclass and contype = 'f'
   and confrelid = 'public.caso'::regclass;
