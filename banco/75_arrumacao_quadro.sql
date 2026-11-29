-- 75_arrumacao_quadro.sql — põe o quadro de Casos em dia, uma vez
--
-- A regra do banco/72 move o cartão quando algo acontece DAQUI PARA A FRENTE. Os casos que já
-- tinham audiência marcada, processo em recurso ou em execução antes dela ficaram onde
-- estavam. Esta função olha o estado de hoje de cada caso e diz para onde ele deveria ir,
-- pelos mesmos critérios da regra:
--
--   todos os processos arquivados ............................... Encerrado
--   processo em execução (fase ou classe: cumprimento de
--     sentença, execução) ...................................... Execução
--   processo com fase "recurso", ou movimentação de recurso
--     nos últimos 180 dias sem julgamento depois ................ Em recurso
--   audiência marcada daqui para a frente ...................... Aguardando audiência
--   contestação em aberto ...................................... Iniciais/contestações pendentes
--   processo cadastrado ......................................... Em atendimento
--
-- Como a regra, só move PARA A FRENTE: um caso que você pôs adiante não volta. A única volta
-- é de quem está em "Aguardando audiência" sem nenhuma audiência marcada, que vai para
-- "Em atendimento" (ou para onde os critérios acima mandarem, se for adiante).
--
-- Só olha casos abertos: os encerrados não aparecem no quadro, e a regra do banco/72 já os
-- leva para "Encerrado" no momento em que são encerrados.
--
-- Uso, no SQL Editor:
--   select * from quadro_arrumar(false);   -- só mostra o que mudaria; não mexe em nada
--   select * from quadro_arrumar(true);    -- aplica e mostra o que mudou
-- Os casos movidos ganham a marca ↻ com o motivo, como os da regra automática, e cada
-- mudança fica no histórico do caso. Pode rodar mais de uma vez: na segunda, não sobra nada.
-- A função não fica disponível para o sistema nem para quem está logado nele, só para o
-- SQL Editor.

create or replace function public.quadro_arrumar(p_aplicar boolean default false)
returns table(caso text, coluna_atual text, vai_para text, motivo text)
language plpgsql security definer set search_path = public as $$
declare
  c record; v_chave text; v_motivo text; v_atual text; v_destino text; v_aud boolean;
  rx_rec constant text := '(recurso|apelacao).{0,40}(interpost|recebid)|(interpost|recebid)[oa]s? .{0,25}(recurso|apelacao)|interposicao de (recurso|apelacao)|remessa.{0,40}(tribunal|instancia superior|2. grau|segundo grau|turma recursal)';
  rx_jul constant text := 'provimento|provido|acordao|nao conhecid|recurso.{0,30}julgad';
begin
  for c in
    select k.id, k.titulo, k.escritorio_id, k.encerrado_em, col.nome as col_nome,
           public.quadro_chave_coluna(col.nome) as chave_atual
      from caso k left join coluna_caso col on col.id = k.coluna_id
     where k.encerrado_em is null
     order by k.titulo
  loop
    v_chave := null; v_motivo := null;
    v_aud := exists (select 1 from evento e where e.caso_id = c.id and e.tipo = 'audiencia'
                      and e.situacao not in ('concluida', 'cancelada') and e.inicio >= now() - interval '1 day');

    if exists (select 1 from processo p where p.caso_id = c.id)
          and not exists (select 1 from processo p where p.caso_id = c.id and p.fase <> 'arquivado') then
      v_chave := 'encerrado'; v_motivo := 'arrumação: processos arquivados';
    elsif exists (select 1 from processo p where p.caso_id = c.id and p.fase <> 'arquivado'
                    and (p.fase = 'execucao' or public.sem_acento(coalesce(p.classe, '')) ~ 'cumprimento de senten|execuc')) then
      v_chave := 'execucao'; v_motivo := 'arrumação: processo em execução';
    elsif exists (select 1 from processo p where p.caso_id = c.id and p.fase = 'recurso') then
      v_chave := 'recurso'; v_motivo := 'arrumação: processo em fase de recurso';
    elsif exists (select 1 from movimentacao m join processo p on p.id = m.processo_id
                   where p.caso_id = c.id and p.fase <> 'arquivado' and m.data >= now() - interval '180 days'
                     and public.sem_acento(m.descricao) ~ rx_rec
                     and not exists (select 1 from movimentacao j where j.processo_id = m.processo_id
                                      and j.data > m.data and public.sem_acento(j.descricao) ~ rx_jul)) then
      v_chave := 'recurso'; v_motivo := 'arrumação: recurso no tribunal';
    elsif v_aud then
      v_chave := 'audiencia'; v_motivo := 'arrumação: audiência marcada';
    elsif exists (select 1 from prazo z where z.caso_id = c.id and z.situacao in ('sugerido', 'confirmado')
                    and public.sem_acento(z.descricao) ~ 'contestac') then
      v_chave := 'iniciais'; v_motivo := 'arrumação: contestação pendente';
    elsif exists (select 1 from processo p where p.caso_id = c.id) then
      v_chave := 'atendimento'; v_motivo := 'arrumação: processo cadastrado';
    end if;

    v_atual := c.chave_atual; v_destino := null;
    if v_chave is not null and coalesce(public.quadro_nivel(v_chave), 0) > coalesce(public.quadro_nivel(v_atual), 0) then
      v_destino := v_chave;
    elsif v_atual = 'audiencia' and not v_aud then
      v_destino := 'atendimento'; v_motivo := 'arrumação: sem audiência marcada';
    end if;
    if v_destino is null or public.quadro_coluna(c.escritorio_id, v_destino) is null then continue; end if;

    caso := c.titulo; coluna_atual := coalesce(c.col_nome, '(sem coluna)');
    vai_para := (select nome from coluna_caso where id = public.quadro_coluna(c.escritorio_id, v_destino));
    motivo := v_motivo;
    if p_aplicar then
      if v_destino = 'atendimento' and v_atual = 'audiencia' then
        perform public.quadro_mover(c.id, 'atendimento', v_motivo, 'audiencia');
      else
        perform public.quadro_mover(c.id, v_destino, v_motivo);
      end if;
    end if;
    return next;
  end loop;
end $$;

revoke all on function public.quadro_arrumar(boolean) from public, anon, authenticated;
