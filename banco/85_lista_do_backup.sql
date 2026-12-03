-- 85_lista_do_backup.sql — o backup passa a saber sozinho quais tabelas existem
--
-- Varredura de 03/12/2026. O backup diário (funcoes/backup-diario.ts) e o botão de cópia da
-- tela tinham uma lista de tabelas escrita à mão, de setembro. Tudo o que nasceu depois ficou de
-- fora sem ninguém perceber: previdenciário (prev_*), bancário (banc_*), notas fiscais, parceria,
-- delegações, fatos, a família e as finanças pessoais (pessoal_*, casa_*). Uma cópia que não
-- traz o que foi feito nos últimos dois meses não serve para restaurar.
--
-- Esta função devolve as tabelas do esquema public, e quem chama lê uma por uma. Ficam de fora:
-- as cópias velhas `_bk*` e `google_conta`, que guarda o refresh_token do Google — a chave da
-- agenda de cada pessoa não deve morar num arquivo que se baixa.
--
-- Rodar no SQL Editor do Supabase ANTES de publicar o backup-diario novo (sem ela, a função usa
-- a lista de reserva escrita no código). Pode rodar de novo sem estragar nada.

create or replace function public.tabelas_do_backup()
returns setof text
language sql stable security definer set search_path = public as $$
  select table_name::text
    from information_schema.tables
   where table_schema = 'public'
     and table_type = 'BASE TABLE'
     and table_name not like '\_bk%'
     and table_name <> 'google_conta'
   order by table_name;
$$;

-- Só nomes de tabela (que já estão no repositório); quem lê o conteúdo continua sujeito à RLS.
revoke all on function public.tabelas_do_backup() from public, anon;
grant execute on function public.tabelas_do_backup() to authenticated, service_role;

-- Conferência: deve listar perto de cem tabelas, sem google_conta nem _bk*.
select count(*) as tabelas, string_agg(t, ', ') as quais from public.tabelas_do_backup() t;
