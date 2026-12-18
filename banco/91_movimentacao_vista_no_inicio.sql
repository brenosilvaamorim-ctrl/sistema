-- 91_movimentacao_vista_no_inicio.sql — o Início passa a dizer o que andou nos processos
--
-- Pedido do Breno (18/12/2026): "o tratamento das movimentações não está bom" na página
-- inicial. Duas queixas: não se vê o que andou sem abrir caso por caso, e o que aparece
-- vem cheio de coisa que não pede nada (juntada, conclusão, expedição, publicação).
--
-- O Início ganha o quadro "O que andou nos processos": um item por processo, só com as
-- movimentações marcadas como relevantes no dicionário, e um botão "Visto" que tira o
-- processo da lista até chegar movimentação nova. Para isso:
--
-- 1) processo.movimento_visto_em — quando alguém do escritório deu o "visto". O quadro mostra
--    o que o robô do DataJud gravou DEPOIS disso (movimentacao.criado_em), e não pela data do
--    movimento: a base do CNJ chega com semanas de atraso, e um andamento de outubro gravado
--    hoje é novidade hoje. A marca é do processo, não da pessoa: quem viu, viu pelo escritório.
--
-- 2) O dicionário só tinha 27 dos 153 códigos marcados como relevantes, e 1 revisado. Ficavam
--    de fora coisas que mudam o caso: homologação de acordo, provimento e não provimento de
--    recurso, liminar, extinção, arquivamento, início da execução, audiência designada. Aqui
--    elas passam a relevantes — o que também melhora o informativo ao cliente, que usa a mesma
--    marca. Só mexe no que NÃO foi revisado à mão (revisado = false): o que o Breno já decidiu
--    na tela do Dicionário fica como está, e o que mudou aqui continua aparecendo como "a
--    revisar" lá.
--
-- Rodar no SQL Editor do Supabase ANTES de publicar o index.html que lê a coluna nova.
-- Pode rodar de novo sem estragar nada.

alter table public.processo add column if not exists movimento_visto_em timestamptz;

comment on column public.processo.movimento_visto_em is
  'Quando o escritório deu "visto" nas movimentações deste processo, no quadro do Início (banco/91).';

update public.movimento_dicionario d
   set relevante = true,
       categoria = v.categoria,
       atualizado_em = now()
  from (values
    -- decisões que mudam o rumo do caso
    (466,   'decisao'),       -- Homologação de Transação (acordo)
    (196,   'encerramento'),  -- Extinção da execução ou do cumprimento de sentença
    (237,   'recurso'),       -- Provimento
    (238,   'recurso'),       -- Provimento em Parte
    (239,   'recurso'),       -- Não-Provimento
    (230,   'recurso'),       -- Recurso prejudicado
    (332,   'decisao'),       -- Antecipação de tutela
    (785,   'decisao'),       -- Antecipação de tutela
    (889,   'decisao'),       -- Antecipação de Tutela
    (339,   'decisao'),       -- Liminar
    (792,   'decisao'),       -- Liminar
    (12164, 'decisao'),       -- Outras Decisões
    (15063, 'decisao'),       -- Acolhimento em Parte
    (15064, 'decisao'),       -- Não Acolhimento
    (454,   'decisao'),       -- Indeferimento da petição inicial
    (459,   'decisao'),       -- Ausência de pressupostos processuais
    (461,   'decisao'),       -- Ausência das condições da ação
    (463,   'decisao'),       -- Desistência
    (371,   'decisao'),       -- Incompetência
    (941,   'decisao'),       -- Incompetência
    (12259, 'decisao'),       -- Prescrição intercorrente
    -- o processo parou, voltou ou mudou de fase
    (246,   'encerramento'),  -- Definitivo (arquivamento definitivo)
    (245,   'encerramento'),  -- Provisório (arquivamento provisório)
    (849,   'andamento'),     -- Reativação
    (276,   'andamento'),     -- Execução frustrada
    (11384, 'andamento'),     -- Liquidação iniciada
    (11385, 'andamento'),     -- Execução/Cumprimento de Sentença Iniciada
    -- audiência marcada, feita ou tirada de pauta
    (970,   'andamento'),     -- Audiência
    (12740, 'andamento'),     -- de Conciliação
    (12749, 'andamento'),     -- de Instrução
    (897,   'andamento'),     -- Retirada de pauta
    -- recurso às cortes superiores
    (433,   'recurso'),       -- Recurso Especial
    (434,   'recurso')        -- Recurso de Revista
  ) as v(codigo, categoria)
 where d.codigo = v.codigo
   and d.revisado = false;
