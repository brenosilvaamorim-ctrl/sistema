-- retrato.sql — gera o texto do estrutura-atual.sql direto do catálogo do Postgres
--
-- O estrutura-atual.sql envelhece a cada migração; em 03/12/2026 ele era de setembro e
-- faltavam umas sessenta. Esta consulta refaz o retrato inteiro: rode no SQL Editor do
-- Supabase e ela devolve UMA linha com o arquivo todo, na mesma ordem e no mesmo formato
-- do retrato anterior, mais o que ele não trazia (extensões, sequências, regras do Storage,
-- permissões de função e os nomes das tarefas agendadas).
--
-- Só lê o catálogo; não grava nada. NÃO traz dado de cliente. Das tarefas agendadas sai só o
-- nome e o horário: o comando de cada uma leva a chave dos robôs no cabeçalho, e o
-- repositório é público. Mesmo assim, antes de publicar, procure no texto por coisa com cara
-- de chave (sequência longa de letras e números, "eyJ", "sk-", "re_") — corpo de função e
-- regra de acesso são escritos à mão e podem carregar uma.

with
tab as (
  select c.oid, c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public' and c.relkind in ('r','p')
     and not exists (select 1 from pg_depend d where d.objid = c.oid and d.deptype = 'e')
),
s_ext as (
  select string_agg(format('create extension if not exists %I with schema %I;', e.extname, n.nspname),
                    E'\n\n' order by e.extname) t
    from pg_extension e join pg_namespace n on n.oid = e.extnamespace where e.extname <> 'plpgsql'
),
s_seq as (
  select string_agg(format('create sequence if not exists public.%I;', c.relname), E'\n\n' order by c.relname) t
    from pg_class c join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public' and c.relkind = 'S'
),
s_tab as (
  select string_agg(
    format(E'create table if not exists public.%I (\n%s\n);', tab.relname,
      (select string_agg(format('  %I %s%s%s', a.attname, format_type(a.atttypid, a.atttypmod),
                                case when a.attnotnull then ' not null' else '' end,
                                coalesce(' default ' || pg_get_expr(ad.adbin, ad.adrelid), '')),
                         E',\n' order by a.attnum)
         from pg_attribute a left join pg_attrdef ad on ad.adrelid = a.attrelid and ad.adnum = a.attnum
        where a.attrelid = tab.oid and a.attnum > 0 and not a.attisdropped)),
    E'\n\n' order by tab.relname) t
  from tab
),
s_con as (
  select string_agg(format('alter table %s add constraint %I %s;', co.conrelid::regclass, co.conname,
                           pg_get_constraintdef(co.oid)), E'\n\n' order by co.conrelid::regclass::text, co.conname) t
    from pg_constraint co join tab on tab.oid = co.conrelid where co.contype in ('p','u','c','x')
),
s_fk as (
  select string_agg(format('alter table %s add constraint %I %s;', co.conrelid::regclass, co.conname,
                           pg_get_constraintdef(co.oid)), E'\n\n' order by co.conrelid::regclass::text, co.conname) t
    from pg_constraint co join tab on tab.oid = co.conrelid where co.contype = 'f'
),
s_idx as (
  select string_agg(i.indexdef || ';', E'\n\n' order by i.tablename, i.indexname) t
    from pg_indexes i
   where i.schemaname = 'public'
     and not exists (select 1 from pg_constraint co where co.conname = i.indexname
                       and co.connamespace = 'public'::regnamespace)
),
fn as (
  select p.oid, p.proname from pg_proc p
   where p.pronamespace = 'public'::regnamespace and p.prokind in ('f','p')
     and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')
),
s_fn as (
  select string_agg(pg_get_functiondef(fn.oid) || ';', E'\n\n' order by fn.proname, fn.oid::regprocedure::text) t from fn
),
s_view as (
  select string_agg(format(E'create or replace view public.%I as\n%s', c.relname, pg_get_viewdef(c.oid)),
                    E'\n\n' order by c.relname) t
    from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'v'
),
s_rls as (
  select string_agg(format('alter table public.%I enable row level security;', c.relname), E'\n\n' order by c.relname) t
    from pg_class c join tab on tab.oid = c.oid where c.relrowsecurity
),
s_pol as (
  select string_agg(
    format('create policy %I on %I.%I as %s for %s to %s', p.policyname, p.schemaname, p.tablename,
           lower(p.permissive), lower(p.cmd), array_to_string(p.roles, ', '))
    || coalesce(E'\n  using (' || p.qual || ')', '')
    || coalesce(E'\n  with check (' || p.with_check || ')', '') || ';',
    E'\n\n' order by p.schemaname, p.tablename, p.policyname) t
  from pg_policies p where p.schemaname in ('public','storage')
),
s_trg as (
  select string_agg(pg_get_triggerdef(tg.oid) || ';', E'\n\n' order by c.relname, tg.tgname) t
    from pg_trigger tg join pg_class c on c.oid = tg.tgrelid
   where c.relnamespace = 'public'::regnamespace and not tg.tgisinternal
),
s_bkt as (
  select string_agg(format('insert into storage.buckets (id, name, public) values (%L, %L, %s) on conflict (id) do nothing;',
                           b.id, b.name, b.public), E'\n\n' order by b.id) t
    from storage.buckets b
),
-- Funções cujo uso foi fechado para quem usa a chave pública (banco/84 e anteriores).
s_grant as (
  select string_agg(format('revoke execute on function %s from public, anon, authenticated;', fn.oid::regprocedure),
                    E'\n\n' order by fn.oid::regprocedure::text) t
    from fn where not has_function_privilege('authenticated', fn.oid, 'execute')
),
s_cron as (
  select string_agg(format('-- %s  %s', rpad(j.jobname, 34), j.schedule), E'\n' order by j.jobname) t
    from cron.job j
)
select concat_ws(E'\n',
'-- estrutura-atual.sql',
'-- Retrato da estrutura do banco do sistema do escritório (Supabase, projeto ''escritorio''),',
'-- extraído em ' || to_char(now() at time zone 'America/Recife', 'YYYY-MM-DD') || ' direto do catálogo do Postgres, pela consulta banco/retrato.sql.',
'-- Só estrutura: extensões, tabelas, chaves, índices, funções, visões, regras de acesso (RLS),',
'-- gatilhos, buckets e o nome das tarefas agendadas. NENHUM dado de cliente, nenhuma senha, nenhuma chave.',
'-- Serve para reconstruir o banco do zero ou para conferir o que existe hoje.',
'-- As migrações 01 a 23 foram aplicadas antes de existir esta pasta; o efeito delas está aqui,',
'-- assim como o de todas as numeradas até a data acima.',
'', '',
'-- ============================================================ 0. EXTENSÕES E SEQUÊNCIAS', '',
(select t from s_ext), '', coalesce((select t from s_seq), ''), '', '',
'-- ============================================================ 1. TABELAS', '', (select t from s_tab), '', '',
'-- ============================================================ 2. CHAVES E VERIFICAÇÕES', '', (select t from s_con), '', '',
'-- ============================================================ 3. CHAVES ESTRANGEIRAS', '', (select t from s_fk), '', '',
'-- ============================================================ 4. ÍNDICES', '', (select t from s_idx), '', '',
'-- ============================================================ 5. FUNÇÕES', '', (select t from s_fn), '', '',
'-- ============================================================ 6. VISÕES', '', coalesce((select t from s_view), ''), '', '',
'-- ============================================================ 7. RLS LIGADO', '', (select t from s_rls), '', '',
'-- ============================================================ 8. POLÍTICAS DE ACESSO (public e storage)', '', (select t from s_pol), '', '',
'-- ============================================================ 9. GATILHOS', '', (select t from s_trg), '', '',
'-- ============================================================ 10. BUCKETS DO STORAGE', '', (select t from s_bkt), '', '',
'-- ============================================================ 11. FUNÇÕES FECHADAS PARA A CHAVE PÚBLICA', '',
coalesce((select t from s_grant), '-- (nenhuma)'), '', '',
'-- ============================================================ 12. TAREFAS AGENDADAS (pg_cron)',
'-- Só nome e horário. O comando de cada uma leva a chave dos robôs e não vem para cá: para',
'-- recriar, veja o arquivo numerado que a criou (procure pelo nome da tarefa em banco/).',
'', coalesce((select t from s_cron), '-- (nenhuma)'), ''
) as retrato;
