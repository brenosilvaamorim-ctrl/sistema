-- 90_precedente_conferido_pelo_claude.sql — cada precedente conferido uma vez só
--
-- Antes desta mudança, toda peça redigida pelo Claude reconferia na fonte cada julgado
-- citado, ainda que o mesmo REsp já tivesse sido lido inteiro na semana anterior. As
-- sessões do Claude não alcançam o Supabase pela rede, então não havia onde guardar o
-- que já tinha sido conferido.
--
-- Agora o conector do escritório (função mcp-escritorio) ganha duas ferramentas:
-- consultar_precedentes (lê) e registrar_precedente_conferido (grava). A conferência
-- do Claude fica em colunas próprias, separadas da do Breno: `confirmado` e
-- `verificado_em` continuam sendo só dele (botão "marcar conferido" na tela Aprender),
-- e o conector nunca os altera.
--
--   trecho_conferido      → o trecho literal do acórdão que sustenta a tese, copiado do
--                           inteiro teor (não da peça, que pode ter transcrito errado)
--   conferido_claude_em   → quando o Claude leu o inteiro teor
--   conferido_claude_fonte→ onde leu (ex.: "JusRatio, inteiro teor, p. 7" ou o link)
--
-- Rodar no SQL Editor do Supabase ANTES de implantar a função mcp-escritorio nova (ela
-- grava nestas colunas; sem elas a gravação falha). Pode rodar de novo.

alter table public.precedente add column if not exists trecho_conferido text;
alter table public.precedente add column if not exists conferido_claude_em timestamptz;
alter table public.precedente add column if not exists conferido_claude_fonte text;

comment on column public.precedente.trecho_conferido is
  'Trecho literal do inteiro teor que sustenta a tese, conferido pelo Claude na fonte.';
comment on column public.precedente.conferido_claude_em is
  'Quando o Claude conferiu o inteiro teor. Não se confunde com verificado_em (conferência do Breno).';
comment on column public.precedente.conferido_claude_fonte is
  'Onde o Claude conferiu: base, documento e página, ou link do inteiro teor.';
