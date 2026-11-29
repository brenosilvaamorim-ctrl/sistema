-- 77_dados_bancarios_cliente.sql — dados bancários no cadastro do cliente
--
-- Pedido do Breno em 29/11/2026: "crie um espaço, no cadastro do cliente, para inserir dados
-- bancários dos clientes, tanto no sistema do escritório quanto no da parceria". Serve para
-- repassar o crédito do cliente (alvará, RPV, acordo) sem ter de pedir a conta de novo pelo
-- WhatsApp a cada pagamento.
--
-- Colunas em `cliente`, e não tabela própria, por três razões:
--   1. **Quem enxerga fica exatamente igual a quem enxerga o cadastro.** As regras que já
--      valem para a linha — `cli_membro` (escritório), `cliente_parceria` (a Paula, só no
--      cliente carimbado com a parceria) e `cliente_del_restrito` — passam a valer para a
--      conta sem nenhuma regra nova. Uma tabela à parte teria de copiar essas três regras e
--      continuar copiando a cada mudança delas; o dia em que esquecessem uma, a conta ficaria
--      mais aberta (ou mais fechada) que o cadastro. Dado bancário é sensível, mas não é mais
--      sensível que o CPF, o RG e o endereço que já moram nessa mesma linha.
--   2. **Uma linha, dois carimbos** (ver banco/44): o que se grava numa porta aparece na
--      outra porque é a mesma linha. Nada a sincronizar.
--   3. **Uma conta por cliente é o caso real.** O repasse vai para uma conta; se um dia
--      precisar de duas, aí sim vale a tabela — hoje seria estrutura sem uso.
-- O gatilho `aud_cliente` já anota quem alterou e quando, então mudança de conta fica na
-- auditoria como qualquer outra alteração do cadastro (e só aparece para quem já vê o cliente).
--
-- Titular e CPF do titular ficam em branco quando a conta é do próprio cliente; preenchem-se
-- quando o repasse vai para outra pessoa (o curador, a mãe do menor, o cônjuge).
--
-- Rodar no SQL Editor do Supabase. Pode rodar de novo sem estragar nada.

alter table public.cliente
  add column if not exists banco_nome        text,
  add column if not exists banco_codigo      text,     -- código de compensação (001, 104, 260…)
  add column if not exists banco_agencia     text,
  add column if not exists banco_conta       text,     -- com o dígito: 12345-6
  add column if not exists banco_tipo_conta  text,
  add column if not exists pix_chave         text,
  add column if not exists pix_tipo          text,
  add column if not exists banco_titular     text,     -- só quando não é o próprio cliente
  add column if not exists banco_titular_cpf text;

alter table public.cliente drop constraint if exists cliente_banco_tipo_conta_ck;
alter table public.cliente add constraint cliente_banco_tipo_conta_ck
  check (banco_tipo_conta is null or banco_tipo_conta in ('corrente','poupanca','salario','pagamento'));

alter table public.cliente drop constraint if exists cliente_pix_tipo_ck;
alter table public.cliente add constraint cliente_pix_tipo_ck
  check (pix_tipo is null or pix_tipo in ('cpf','cnpj','telefone','email','aleatoria'));

comment on column public.cliente.banco_nome is
  'Dados bancários do cliente para repasse (banco/77). Mesma RLS do cadastro: escritório e, se carimbado, a parceria.';
comment on column public.cliente.banco_titular is
  'Titular da conta quando não é o próprio cliente (curador, responsável). Em branco = o cliente.';

-- Conferir:
--   select column_name from information_schema.columns
--    where table_name = 'cliente' and (column_name like 'banco%' or column_name like 'pix%');
--   -- 9 linhas
