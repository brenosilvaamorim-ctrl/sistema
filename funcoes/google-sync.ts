// SINCRONIZAÇÃO COM O GOOGLE AGENDA, NOS DOIS SENTIDOS
//
// Daqui para lá: prazos, audiências/perícias, tarefas/reuniões e prescrições
// viram eventos. Cada item guarda um vínculo (google_link) com o id de lá, e um
// resumo do próprio conteúdo. Mudou o resumo, atualiza; sumiu daqui, apaga lá.
//
// De lá para cá, com uma trava deliberada: evento novo criado no Google entra
// como reunião. Mas se alguém arrastar ou apagar no Google um PRAZO, uma
// AUDIÊNCIA ou uma PRESCRIÇÃO, o sistema NÃO obedece — ele anota a divergência
// para você decidir. Data de prazo processual nasce da intimação, não de um
// arrastar de dedo no celular.
//
// Dezembro de 2026, dois pedidos do Breno:
// • O prazo vai para o Google na VÉSPERA útil da data fatal ("para ser cumprido um dia
//   antes"), com a data fatal no título. A data fatal no sistema não muda.
// • Prazo que já foi lançado à mão na agenda (o Dr. Ursiqueira lança os "CT ..." com o número
//   do processo) não ganha um segundo evento. Antes de criar, procura no Google um evento
//   que não seja do sistema com o mesmo número de processo, perto da data; achando, não cria,
//   guarda o vínculo como "externo" (nunca mexe nem apaga o evento de outra pessoa) e anota
//   uma divergência quando as datas não batem, para o Breno conferir.

import { createClient } from 'jsr:@supabase/supabase-js@2';

const TZ = 'America/Sao_Paulo';
const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, content-type, apikey, x-chave-robo',
  'Access-Control-Allow-Methods': 'POST, GET, OPTIONS',
};
const json = (o: unknown, s = 200) =>
  new Response(JSON.stringify(o), { status: s, headers: { ...CORS, 'content-type': 'application/json' } });

const SO_DATA = (s: unknown) => String(s ?? '').slice(0, 10);
const maisUmDia = (d: string) => new Date(Date.parse(d + 'T00:00:00Z') + 864e5).toISOString().slice(0, 10);
const somaDias = (d: string, n: number) => new Date(Date.parse(d + 'T00:00:00Z') + n * 864e5).toISOString().slice(0, 10);
const BR = (d: string) => d ? `${d.slice(8, 10)}/${d.slice(5, 7)}/${d.slice(0, 4)}` : '';
/* Véspera útil: o dia útil anterior à data fatal, pulando sábado, domingo e feriado nacional.
   O recesso forense não conta como feriado aqui: nele o PJe recebe petição normalmente. */
function vespera(d: string, fer: Set<string>) {
  let x = somaDias(d, -1);
  for (let i = 0; i < 10; i++) {
    const w = new Date(x + 'T00:00:00Z').getUTCDay();
    if (w !== 0 && w !== 6 && !fer.has(x)) return x;
    x = somaDias(x, -1);
  }
  return x;
}
const digitos = (s: unknown) => String(s ?? '').replace(/\D/g, '');
/* O tipo do ato, quando o texto diz. Serve para não tomar por repetido um evento do mesmo
   processo que é de outro ato (embargos lançados à mão × contrarrazões no sistema). A ordem
   importa: "contrarrazões ao recurso" é contrarrazões, não recurso. */
const ATOS: [string, RegExp][] = [
  ['contrarrazoes', /contrarraz/i], ['embargos', /embargo/i], ['agravo', /agravo/i],
  ['alegacoes', /alega[cç](ão|ões|oes)|raz(ões|oes) finais/i], ['quesitos', /quesito/i],
  ['calculos', /c[aá]lculo|liquida[cç]/i], ['laudo', /laudo|per[ií]cia|pericial/i],
  ['replica', /r[eé]plica|contesta[cç]/i], ['recurso', /recurso|apela[cç]/i],
];
const ato = (t: unknown) => { const x = String(t ?? ''); for (const [k, r] of ATOS) if (r.test(x)) return k; return null; };
async function resumo(t: string) {
  const b = await crypto.subtle.digest('SHA-1', new TextEncoder().encode(t));
  return Array.from(new Uint8Array(b)).map(x => x.toString(16).padStart(2, '0')).join('');
}

/* ------------------------------------------------------------------ Google */
async function acesso(refresh: string, cid: string, csec: string) {
  const r = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST', headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ client_id: cid, client_secret: csec, refresh_token: refresh, grant_type: 'refresh_token' }),
  });
  const t = await r.json();
  if (!r.ok) throw new Error('O Google recusou a chave da conta: ' + (t.error_description || t.error || r.status) +
    '. Reconecte em Configurações.');
  return t.access_token as string;
}
const api = (cal: string, cam = '', q = '') =>
  `https://www.googleapis.com/calendar/v3/calendars/${encodeURIComponent(cal)}/events${cam}${q}`;

async function chamar(tok: string, url: string, metodo = 'GET', corpo?: unknown) {
  const r = await fetch(url, {
    method: metodo,
    headers: { authorization: 'Bearer ' + tok, 'content-type': 'application/json' },
    body: corpo ? JSON.stringify(corpo) : undefined,
  });
  if (r.status === 410) return { gone: true };
  if (r.status === 404 || r.status === 204) return { ausente: true };
  const t = await r.text();
  if (!r.ok) throw new Error(`Google ${r.status}: ${t.slice(0, 300)}`);
  return t ? JSON.parse(t) : {};
}

/* ------------------------------------------------- o que daqui vai para lá */
function montarItens(pz: any[], ev: any[], cs: any[], fer: Set<string>) {
  const itens: any[] = [];
  for (const p of pz) {
    const fatal = SO_DATA(p.data_fatal);
    if (fatal.length !== 10) continue;
    const numero = p.processo?.numero_formatado || p.intimacao?.numero_formatado || '';
    itens.push({
      qual: 'prazo', ref: p.id, dia: vespera(fatal, fer), fatal, numero, hora: null,
      ato: ato(p.descricao) || ato(p.providencia) || ato(p.intimacao?.triagem_resumo),
      titulo: `Prazo (fatal ${BR(fatal).slice(0, 5)}): ${p.descricao}${p.caso?.titulo ? ' — ' + p.caso.titulo : ''}`,
      local: p.intimacao?.orgao || '',
      detalhe: [`Cumprir hoje: a data fatal é ${BR(fatal)}.`,
                `${p.dias ? p.dias + ' dias úteis · ' : ''}situação: ${p.situacao}`,
                numero, p.providencia || '',
                p.anotacao ? 'Anotação: ' + p.anotacao : ''].filter(Boolean).join('\n'),
    });
  }
  for (const e of ev) itens.push({
    qual: 'evento', ref: e.id, dia: SO_DATA(e.inicio),
    hora: e.dia_inteiro ? null : String(e.inicio).slice(11, 16),
    fim: e.fim || null, tipo: e.tipo,
    titulo: `${e.tipo === 'audiencia' ? 'Audiência' : e.tipo}: ${e.titulo}` +
      (e.cliente?.nome ? ' — ' + e.cliente.nome : (e.caso?.titulo ? ' — ' + e.caso.titulo : '')),
    local: e.local || '', detalhe: [e.descricao || '', e.link_sala || ''].filter(Boolean).join('\n'),
  });
  for (const c of cs) itens.push({
    qual: 'prescricao', ref: c.id, dia: SO_DATA(c.prescricao_em), hora: null,
    titulo: `Prescrição — ${c.titulo}`, local: '',
    detalhe: c.prescricao_obs || 'Prazo prescricional anotado no cadastro.',
  });
  return itens.filter(i => i.dia && i.dia.length === 10);
}

function corpoEvento(it: any) {
  const base: any = {
    summary: it.titulo,
    description: (it.detalhe || '') + '\n\n— lançado pelo sistema do escritório',
    location: it.local || undefined,
    extendedProperties: { private: { sistema: 'breno', qual: it.qual, ref: it.ref } },
  };
  if (it.hora) {
    const ini = `${it.dia}T${it.hora}:00`;
    const fim = it.fim ? String(it.fim).slice(0, 19)
      : `${it.dia}T${String(Number(it.hora.slice(0, 2)) + 1).padStart(2, '0')}:${it.hora.slice(3, 5)}:00`;
    base.start = { dateTime: ini, timeZone: TZ };
    base.end = { dateTime: fim, timeZone: TZ };
  } else {
    base.start = { date: it.dia };
    base.end = { date: maisUmDia(it.dia) };
  }
  return base;
}

/* ------------------------------------------------------------ um sincronismo */
async function sincronizar(db: any, conta: any, cid: string, csec: string) {
  const tok = await acesso(conta.refresh_token, cid, csec);
  const cal = conta.calendar_id || 'primary';
  const conta_id = conta.dono_id;
  const nota = { criados: 0, atualizados: 0, apagados: 0, vindos: 0, divergencias: 0 };

  // A chave de serviço passa por cima da RLS, então o filtro tem de estar aqui: só o
  // escritório da conta, e só se o dono ainda for da equipe e estiver ativo. Antes as três
  // leituras não filtravam nada — qualquer Google conectado recebia a agenda inteira.
  const esc = conta.escritorio_id;
  const { data: membro } = await db.from('usuario').select('escritorio_id, ativo').eq('id', conta_id).maybeSingle();
  if (!esc || membro?.escritorio_id !== esc || membro?.ativo === false)
    throw new Error('Esta conta do Google não pertence a ninguém ativo da equipe; nada foi sincronizado.');

  const [pz, ev, cs, lk, fr] = await Promise.all([
    db.from('prazo').select('id, descricao, providencia, anotacao, data_fatal, dias, situacao, caso:caso_id(titulo), processo:processo_id(numero_formatado), intimacao:intimacao_id(numero_formatado, orgao, triagem_resumo)')
      .eq('escritorio_id', esc).in('situacao', ['sugerido', 'confirmado']),
    db.from('evento').select('id, tipo, titulo, descricao, inicio, fim, dia_inteiro, local, link_sala, origem, cliente:cliente_id(nome), caso:caso_id(titulo)')
      .eq('escritorio_id', esc).not('situacao', 'in', '("concluida","cancelada")'),
    db.from('caso').select('id, titulo, prescricao_em, prescricao_obs').eq('escritorio_id', esc).not('prescricao_em', 'is', null),
    db.from('google_link').select('*').eq('dono_id', conta_id),
    db.from('feriado').select('data').eq('ambito', 'nacional'),
  ]);

  const fer = new Set<string>((fr.data || []).map((f: any) => SO_DATA(f.data)));
  const itens = montarItens(pz.data || [], ev.data || [], cs.data || [], fer);

  /* Já está na agenda, lançado à mão? Evento que não é do sistema, com o mesmo número de
     processo no título ou na descrição, de 20 dias antes a 45 depois da data fatal (a folga
     para frente cobre quem conta o recesso de outro jeito). Cada evento lançado à mão
     de dia inteiro responde por UM prazo só (o mais perto da data), para que três prazos do mesmo processo
     não sumam do Google por causa de um evento só. */
  const tirados = new Set<string>();   // eventos nossos apagados nesta rodada por já haver o manual
  const usados = new Set<string>((lk.data || []).filter((l: any) => l.hash_local === 'externo').map((l: any) => l.google_id));
  async function jaLancado(it: any) {
    const num = digitos(it.numero);
    if (it.qual !== 'prazo' || num.length !== 20) return null;
    const q = new URLSearchParams({ q: it.numero, singleEvents: 'true', maxResults: '20',
      timeMin: somaDias(it.fatal, -20) + 'T00:00:00Z', timeMax: somaDias(it.fatal, 46) + 'T00:00:00Z' });
    const r: any = await chamar(tok, api(cal, '', '?' + q.toString()));
    const longe = (g: any) => Math.abs(Date.parse((g.start?.date || SO_DATA(g.start?.dateTime)) + 'T00:00:00Z') - Date.parse(it.fatal + 'T00:00:00Z'));
    /* Conferido em 18/12/2026, nas primeiras divergências, o que NÃO é o mesmo prazo:
       • evento com hora marcada (audiência, reunião);
       • número só na descrição (uma lista de tarefas citava o processo de outro cliente):
         o número tem de estar no título;
       • título começando com "✓": é ato já cumprido pelo Dr. Ursiqueira, em geral outro
         ato do mesmo processo (recurso, alegações finais);
       • título começando com "Prazo:" ou "Prazo (": evento antigo do próprio sistema,
         de antes da marca de origem, não lançamento à mão;
       • outro ato no mesmo processo (embargos lá, contrarrazões aqui). */
    const achado = (r?.items || []).filter((g: any) => g.status !== 'cancelled' && !usados.has(g.id) && !!g.start?.date
      && g.extendedProperties?.private?.sistema !== 'breno'
      && !/^\s*(✓|✔|Prazo\s*[:(])/i.test(g.summary || '')
      && digitos(g.summary || '').includes(num)
      // ato diferente dos dois lados (quando os dois dizem qual é) = outro prazo
      && !(it.ato && ato((g.summary || '') + ' ' + (g.description || '')) && it.ato !== ato((g.summary || '') + ' ' + (g.description || ''))))
      .sort((a: any, b: any) => longe(a) - longe(b))[0] || null;
    if (achado) usados.add(achado.id);
    return achado;
  }
  async function marcarExterno(it: any, g: any, linkId: string | null) {
    const diaLa = g.start?.date || SO_DATA(g.start?.dateTime);
    const div = diaLa && diaLa !== it.fatal && diaLa !== it.dia
      ? { o_que: `já estava no Google, lançado à mão ("${String(g.summary || '').slice(0, 80)}"), com outra data`,
          de: it.fatal, para: diaLa, quando: new Date().toISOString() }
      : null;
    const linha = { google_id: g.id, hash_local: 'externo', divergencia: div, atualizado_em: new Date().toISOString() };
    if (linkId) await db.from('google_link').update(linha).eq('id', linkId);
    else await db.from('google_link').insert({ dono_id: conta_id, qual: it.qual, ref: it.ref, ...linha });
    if (div) nota.divergencias++;
  }
  const links = new Map((lk.data || []).map((l: any) => [l.qual + ':' + l.ref, l]));
  const vivos = new Set(itens.map(i => i.qual + ':' + i.ref));

  for (const it of itens) {
    const chave = it.qual + ':' + it.ref;
    const h = await resumo([it.titulo, it.dia, it.hora, it.local, it.detalhe].join('|'));
    const l: any = links.get(chave);
    try {
      // Vínculo com evento de outra pessoa: nunca se mexe nele.
      if (l?.hash_local === 'externo') continue;
      if (!l || l.hash_local !== h) {
        const fora = await jaLancado(it);
        if (fora) {
          // Se o sistema já tinha posto o seu, tira o seu e fica com o de quem lançou.
          if (l) {
            try { await chamar(tok, api(cal, '/' + encodeURIComponent(l.google_id)), 'DELETE'); } catch { /* já não existia */ }
            tirados.add(l.google_id); nota.apagados++;
          }
          await marcarExterno(it, fora, l?.id ?? null);
          continue;
        }
      }
      if (!l) {
        const g = await chamar(tok, api(cal), 'POST', corpoEvento(it));
        if (g?.id) {
          await db.from('google_link').insert({ dono_id: conta_id, qual: it.qual, ref: it.ref, google_id: g.id, hash_local: h });
          nota.criados++;
        }
      } else if (l.hash_local !== h) {
        const g = await chamar(tok, api(cal, '/' + encodeURIComponent(l.google_id)), 'PATCH', corpoEvento(it));
        if (g?.ausente) {
          const novo = await chamar(tok, api(cal), 'POST', corpoEvento(it));
          if (novo?.id) await db.from('google_link').update({ google_id: novo.id, hash_local: h, atualizado_em: new Date().toISOString() }).eq('id', l.id);
        } else {
          await db.from('google_link').update({ hash_local: h, divergencia: null, atualizado_em: new Date().toISOString() }).eq('id', l.id);
        }
        nota.atualizados++;
      }
    } catch (e) { /* um item não pode derrubar a rodada inteira */ }
  }

  for (const l of (lk.data || [])) {
    if (vivos.has(l.qual + ':' + l.ref)) continue;
    // O evento de outra pessoa fica; só o vínculo sai.
    if (l.hash_local === 'externo') { await db.from('google_link').delete().eq('id', l.id); continue; }
    try { await chamar(tok, api(cal, '/' + encodeURIComponent(l.google_id)), 'DELETE'); } catch { /* já não existia */ }
    await db.from('google_link').delete().eq('id', l.id);
    nota.apagados++;
  }

  const porGoogleId = new Map((lk.data || []).map((l: any) => [l.google_id, l]));
  let pagina: string | null = null, novoToken: string | null = null, guarda = 0;
  do {
    const q = new URLSearchParams({ singleEvents: 'true', maxResults: '250', showDeleted: 'true' });
    if (conta.sync_token && !pagina) q.set('syncToken', conta.sync_token);
    else if (!conta.sync_token && !pagina) q.set('timeMin', new Date(Date.now() - 30 * 864e5).toISOString());
    if (pagina) q.set('pageToken', pagina);

    const lista: any = await chamar(tok, api(cal, '', '?' + q.toString()));
    if (lista?.gone) {
      await db.from('google_conta').update({ sync_token: null }).eq('id', conta.id);
      break;
    }
    for (const g of (lista.items || [])) {
      const l: any = porGoogleId.get(g.id);
      const nosso = g.extendedProperties?.private?.sistema === 'breno';

      // Externo é de outra pessoa; o que o sistema mesmo tirou nesta rodada não é divergência.
      if (l?.hash_local === 'externo' || tirados.has(g.id)) continue;
      if (l) {
        const protegido = l.qual === 'prazo' || l.qual === 'prescricao' ||
          (l.qual === 'evento' && /audiencia|pericia/.test(String(g.summary || '').toLowerCase()));
        const diaLa = g.start?.date || SO_DATA(g.start?.dateTime);
        const item = itens.find(i => i.qual === l.qual && i.ref === l.ref);
        if (g.status === 'cancelled') {
          if (protegido) {
            await db.from('google_link').update({ divergencia: { o_que: 'apagado no Google', quando: new Date().toISOString() } }).eq('id', l.id);
            nota.divergencias++;
          } else {
            await db.from('evento').update({ situacao: 'cancelada' }).eq('id', l.ref);
            await db.from('google_link').delete().eq('id', l.id);
          }
          continue;
        }
        if (item && diaLa && diaLa !== item.dia) {
          if (protegido) {
            await db.from('google_link').update({ divergencia: { o_que: 'data mudada no Google', de: item.dia, para: diaLa, quando: new Date().toISOString() } }).eq('id', l.id);
            nota.divergencias++;
          } else if (l.qual === 'evento') {
            const hora = g.start?.dateTime ? String(g.start.dateTime).slice(11, 19) : '00:00:00';
            await db.from('evento').update({ inicio: `${diaLa}T${hora}` }).eq('id', l.ref);
          }
        }
        continue;
      }

      if (nosso || g.status === 'cancelled') continue;
      const dia = g.start?.date || SO_DATA(g.start?.dateTime);
      if (!dia) continue;
      const hora = g.start?.dateTime ? String(g.start.dateTime).slice(11, 19) : '00:00:00';
      const { data: novo } = await db.from('evento').insert({
        escritorio_id: conta.escritorio_id, tipo: 'reuniao', titulo: g.summary || '(sem título)',
        descricao: g.description || null, inicio: `${dia}T${hora}`,
        // Hora de parede rotulada como UTC, igual ao início (ver a nota de `evento`): gravar o
        // dateTime do Google com o −03:00 deixava o fim três horas depois do que era.
        fim: g.end?.dateTime ? `${SO_DATA(g.end.dateTime)}T${String(g.end.dateTime).slice(11, 19)}` : null,
        dia_inteiro: !!g.start?.date,
        local: g.location || null, situacao: 'agendada', origem: 'google',
        google_event_id: g.id,
      }).select('id').maybeSingle();
      if (novo?.id) {
        await db.from('google_link').insert({ dono_id: conta_id, qual: 'evento', ref: novo.id, google_id: g.id, hash_local: null });
        nota.vindos++;
      }
    }
    pagina = lista.nextPageToken || null;
    novoToken = lista.nextSyncToken || novoToken;
  } while (pagina && ++guarda < 8);

  await db.from('google_conta').update({
    sync_token: novoToken || conta.sync_token, ultimo_sync: new Date().toISOString(), ultimo_erro: null,
  }).eq('id', conta.id);
  return nota;
}

/* ------------------------------------------------------------------- porta */
Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });

  const CID = Deno.env.get('GOOGLE_CLIENT_ID'), CSEC = Deno.env.get('GOOGLE_CLIENT_SECRET');
  if (!CID || !CSEC) return json({ erro: 'Falta GOOGLE_CLIENT_ID e GOOGLE_CLIENT_SECRET nos Secrets.' }, 400);
  const db = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, { auth: { persistSession: false } });

  const t = new URL(req.url).searchParams.get('t');
  /* A chave dos robôs (banco/92): o agendador do banco chama a cada 15 minutos com ela no
     cabeçalho, como chama o aviso-prazos. Antes não havia esse caminho nem agendamento, e a
     agenda só ia para o Google quando alguém apertava "Sincronizar agora" — de 24/08 a 18/12
     de 2026 não foi nada. Sincroniza as contas ativas do escritório dono da chave; o filtro
     de quem ainda é da equipe continua dentro de sincronizar(). */
  const chave = (new URL(req.url).searchParams.get('chave') ?? req.headers.get('x-chave-robo') ?? '').trim();
  let contas: any[] = [];
  if (chave.length >= 16) {
    const { data: esc } = await db.from('escritorio').select('id').eq('robo_token', chave).maybeSingle();
    if (!esc) return json({ erro: 'chave inválida' }, 403);
    contas = (await db.from('google_conta').select('*').eq('escritorio_id', esc.id).eq('ativo', true).not('refresh_token', 'is', null)).data || [];
  } else if (t && t.length >= 16) {
    const { data: esc } = await db.from('escritorio').select('id').eq('agenda_token', t).maybeSingle();
    if (!esc) return json({ erro: 'token inválido' }, 403);
    contas = (await db.from('google_conta').select('*').eq('escritorio_id', esc.id).eq('ativo', true).not('refresh_token', 'is', null)).data || [];
  } else {
    const jwt = (req.headers.get('authorization') || '').replace(/^Bearer\s+/i, '');
    const { data: u } = await db.auth.getUser(jwt);
    if (!u?.user) return json({ erro: 'Faça login no sistema.' }, 401);
    contas = (await db.from('google_conta').select('*').eq('dono_id', u.user.id).not('refresh_token', 'is', null)).data || [];
    if (!contas.length) return json({ erro: 'Nenhuma conta do Google conectada. Conecte em Configurações.' }, 400);
  }

  const saida: any[] = [];
  for (const c of contas) {
    try { saida.push({ conta: c.email, ...(await sincronizar(db, c, CID, CSEC)) }); }
    catch (e) {
      await db.from('google_conta').update({ ultimo_erro: String((e as Error).message).slice(0, 400) }).eq('id', c.id);
      saida.push({ conta: c.email, erro: String((e as Error).message).slice(0, 400) });
    }
  }
  return json({ ok: true, contas: saida });
});
