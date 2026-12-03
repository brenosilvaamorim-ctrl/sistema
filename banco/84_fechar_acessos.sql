-- 84_fechar_acessos.sql — fechar portas que ficaram abertas para "qualquer um logado"
--
-- Varredura de 03/12/2026. Desde a família (banco/26) e a parceria (banco/44), "estar
-- logado" deixou de querer dizer "ser da equipe": a Paula e quem entra pela porta da família
-- também têm sessão. Algumas regras antigas ainda confiavam só no login. Esta migração as
-- amarra a quem é do escritório:
--
-- 1. Backups (bucket 'backup'). O backup-diario grava ali o banco inteiro — clientes com CPF,
--    endereço e conta bancária. As regras só conferiam o bucket, então qualquer login listava,
--    baixava e apagava. Agora só o titular. A tela (Configurações → cópia) já é do titular.
-- 2. Caso privado. `caso_escrita` valia para TODOS os comandos, inclusive a leitura, e não
--    olhava `privado`; como regras permissivas se somam, ela reabria o que `caso_leitura`
--    fechava. Vira três regras — inserir, alterar e apagar —, e a leitura fica só com
--    `caso_leitura`. Alterar também exige enxergar o caso.
-- 3. Funções do quadro automático (banco/72). Rodam como dono e não conferem o escritório de
--    quem chama; sem `revoke`, qualquer um com a chave pública da página podia mover um caso de
--    coluna pelo /rest/v1/rpc. Só os gatilhos (que também rodam como dono) as chamam.
-- 4. Média do Bacen (banco/76). Qualquer login gravava a taxa que decide a triagem do
--    revisional (1,5 × a média). A função media-bacen grava com o login de quem abriu a tela,
--    então a gravação fica com quem é da equipe — não com a parceria nem com a família.
-- 5. `search_path` fixo nas funções que dizem quem é quem. Elas rodam como dono e são a base
--    de quase toda regra de acesso; sem caminho fixo, um objeto com o mesmo nome em outro
--    esquema poderia ser usado no lugar.
--
-- Rodar no SQL Editor do Supabase. Pode rodar de novo sem estragar nada. Não depende de
-- nenhuma mudança na tela.

-- ---------------------------------------------------------------- 1. backups
drop policy if exists backup_ver    on storage.objects;
drop policy if exists backup_limpar on storage.objects;

create policy backup_ver on storage.objects for select to authenticated
  using (bucket_id = 'backup' and (select public.meu_perfil()) = 'titular');

create policy backup_limpar on storage.objects for delete to authenticated
  using (bucket_id = 'backup' and (select public.meu_perfil()) = 'titular');

-- ---------------------------------------------------------------- 2. caso privado
drop policy if exists caso_escrita  on public.caso;
drop policy if exists caso_inserir  on public.caso;
drop policy if exists caso_alterar  on public.caso;
drop policy if exists caso_apagar   on public.caso;

create policy caso_inserir on public.caso for insert to authenticated
  with check (escritorio_id = (select public.meu_escritorio())
              and (select public.meu_perfil()) <> 'administrativo');

create policy caso_alterar on public.caso for update to authenticated
  using (escritorio_id = (select public.meu_escritorio())
         and (select public.meu_perfil()) <> 'administrativo'
         and (privado = false or responsavel_id = (select auth.uid())
              or (select public.meu_perfil()) = 'titular'))
  with check (escritorio_id = (select public.meu_escritorio())
              and (select public.meu_perfil()) <> 'administrativo');

create policy caso_apagar on public.caso for delete to authenticated
  using (escritorio_id = (select public.meu_escritorio())
         and (select public.meu_perfil()) <> 'administrativo'
         and (privado = false or responsavel_id = (select auth.uid())
              or (select public.meu_perfil()) = 'titular'));
-- `caso_del_restrito` (restritiva, pode('excluir_caso')) continua valendo por cima.

-- ---------------------------------------------------------------- 3. quadro automático
revoke execute on function public.quadro_coluna(uuid, text)               from public, anon, authenticated;
revoke execute on function public.quadro_mover(uuid, text, text, text)    from public, anon, authenticated;
revoke execute on function public.quadro_voltar(uuid, text, text)         from public, anon, authenticated;

-- ---------------------------------------------------------------- 4. média do Bacen
drop policy if exists banc_media_gravar   on public.banc_media;
drop policy if exists banc_media_corrigir on public.banc_media;

create policy banc_media_gravar on public.banc_media for insert to authenticated
  with check ((select public.meu_escritorio()) is not null);

create policy banc_media_corrigir on public.banc_media for update to authenticated
  using ((select public.meu_escritorio()) is not null)
  with check ((select public.meu_escritorio()) is not null);

-- ---------------------------------------------------------------- 5. search_path
alter function public.meu_escritorio()  set search_path = public;
alter function public.meu_perfil()      set search_path = public;
alter function public.sou_advogado()    set search_path = public;
alter function public.vejo_financeiro() set search_path = public;

-- ---------------------------------------------------------------- conferência
-- Deve listar: backup_ver, backup_limpar (com meu_perfil), caso_inserir/alterar/apagar,
-- caso_leitura, caso_del_restrito e as da parceria — e nenhuma caso_escrita.
select tablename, policyname, cmd from pg_policies
 where (schemaname = 'storage' and policyname like 'backup%')
    or (schemaname = 'public' and tablename in ('caso', 'banc_media'))
 order by tablename, policyname;
