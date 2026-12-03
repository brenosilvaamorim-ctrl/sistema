-- 29_vigia_lead_parado.sql
-- O escritório paga por cada clique, mas ninguém era avisado quando a conversa
-- parava com a bola do nosso lado. Dois leads de outubro (05/10 e 17/10) mandaram áudio, a assistente respondeu que o Dr. Breno ouviria, e ninguém
-- ouviu: R$ 86 cada, perdidos por falta de aviso, não por falta de ferramenta.
--
-- Esta migração cria o vigia: a cada 15 minutos o banco chama a função do bot, que
-- procura conversas paradas e manda um e-mail (e, se configurado, um WhatsApp).
-- Nada aqui responde ao cliente — quem responde é o Dr. Breno.

-- ------------------------------------------------------------ marcas novas
-- Para avisar uma vez por parada, não a cada volta do relógio. O aviso vale até
-- chegar mensagem nova do cliente: aí `ultima entrada` passa desta marca e a
-- conversa volta a ser avisável.
alter table public.bot_conversa
  add column if not exists parado_avisado_em timestamptz;

comment on column public.bot_conversa.parado_avisado_em is
  'Quando o vigia avisou que esta conversa estava parada. Só avisa de novo se chegar mensagem nova depois disto.';

-- A transcrição fica junto da mensagem para não pagar duas vezes pelo mesmo áudio
-- e para a tela de conversas poder mostrá-la um dia.
alter table public.bot_mensagem
  add column if not exists transcricao text;

comment on column public.bot_mensagem.transcricao is
  'Texto do áudio, quando há serviço de transcrição configurado. Nulo significa "não transcrito", nunca "áudio vazio".';

-- ------------------------------------------------------------ quem está parado
-- "Parado" = o escritório deve alguma coisa e não deu sinal dentro do limite. O
-- limite é menor para quem veio de anúncio: aquele clique foi pago.
--
-- A lição que custou caro: a resposta da ASSISTENTE não conta como atendimento.
-- Ela sempre responde — inclusive o "deixo seus áudios com o Dr. Breno" —, então
-- medir por "o cliente falou por último" não pegava nenhum dos três leads com
-- áudio de outubro. Só o toque humano (tipo='humano', escrito pela tela ou pelo
-- celular) zera o relógio.
--
-- Quando o Dr. Breno responde pelo celular, a função grava a mensagem de saída.
-- O `pausada_ate - 12h` cobre as conversas anteriores a essa mudança.
drop function if exists public.bot_leads_parados(int, int, int);

create function public.bot_leads_parados(
  p_min_pago  int default 45,
  p_min_geral int default 180,
  p_pausa_h   int default 12
)
returns table (
  conversa_id    uuid,
  telefone       text,
  wa_nome        text,
  lead_id        uuid,
  ficha_id       uuid,
  estado         text,
  urgencia       text,
  origem         text,
  pago           boolean,
  pendente_desde timestamptz,
  parada_min     int,
  limite_min     int,
  audios         int
)
language sql
stable
set search_path = public
-- Sem `security definer` de propósito: esta consulta não filtra por escritório, e
-- quem a chama é a função do bot, com a chave de serviço. Se um dia alguém der
-- acesso a ela para um usuário comum, que o RLS continue valendo.
as $$
  with marco as (
    select c.id as cid,
           max(m.criado_em)                                      as ultima,
           max(m.criado_em) filter (where m.direcao = 'entrada') as entrada,
           max(m.criado_em) filter (where m.direcao = 'saida'
                                      and m.tipo = 'humano')     as humana
      from public.bot_conversa c
      join public.bot_mensagem m on m.conversa_id = c.id
     where c.estado <> 'encerrada'
     group by c.id
  ),
  resp as (   -- última vez que uma pessoa do escritório tocou na conversa
    select k.cid, k.ultima, k.entrada,
           greatest(
             coalesce(k.humana, '-infinity'::timestamptz),
             coalesce(c.pausada_ate - make_interval(hours => p_pausa_h), '-infinity'::timestamptz)
           ) as atendida,
           c.gclid is not null as pago
      from marco k
      join public.bot_conversa c on c.id = k.cid
     where k.ultima is not null
  )
  select c.id, c.telefone, c.wa_nome, c.lead_id, c.ficha_id,
         c.estado, c.urgencia, c.origem, r.pago,
         r.ultima,
         (extract(epoch from (now() - r.ultima)) / 60)::int,
         case when r.pago then p_min_pago else p_min_geral end,
         aud.n
    from resp r
    join public.bot_conversa c on c.id = r.cid
   cross join lateral (
     select count(*)::int as n
       from public.bot_mensagem a
      where a.conversa_id = c.id
        and a.direcao = 'entrada'
        and a.tipo = 'audio'
        and a.criado_em > r.atendida
   ) aud
   where r.ultima > r.atendida
     -- Conversa velha não vira aviso. Sem este corte, a primeira volta do relógio
     -- despejaria meses de histórico parado na caixa de entrada de uma vez só.
     and r.ultima > now() - interval '7 days'
     and r.ultima < now() - make_interval(mins => case when r.pago then p_min_pago else p_min_geral end)
     and (c.parado_avisado_em is null or c.parado_avisado_em < r.ultima)
     -- O escritório deve alguma coisa por um destes quatro motivos:
     and (   r.entrada = r.ultima                  -- 1. o cliente falou por último
          or c.estado = 'humano'                   -- 2. a assistente passou para você
          or aud.n > 0                             -- 3. áudio que ninguém ouviu
          or (c.triagem_concluida_em is not null    -- 4. triado e sem consulta na agenda
              and not exists (select 1 from public.evento ev
                               where ev.lead_id = c.lead_id
                                 and ev.situacao <> 'cancelada')) )
     --
     -- Sobre o critério 4: a quitação é o EVENTO marcado, que é como o próprio
     -- `agendarConsulta` confere antes de agendar. Não usar `lead.consulta_em`:
     -- esse campo não quer dizer "consulta marcada" e sim "a consulta aconteceu",
     -- e o sistema só o escreve no fim do funil, ao lançar o desfecho (perder ou
     -- fechar o lead). Com ele o critério acusaria lead que já tem consulta na
     -- agenda — foi o falso positivo que apareceu na primeira versão.
   order by r.pago desc, r.ultima;
$$;

comment on function public.bot_leads_parados(int, int, int) is
  'Conversas em que o cliente falou por último e o escritório não respondeu dentro do limite. Só a função do bot usa.';

revoke execute on function public.bot_leads_parados(int, int, int) from public, anon, authenticated;
grant  execute on function public.bot_leads_parados(int, int, int) to service_role;

-- Sem este índice a varredura lê a tabela de mensagens inteira a cada 15 minutos.
create index if not exists bot_mensagem_direcao_idx
  on public.bot_mensagem(conversa_id, direcao, criado_em desc);

-- ------------------------------------------------------------ o relógio
-- pg_cron chama a função do bot pela rede, como se fosse um visitante qualquer —
-- por isso precisa do segredo. O segredo NÃO fica neste arquivo: ele é lido do
-- cofre do Supabase, para esta migração poder viver no repositório sem risco.
--
-- Antes de rodar o trecho abaixo, crie o segredo uma vez (Supabase → Integrations
-- → Vault, ou no SQL editor):
--     select vault.create_secret('<a mesma frase de VIGIA_SEGREDO>', 'vigia_segredo');
create extension if not exists pg_cron;
create extension if not exists pg_net;

-- Recriar é seguro: unschedule não reclama se o trabalho ainda não existe.
select cron.unschedule('vigia-lead-parado')
 where exists (select 1 from cron.job where jobname = 'vigia-lead-parado');

select cron.schedule('vigia-lead-parado', '*/15 * * * *', $cron$
  select net.http_post(
    url := 'https://wrdfyudabvvpvfcrvvzd.supabase.co/functions/v1/whatsapp-bot?vigia='
           || (select decrypted_secret from vault.decrypted_secrets where name = 'vigia_segredo'),
    headers := '{"Content-Type": "application/json"}'::jsonb,
    body    := '{}'::jsonb,
    timeout_milliseconds := 20000
  );
$cron$);

-- Para conferir depois:
--   select * from cron.job where jobname = 'vigia-lead-parado';
--   select status, return_message, start_time from cron.job_run_details
--    where jobid = (select jobid from cron.job where jobname = 'vigia-lead-parado')
--    order by start_time desc limit 10;
