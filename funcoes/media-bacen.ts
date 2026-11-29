// MÉDIA DO BANCO CENTRAL PARA A REVISIONAL DE JUROS (módulo Bancário)
// Recebe { serie, mes: 'AAAA-MM' } e devolve a taxa média mensal publicada pelo Bacen no SGS
// (Sistema Gerenciador de Séries Temporais) para aquela série e aquele mês. Ex.: série 25464,
// "Taxa média mensal de juros — Pessoas físicas — Crédito pessoal não consignado", em % ao mês.
// Busca primeiro no cache (tabela banc_media); se não houver, pergunta ao Bacen e grava.
// A tela não chama o Bacen direto porque a API dele não é feita para o navegador; daqui, sim.
// Com { serie, ultima: true }, devolve o último mês que o Bacen já divulgou (a "taxa atual"),
// sempre consultando o Bacen, e guarda no cache.
// Roda com o login de quem chamou (sem chave de serviço), como ler-bancario.

import { createClient } from 'jsr:@supabase/supabase-js@2';

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const resp = (o: unknown, s = 200) =>
  new Response(JSON.stringify(o), { status: s, headers: { ...CORS, 'content-type': 'application/json' } });

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  const jwt = (req.headers.get('authorization') || '').replace('Bearer ', '');
  if (!jwt) return resp({ erro: 'sem autenticação' }, 401);
  const db = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_ANON_KEY')!,
    { global: { headers: { Authorization: 'Bearer ' + jwt } } });
  const { data: { user } } = await db.auth.getUser();
  if (!user) return resp({ erro: 'sessão inválida' }, 401);

  const body = await req.json().catch(() => ({}));
  const serie = Number(body.serie);
  const mes = String(body.mes || '').slice(0, 7);
  if (!Number.isInteger(serie) || serie < 1 || serie > 999999) return resp({ erro: 'série inválida' }, 400);
  const cab = { accept: 'application/json', 'user-agent': 'sistema-escritorio/1.0' };

  if (body.ultima) {
    try {
      const r = await fetch(`https://api.bcb.gov.br/dados/serie/bcdata.sgs.${serie}/dados/ultimos/1?formato=json`, { headers: cab, signal: AbortSignal.timeout(10_000) });
      if (!r.ok) return resp({ erro: `o Bacen respondeu ${r.status}` }, 502);
      const [item] = await r.json();
      const [, mm, aa] = String(item?.data || '').split('/');
      const taxa = Number(String(item?.valor).replace(',', '.'));
      if (!aa || !Number.isFinite(taxa)) return resp({ erro: `o Bacen não devolveu valor para a série ${serie}` }, 404);
      await db.from('banc_media').upsert({ serie, mes: `${aa}-${mm}-01`, taxa, buscado_em: new Date().toISOString() });
      return resp({ serie, mes: `${aa}-${mm}`, taxa, fonte: 'bacen' });
    } catch (e) {
      return resp({ erro: 'o Bacen não respondeu a tempo: ' + String((e as Error).message || e).slice(0, 120) }, 504);
    }
  }
  if (!/^\d{4}-(0[1-9]|1[0-2])$/.test(mes)) return resp({ erro: 'mês inválido (AAAA-MM)' }, 400);
  const dia1 = mes + '-01';

  const cache = await db.from('banc_media').select('taxa,buscado_em').eq('serie', serie).eq('mes', dia1).maybeSingle();
  if (cache.data) return resp({ serie, mes, taxa: Number(cache.data.taxa), fonte: 'cache', buscado_em: cache.data.buscado_em });

  const [a, m] = mes.split('-');
  const url = `https://api.bcb.gov.br/dados/serie/bcdata.sgs.${serie}/dados?formato=json&dataInicial=01/${m}/${a}&dataFinal=01/${m}/${a}`;
  let lista: any = null;
  try {
    const r = await fetch(url, { headers: cab, signal: AbortSignal.timeout(10_000) });
    if (r.status === 404) return resp({ erro: `o Bacen não tem a série ${serie} para ${m}/${a}` }, 404);
    if (!r.ok) return resp({ erro: `o Bacen respondeu ${r.status}` }, 502);
    lista = await r.json();
  } catch (e) {
    return resp({ erro: 'o Bacen não respondeu a tempo: ' + String((e as Error).message || e).slice(0, 120) }, 504);
  }
  const item = Array.isArray(lista) ? lista.find((x: any) => String(x?.data || '').endsWith(`/${m}/${a}`)) : null;
  const taxa = item ? Number(String(item.valor).replace(',', '.')) : NaN;
  if (!Number.isFinite(taxa)) return resp({ erro: `o Bacen não publicou a série ${serie} para ${m}/${a} (série encerrada ou mês ainda não divulgado)` }, 404);

  await db.from('banc_media').upsert({ serie, mes: dia1, taxa, buscado_em: new Date().toISOString() });
  return resp({ serie, mes, taxa, fonte: 'bacen' });
});
