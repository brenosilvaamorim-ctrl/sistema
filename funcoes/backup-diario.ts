// BACKUP DIÁRIO — grava um JSON com todas as tabelas no Storage do próprio projeto.
// Chamada pelo agendador do banco (pg_cron) uma vez por dia. Protegido por token.
import { createClient } from 'jsr:@supabase/supabase-js@2';

// Lista de reserva, usada só se a função tabelas_do_backup() (banco/85) ainda não existir.
// A lista de verdade vem do banco: toda tabela nova entra sozinha no backup.
const TABELAS_RESERVA = ['escritorio','usuario','oab','cliente','caso','processo','parte','prazo',
  'movimentacao','intimacao','evento','lancamento','honorario','interacao','lead','documento',
  'tese','tese_candidata','precedente','minuta','informativo_rascunho','preferencia',
  'area_atuacao','origem_captacao','categoria_financeira','movimento_dicionario',
  'checklist_modelo','caso_documento','coluna_caso','tag','caso_tag','tribunal','timesheet','historico',
  'nota_fiscal','parceiro','parceria','parceria_membro','delegacao','fato','ficha'];

/* Lê a tabela inteira, de mil em mil. O PostgREST corta toda resposta no teto do projeto
   (max_rows, 1000 por padrão), e o `.limit(50000)` de antes não passava disso: movimentacao e
   historico saíam com 1000 linhas e o relatório dizia "1000" como se fosse o total. A contagem
   exata, feita à parte, confere se veio tudo. Ordena por id quando a tabela tem id, para a
   paginação não pular nem repetir linha; as que não têm são pequenas (configurações). */
async function lerTudo(db: any, t: string): Promise<{ linhas: unknown[]; total: number | null; erro?: string }> {
  const { count } = await db.from(t).select('*', { count: 'exact', head: true });
  const linhas: unknown[] = [];
  let porId = true;
  for (let de = 0; ; de += 1000) {
    let q = db.from(t).select('*').range(de, de + 999);
    if (porId) q = q.order('id');
    let { data, error } = await q;
    if (error && porId && de === 0) {          // sem coluna id: lê sem ordem
      porId = false;
      ({ data, error } = await db.from(t).select('*').range(de, de + 999));
    }
    if (error) return { linhas, total: count ?? null, erro: error.message };
    linhas.push(...(data ?? []));
    if (!data || data.length < 1000) break;
  }
  return { linhas, total: count ?? null };
}

Deno.serve(async (req) => {
  const token = new URL(req.url).searchParams.get('t') ?? '';
  if (token.length < 16) return new Response('token ausente', { status: 401 });

  const db = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
  const { data: esc } = await db.from('escritorio')
    .select('id, nome').eq('backup_token', token).maybeSingle();
  if (!esc) return new Response('token inválido', { status: 403 });

  const pacote: Record<string, unknown> = {
    gerado_em: new Date().toISOString(), escritorio: esc.nome, versao: 2,
  };
  const dados: Record<string, unknown[]> = {};
  const falhas: string[] = [];
  let linhas = 0;

  const { data: lista, error: semLista } = await db.rpc('tabelas_do_backup');
  const tabelas: string[] = semLista || !lista?.length ? TABELAS_RESERVA : lista;
  if (semLista) falhas.push('lista automática indisponível (rodar banco/85): ' + semLista.message);

  for (const t of tabelas) {
    const r = await lerTudo(db, t);
    if (r.erro) { falhas.push(t + ': ' + r.erro); continue; }
    if (r.total !== null && r.linhas.length !== r.total)
      falhas.push(`${t}: incompleta — ${r.linhas.length} de ${r.total} linhas`);
    dados[t] = r.linhas;
    linhas += r.linhas.length;
  }
  pacote.tabelas = dados;
  pacote.falhas = falhas;
  pacote.linhas = linhas;

  // Data de Petrolina no nome do arquivo (o agendador roda à noite, quando a UTC já virou).
  const hoje = new Date(Date.now() - 3 * 3600e3).toISOString().slice(0, 10);
  const corpo = new Blob([JSON.stringify(pacote)], { type: 'application/json' });
  const { error: up } = await db.storage.from('backup')
    .upload(hoje + '.json', corpo, { contentType: 'application/json', upsert: true });

  const saida = { arquivo: hoje + '.json', linhas, tabelas: Object.keys(dados).length,
    bytes: corpo.size, falhas, erro_ao_gravar: up?.message ?? null };
  return new Response(JSON.stringify(saida, null, 2), {
    status: up ? 500 : 200, headers: { 'content-type': 'application/json; charset=utf-8' } });
});
