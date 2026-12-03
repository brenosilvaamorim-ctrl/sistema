// whatsapp-bot — assistente do WhatsApp do escritório (Supabase Edge Function)
//
// Conecta pelo Z-API, que mantém o número no celular (aparelho vinculado, como o
// WhatsApp Web) e ao mesmo tempo entrega as mensagens aqui. Conduz a triagem de PAD
// com o Claude e grava no que o sistema já tem: lead na Captação, respostas numa ficha
// e, fora do expediente, a consulta na Agenda (com link do Google Meet quando online).
//
// Regras que NÃO ficam a cargo da IA, porque são decididas aqui no código:
//   - se pode agendar sozinho (hora da conversa, urgência, área, conflito);
//   - a classificação de urgência (a partir das datas e da fase informadas);
//   - quais horários estão livres (agenda do sistema + Google Agenda).
//
// Três portas de entrada:
//   POST ?segredo=…  → webhook do Z-API (mensagem recebida)
//   POST com login   → tela de conversas do sistema (assumir, devolver, enviar)
//   GET              → sinal de vida
//
// Segredos (Supabase → Edge Functions → Secrets), nunca no código:
//   ZAPI_INSTANCIA, ZAPI_TOKEN, ZAPI_CLIENT_TOKEN, ZAPI_SEGREDO
//   ANTHROPIC_API_KEY, RESEND_API_KEY, ALERTA_EMAIL_DE, ALERTA_EMAIL_PARA
//   GOOGLE_CLIENT_ID, GOOGLE_CLIENT_SECRET
// Opcionais: BOT_MODEL, BOT_ESCRITORIO_ID, SISTEMA_URL, BOT_ENDERECO

import Anthropic from "npm:@anthropic-ai/sdk";
import { createClient, SupabaseClient } from "npm:@supabase/supabase-js@2";

// ============================================================ configuração

const TZ = "America/Recife"; // Petrolina e Juazeiro: UTC−3, sem horário de verão
const OFFSET = "-03:00";

const MODELO = Deno.env.get("BOT_MODEL") ?? "claude-opus-5-5";
if (!Deno.env.get("ZAPI_INSTANCIA") || !Deno.env.get("ZAPI_TOKEN")) {
  console.error("faltam os segredos ZAPI_INSTANCIA e ZAPI_TOKEN: a assistente não conseguirá responder");
}
const ZAPI = `https://api.z-api.io/instances/${Deno.env.get("ZAPI_INSTANCIA")}/token/${Deno.env.get("ZAPI_TOKEN")}`;
const ZAPI_CABECALHO = { "Content-Type": "application/json", "Client-Token": Deno.env.get("ZAPI_CLIENT_TOKEN") ?? "" };
const SISTEMA_URL = Deno.env.get("SISTEMA_URL") ?? "https://sistema.brenosamorimadvocacia.com.br";
const ENDERECO = Deno.env.get("BOT_ENDERECO") ?? "Rua do Cajueiro, 160, Sala 6, Centro, Petrolina - PE, 56304-420";

// A primeira mensagem de toda conversa. É texto fixo, não da IA: a porta de entrada do
// escritório não deve mudar de conversa para conversa. A IA assume a partir da resposta.
const SAUDACAO = Deno.env.get("BOT_SAUDACAO") ??
  "Olá, tudo bem? Como podemos ajudar?";

// A assistente não ouve áudios. Ela pede o relato por escrito uma vez; se a pessoa
// insistir no áudio, para de insistir, avisa o Dr. Breno e colhe só nome e cidade.
// Texto fixo, como a saudação: é resposta a uma limitação conhecida, não conversa.
const AUDIO_PEDE_TEXTO =
  "Recebi seu áudio e ele já ficou guardado aqui para o Dr. Breno ouvir. Só que eu não consigo escutar, leio apenas o que vem escrito.\n\nPode me contar, mesmo que em poucas palavras, por aqui? Assim eu registro tudo certinho e adianto o seu atendimento.";
const AUDIO_ENTREGA =
  "Sem problema. Deixo seus áudios com o Dr. Breno, que vai ouvir e falar com você pessoalmente, por aqui mesmo.\n\nSó me diga, por gentileza, seu nome e a cidade onde você mora, para eu já deixar registrado.";

// Expediente: dentro dele a assistente só faz a triagem; fora dele, agenda sozinha.
const EXPEDIENTE = { inicio: 9, fim: 18 }; // seg a sex

// Caso previdenciário não é agendado sozinho, de dia nem de noite: a área é dividida
// com a parceria, e quem decide quem atende é o Dr. Breno. A triagem é feita inteira e
// ele recebe o e-mail. Para a assistente passar a oferecer horários também nesses
// casos, basta o segredo BOT_AGENDA_PREV=sim, sem publicar a função de novo.
const AGENDA_PREV = (Deno.env.get("BOT_AGENDA_PREV") ?? "nao") === "sim";

// Horários oferecidos no agendamento automático.
const CONSULTA = {
  duracaoMin: 60,        // PENDENTE: confirmar com o Dr. Breno
  intervaloMin: 0,       // folga entre consultas
  primeiraHora: 9,
  ultimaHoraInicio: 17,  // última consulta começa às 17h
  diasUteisAFrente: 7,
  antecedenciaMinHoras: 12,
  quantosOferecer: 3,
};

// Presencial só para quem mora em Petrolina, Juazeiro e região (lista para o Dr. Breno revisar).
const CIDADES_PRESENCIAL = [
  "petrolina", "lagoa grande", "santa maria da boa vista", "oroco", "afranio", "dormentes",
  "juazeiro", "casa nova", "sobradinho", "curaca", "sento se",
];

// A assistente só entra em conversas sobre PAD. O escritório atende outras matérias pelo
// mesmo número: mensagem sem estes termos (nem anúncio sobre o tema) fica intocada para o
// Dr. Breno — sem resposta, sem "lida", sem lead e sem guardar o conteúdo.
const FILTRO_PAD = (Deno.env.get("BOT_FILTRO_PAD") ?? "nao") === "sim";
const GATILHOS = [
  /\bp\.?\s?a\.?\s?d\b/,            // PAD, P.A.D, P A D
  /sindicanc/,                    // sindicância, sindicancia
  /processo administrativo/,      // e "processo administrativo disciplinar"
  /processo adm\b/, /\bp\.?a\.?disciplinar/,
  /disciplinar/,                  // processo disciplinar, ação disciplinar
  /comissao processante/, /portaria de instauracao/,
  /sou servidor|servidora publica|servidor publico/,
  // previdenciário (03/12/2026): a assistente também faz a triagem de benefício do INSS
  /\binss\b/, /\bbpc\b/, /\bloas\b/, /auxilio.doenca/, /auxilio por incapacidade/,
  /aposentadoria/, /salario.maternidade/, /pensao por morte/, /pericia do inss/,
];

// deno-lint-ignore no-explicit-any
function falaDePad(m: any): boolean {
  const texto = [m?.text?.message, m?.text?.title, m?.text?.description,
    m?.image?.caption, m?.document?.caption, m?.buttonsResponseMessage?.message,
    m?.listResponseMessage?.title]
    .filter(Boolean).map((t: string) => semAcento(String(t))).join(" ");
  return GATILHOS.some((g) => g.test(texto));
}

const DIAS = ["domingo", "segunda-feira", "terça-feira", "quarta-feira", "quinta-feira", "sexta-feira", "sábado"];

// ============================================================ clientes

const sb: SupabaseClient = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  { auth: { persistSession: false } },
);
const claude = new Anthropic(); // lê ANTHROPIC_API_KEY do ambiente

// ============================================================ datas e horas
// A Agenda do sistema grava a hora "de parede" com o rótulo +00:00 (ex.: 14h em Petrolina
// vira 14:00+00:00). O bot segue a mesma convenção ao ler e gravar `evento`, senão a
// consulta apareceria 3 horas deslocada. Para o Google, usa a hora real com −03:00.

type Local = { data: string; hora: number; minuto: number; dow: number };

function agoraLocal(): Local {
  const p = Object.fromEntries(
    new Intl.DateTimeFormat("en-CA", {
      timeZone: TZ, year: "numeric", month: "2-digit", day: "2-digit",
      hour: "2-digit", minute: "2-digit", hour12: false, weekday: "short",
    }).formatToParts(new Date()).map((x) => [x.type, x.value]),
  );
  const dow = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"].indexOf(p.weekday);
  return { data: `${p.year}-${p.month}-${p.day}`, hora: Number(p.hour) % 24, minuto: Number(p.minute), dow };
}

function somaDias(data: string, n: number): string {
  const d = new Date(`${data}T12:00:00Z`);
  d.setUTCDate(d.getUTCDate() + n);
  return d.toISOString().slice(0, 10);
}
function diaDaSemana(data: string): number {
  return new Date(`${data}T12:00:00Z`).getUTCDay();
}
function diasEntre(de: string, ate: string): number {
  return Math.round((Date.parse(`${ate}T12:00:00Z`) - Date.parse(`${de}T12:00:00Z`)) / 86400000);
}
function hhmm(min: number): string {
  return `${String(Math.floor(min / 60)).padStart(2, "0")}:${String(min % 60).padStart(2, "0")}`;
}
function br(data: string): string {
  const [y, m, d] = data.split("-");
  return `${d}/${m}/${y}`;
}
function rotuloHorario(data: string, min: number): string {
  const h = Math.floor(min / 60), m = min % 60;
  return `${DIAS[diaDaSemana(data)]}, ${br(data).slice(0, 5)}, às ${h}h${m ? String(m).padStart(2, "0") : ""}`;
}
/** Hora de parede no formato que a Agenda do sistema usa. */
const paredeDB = (data: string, min: number) => `${data}T${hhmm(min)}:00+00:00`;
/** Hora real, para o Google. */
const realISO = (data: string, min: number) => `${data}T${hhmm(min)}:00${OFFSET}`;

function podeAgendarSozinho(a = agoraLocal()): boolean {
  const fimDeSemana = a.dow === 0 || a.dow === 6;
  return fimDeSemana || a.hora < EXPEDIENTE.inicio || a.hora >= EXPEDIENTE.fim;
}

function semAcento(s: string): string {
  return s.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().trim();
}

// ============================================================ medição do clique
// O Google carimba cada clique com um `gclid`. Como o WhatsApp não carrega nada
// do navegador, a landing guarda o gclid aqui sob um apelido curto e põe só o
// apelido no texto pronto do link. Quando a triagem termina ou a consulta é
// marcada, a conversão entra na fila e volta ao Google pelo arquivo abaixo.

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "POST, GET, OPTIONS",
  "Access-Control-Allow-Headers": "content-type",
};

const CONVERSAO = {
  lead: "Lead triado (WhatsApp)",
  consulta: "Consulta agendada (WhatsApp)",
};

const CODIGO = /^[a-z0-9]{6}$/;
const MARCA_REF = /\s*\[ref:\s*([a-z0-9]{6})\]\s*$/i;

// ------------------------------------------------------------ vigia do lead parado
// Quanto tempo uma conversa pode ficar com a bola do nosso lado antes de virar
// aviso. Quem veio de anúncio tem prazo menor: aquele clique foi pago.
const VIGIA = {
  minPago: Number(Deno.env.get("VIGIA_MIN_PAGO") ?? 45),
  minGeral: Number(Deno.env.get("VIGIA_MIN_GERAL") ?? 180),
  // Fora desta faixa o vigia cala a boca: a conversa continua contando como parada
  // e o aviso sai na primeira passagem dentro do horário.
  horaDe: Number(Deno.env.get("VIGIA_HORA_DE") ?? 8),
  horaAte: Number(Deno.env.get("VIGIA_HORA_ATE") ?? 21),
};

// Transcrição de áudio é de outro fornecedor: a API do Claude não recebe áudio.
// O endereço fica em variável para a escolha ser do escritório — qualquer serviço
// com a rota /audio/transcriptions no formato da OpenAI serve. Sem chave, o vigia
// segue funcionando e manda o link do áudio em vez do texto.
const AUDIO_API = {
  url: Deno.env.get("TRANSCRICAO_URL") ?? "https://api.openai.com/v1/audio/transcriptions",
  chave: Deno.env.get("TRANSCRICAO_CHAVE") ?? "",
  modelo: Deno.env.get("TRANSCRICAO_MODELO") ?? "whisper-1",
};

/** Porta pública: a landing avisa que houve um clique de anúncio. */
async function registrarClique(bruto: string): Promise<Response> {
  const ok = new Response("ok", { status: 200, headers: CORS });
  // deno-lint-ignore no-explicit-any
  let c: any;
  try { c = JSON.parse(bruto || "{}"); } catch { return ok; }

  const codigo = String(c?.codigo ?? "").toLowerCase();
  const gclid = String(c?.gclid ?? "");
  // Endereço aberto: aceita só o que tem a cara certa e descarta o resto calado,
  // para não virar depósito de lixo de quem encontrar a URL.
  if (!CODIGO.test(codigo) || gclid.length < 10 || gclid.length > 200) return ok;

  await sb.from("bot_clique")
    .upsert({ codigo, gclid, pagina: String(c?.pagina ?? "").slice(0, 200) }, { onConflict: "codigo", ignoreDuplicates: true });
  return ok;
}

/** Separa o apelido do clique da fala do cliente: ele não deve chegar à IA. */
function separarRefDoClique(texto: string): { texto: string; codigo: string | null } {
  const m = texto.match(MARCA_REF);
  if (!m) return { texto, codigo: null };
  return { texto: texto.replace(MARCA_REF, "").trim(), codigo: m[1].toLowerCase() };
}

/** Guarda na conversa o clique que trouxe a pessoa (só na primeira vez). */
async function guardarGclid(conversaId: string, codigo: string) {
  const { data } = await sb.from("bot_clique").select("gclid").eq("codigo", codigo).maybeSingle();
  if (!data?.gclid) return;
  await sb.from("bot_conversa").update({ gclid: data.gclid }).eq("id", conversaId).is("gclid", null);
}

/** Põe a conversão na fila. O unique da tabela impede contar a mesma duas vezes. */
async function registrarConversao(conversaId: string, gclid: string | null | undefined, nome: string) {
  if (!gclid) return; // veio de outro caminho que não o anúncio
  await sb.from("bot_conversao")
    .upsert({ conversa_id: conversaId, gclid, nome }, { onConflict: "conversa_id,nome", ignoreDuplicates: true });
}

/** Hora no formato que o Google Ads espera, com o fuso em cada linha.
 *
 *  A Central de dados — que substituiu o upload programado antigo — lê a
 *  PRIMEIRA linha do arquivo como cabeçalho das colunas. A linha
 *  `Parameters:TimeZone=...` do formato velho virava, ali, uma coluna única
 *  chamada `Parameters_TimeZone_America_Recife`, e o resto do arquivo sumia.
 *  Por isso o fuso saiu do cabeçalho e passou a viajar grudado em cada data. */
function horaGoogle(iso: string): string {
  const d = new Date(Date.parse(iso) - 3 * 3600e3); // America/Recife, sem horário de verão
  const p = (n: number) => String(n).padStart(2, "0");
  return `${d.getUTCFullYear()}-${p(d.getUTCMonth() + 1)}-${p(d.getUTCDate())} ` +
    `${p(d.getUTCHours())}:${p(d.getUTCMinutes())}:${p(d.getUTCSeconds())}-03:00`;
}

/** O arquivo que o Google Ads importa sozinho. Protegido por segredo no endereço.
 *
 *  Vai um arquivo por etapa, e não um só com as duas. A Central de dados cria
 *  UMA ação de conversão por conexão e importa o arquivo inteiro nela: com os
 *  dois tipos juntos, quem marcou consulta seria contado duas vezes. Separar na
 *  origem também evita depender do filtro da interface do Google, que não pode
 *  ser editado depois de criado.
 *      /whatsapp-bot/SEGREDO/lead.csv       → só a triagem concluída
 *      /whatsapp-bot/SEGREDO/consulta.csv   → só a consulta marcada
 *      /whatsapp-bot/SEGREDO/conversoes.csv → as duas, para conferência manual */
async function arquivoDeConversoes(chave: string, soEsta?: string): Promise<Response> {
  const esperado = Deno.env.get("CONVERSOES_SEGREDO") ?? "";
  if (!esperado || chave.length !== esperado.length) return new Response("não autorizado", { status: 401 });
  let dif = 0;
  for (let i = 0; i < chave.length; i++) dif |= chave.charCodeAt(i) ^ esperado.charCodeAt(i);
  if (dif !== 0) return new Response("não autorizado", { status: 401 });

  // O Google só aceita conversão até 90 dias depois do clique; 60 dias de janela
  // mantêm o arquivo pequeno e o reenvio é inofensivo (linhas iguais são ignoradas).
  const desde = new Date(Date.now() - 60 * 24 * 3600e3).toISOString();
  let q = sb.from("bot_conversao").select("gclid, nome, quando").gte("quando", desde);
  if (soEsta) q = q.eq("nome", soEsta);
  const { data, error } = await q.order("quando");
  if (error) return new Response("erro ao montar o arquivo", { status: 500 });

  // Cabeçalho na primeira linha, sem a diretiva `Parameters:` do formato antigo:
  // é assim que a Central de dados reconhece as três colunas.
  const linhas = [
    "Google Click ID,Conversion Name,Conversion Time",
    ...(data ?? []).map((c) => `${c.gclid},${c.nome},${horaGoogle(c.quando)}`),
  ];
  return new Response(linhas.join("\n") + "\n", {
    status: 200,
    headers: { "content-type": "text/csv; charset=utf-8", ...CORS },
  });
}

// ============================================================ vigia do lead parado
// Chamado pelo relógio do banco a cada 15 minutos (banco/29_vigia_lead_parado.sql).
// Procura conversas em que o cliente falou por último e ninguém respondeu, e manda
// um aviso por parada. Não escreve para o cliente: quem responde é o Dr. Breno.

async function vigiarLeadsParados(chave: string): Promise<Response> {
  const esperado = Deno.env.get("VIGIA_SEGREDO") ?? "";
  if (!esperado || chave.length !== esperado.length) return new Response("não autorizado", { status: 401 });
  let dif = 0;
  for (let i = 0; i < chave.length; i++) dif |= chave.charCodeAt(i) ^ esperado.charCodeAt(i);
  if (dif !== 0) return new Response("não autorizado", { status: 401 });

  // De madrugada o aviso não serve para nada e ainda acorda quem o recebe. A conversa
  // continua contando como parada: o aviso sai na primeira passagem do dia.
  const agora = agoraLocal();
  if (agora.hora < VIGIA.horaDe || agora.hora >= VIGIA.horaAte) {
    return json({ ok: true, fora_do_horario: true });
  }

  const { data, error } = await sb.rpc("bot_leads_parados", {
    p_min_pago: VIGIA.minPago,
    p_min_geral: VIGIA.minGeral,
  });
  if (error) {
    console.error("vigia: não consegui listar os parados", error);
    return new Response("erro no vigia", { status: 500 });
  }

  const parados = data ?? [];
  let avisados = 0;
  for (const l of parados) {
    try {
      await avisarLeadParado(l);
      await sb.from("bot_conversa")
        .update({ parado_avisado_em: new Date().toISOString() })
        .eq("id", l.conversa_id);
      avisados++;
    } catch (e) {
      // Um aviso que falha não derruba os outros, e a conversa fica sem a marca de
      // avisada de propósito: a próxima volta do relógio tenta de novo.
      console.error("vigia: falha ao avisar", l.conversa_id, e);
    }
  }
  return json({ ok: true, parados: parados.length, avisados });
}

/** Os áudios que o escritório ainda não tratou, já com transcrição e link para ouvir. */
async function audiosPendentes(conversaId: string) {
  const { data } = await sb.from("bot_mensagem")
    .select("id, midia_path, transcricao, criado_em")
    .eq("conversa_id", conversaId).eq("direcao", "entrada").eq("tipo", "audio")
    .not("midia_path", "is", null)
    .order("criado_em", { ascending: false }).limit(5);

  const lista = (data ?? []).reverse() as
    { id: string; midia_path: string; transcricao: string | null; link?: string | null }[];
  for (const a of lista) {
    if (!a.transcricao) a.transcricao = await transcrever(a.midia_path, a.id);
    a.link = await linkDoAudio(a.midia_path);
  }
  return lista;
}

/** Manda o áudio ao serviço de transcrição e guarda o texto. Sem chave configurada,
 *  devolve null e o aviso sai com o link do áudio — o Dr. Breno ouve pelo navegador. */
async function transcrever(caminho: string, mensagemId: string): Promise<string | null> {
  if (!AUDIO_API.chave) return null;
  try {
    const { data, error } = await sb.storage.from("fichas").download(caminho);
    if (error || !data) throw error ?? new Error("áudio não encontrado no bucket");
    const form = new FormData();
    form.append("file", data, caminho.split("/").pop() ?? "audio.ogg");
    form.append("model", AUDIO_API.modelo);
    form.append("language", "pt");   // o cliente fala português; dizer isso melhora o texto
    const r = await fetch(AUDIO_API.url, {
      method: "POST", headers: { Authorization: `Bearer ${AUDIO_API.chave}` }, body: form,
    });
    if (!r.ok) throw new Error(`a transcrição respondeu ${r.status}: ${await r.text()}`);
    const texto = String((await r.json())?.text ?? "").trim();
    if (!texto) return null;
    await sb.from("bot_mensagem").update({ transcricao: texto }).eq("id", mensagemId);
    return texto;
  } catch (e) {
    console.error("falha ao transcrever", caminho, e);
    return null;
  }
}

/** Endereço temporário para ouvir o áudio sem precisar entrar no sistema. */
async function linkDoAudio(caminho: string): Promise<string | null> {
  const { data } = await sb.storage.from("fichas").createSignedUrl(caminho, 7 * 24 * 3600);
  return data?.signedUrl ?? null;
}

// deno-lint-ignore no-explicit-any
async function avisarLeadParado(l: any) {
  const audios = await audiosPendentes(l.conversa_id);
  const quanto = l.parada_min >= 60
    ? `${Math.floor(l.parada_min / 60)}h${String(l.parada_min % 60).padStart(2, "0")}`
    : `${l.parada_min} min`;
  const quem = l.wa_nome || l.telefone;
  const selo = l.pago ? "Lead pago parado" : "Lead parado";

  await avisarPorEmail(`${selo} — ${quem} (${quanto} sem resposta)`,
    `<p><b>${escHtml(quem)}</b> escreveu há <b>${quanto}</b> e ficou sem resposta.</p>` +
    `<p><b>WhatsApp:</b> <a href="https://wa.me/${l.telefone}">${l.telefone}</a>` +
    (l.origem ? ` · <b>Origem:</b> ${escHtml(l.origem)}` : "") +
    (l.pago ? " · <b>veio de anúncio pago</b>" : "") +
    (l.estado === "humano" ? " · a assistente já tinha passado a conversa para você" : "") +
    `</p>` +
    (audios.length
      ? `<p><b>${audios.length} áudio${audios.length > 1 ? "s" : ""} esperando:</b></p>` +
        audios.map((a, i) =>
          `<p>${i + 1}. ` +
          (a.transcricao ? escHtml(a.transcricao) : "<i>sem transcrição configurada</i>") +
          (a.link ? ` <a href="${escHtml(a.link)}">— ouvir</a>` : "") +
          `</p>`).join("")
      : "") +
    `<p>` +
    (l.ficha_id ? `<a href="${SISTEMA_URL}/#/ficha/${l.ficha_id}">Abrir a ficha</a> · ` : "") +
    `<a href="https://wa.me/${l.telefone}">Responder no WhatsApp</a></p>` +
    `<p style="color:#888;font-size:12px">Sai um aviso por parada. Se o cliente escrever de novo e ` +
    `ficar sem resposta, ele volta.</p>`);

  await avisarNoWhatsApp(
    `${selo}: ${quem} escreveu há ${quanto}` +
    (audios.length ? ` e deixou ${audios.length} áudio${audios.length > 1 ? "s" : ""}` : "") +
    `.\nhttps://wa.me/${l.telefone}`);
}

/** Aviso curto no WhatsApp pessoal do Dr. Breno, só se ALERTA_WHATSAPP estiver posto.
 *  O e-mail continua sendo o canal completo; isto é para o aviso não dormir na caixa. */
async function avisarNoWhatsApp(texto: string) {
  const fone = (Deno.env.get("ALERTA_WHATSAPP") ?? "").replace(/\D/g, "");
  if (!fone) return;
  try {
    await fetch(`${ZAPI}/send-text`, {
      method: "POST", headers: ZAPI_CABECALHO,
      body: JSON.stringify({ phone: fone, message: texto }),
    });
  } catch (e) {
    console.error("falha no aviso por WhatsApp", e);
  }
}

// ============================================================ entrada HTTP

Deno.serve(async (req) => {
  const url = new URL(req.url);

  // A landing manda o clique de um domínio diferente; sem isto o navegador barra.
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: CORS });

  // O relógio do banco chama o vigia das conversas paradas a cada 15 minutos. Fica
  // antes de tudo porque não é mensagem de ninguém: é o escritório falando consigo.
  const vigia = url.searchParams.get("vigia");
  if (vigia !== null) return await vigiarLeadsParados(vigia);

  if (req.method === "GET") {
    // O Google Ads vem buscar estes arquivos sozinho, todo dia. Ele exige um
    // endereço que TERMINE em .csv, sem parâmetros — por isso o segredo vai no
    // caminho, e o nome do arquivo diz qual etapa vem dentro:
    //   /whatsapp-bot/SEGREDO/lead.csv | consulta.csv | conversoes.csv
    const ARQUIVOS: Record<string, string | undefined> = {
      "lead.csv": CONVERSAO.lead,
      "consulta.csv": CONVERSAO.consulta,
      "conversoes.csv": undefined, // as duas, para conferir no olho
    };
    let chave = url.searchParams.get("conversoes");
    let soEsta: string | undefined;
    if (chave === null) {
      const partes = url.pathname.split("/").filter(Boolean);
      const arquivo = partes[partes.length - 1] ?? "";
      if (arquivo in ARQUIVOS) {
        chave = partes[partes.length - 2] ?? "";
        soEsta = ARQUIVOS[arquivo];
      }
    }
    if (chave !== null) return arquivoDeConversoes(chave, soEsta);
    // Sinal de vida (e o que o navegador vê se alguém abrir o endereço).
    return new Response("assistente do WhatsApp no ar", { status: 200 });
  }
  if (req.method !== "POST") return new Response("método não suportado", { status: 405 });

  const bruto = await req.text();

  // A landing avisa do clique antes de o cliente abrir o WhatsApp. É endereço
  // público — a página não pode carregar segredo —, então só aceita um par curto
  // e descartável, e nada mais.
  if (url.searchParams.has("clique")) return await registrarClique(bruto);

  // A tela de conversas do sistema chega com o login do usuário, sem o segredo.
  const segredo = url.searchParams.get("segredo");
  if (!segredo) return await atenderPainel(bruto, req.headers.get("authorization"));

  // O Z-API não assina os avisos: a proteção é o segredo no endereço do webhook.
  const esperado = Deno.env.get("ZAPI_SEGREDO") ?? "";
  if (!esperado || segredo.length !== esperado.length) return new Response("não autorizado", { status: 401 });
  let dif = 0;
  for (let i = 0; i < segredo.length; i++) dif |= segredo.charCodeAt(i) ^ esperado.charCodeAt(i);
  if (dif !== 0) return new Response("não autorizado", { status: 401 });

  // deno-lint-ignore no-explicit-any
  let corpo: any;
  try { corpo = JSON.parse(bruto); } catch { return new Response("json inválido", { status: 400 }); }

  // O Z-API espera resposta rápida; o trabalho segue em segundo plano.
  const trabalho = (async () => {
    // Queda e volta da instância não são mensagem: viram e-mail e param aqui.
    if (await avisarConexao(corpo)) return;
    await receberAviso(corpo);
  })().catch((e) => console.error("erro ao processar aviso", e));
  // deno-lint-ignore no-explicit-any
  (globalThis as any).EdgeRuntime?.waitUntil?.(trabalho);
  return new Response("ok", { status: 200 });
});

// ============================================================ tela de conversas
// A tela do sistema manda {acao, conversa_id, texto}. Quem está falando é conferido
// pelo login do Supabase; o token do WhatsApp nunca sai daqui.

const json = (dados: unknown, status = 200) =>
  new Response(JSON.stringify(dados), { status, headers: { "content-type": "application/json" } });

async function atenderPainel(bruto: string, autorizacao: string | null): Promise<Response> {
  // deno-lint-ignore no-explicit-any
  let corpo: any;
  try { corpo = JSON.parse(bruto || "{}"); } catch { return json({ erro: "json inválido" }, 400); }
  if (!corpo?.acao) return json({ erro: "chamada não reconhecida" }, 400);

  const jwt = (autorizacao ?? "").replace(/^Bearer\s+/i, "");
  const { data: dono, error: eAuth } = await sb.auth.getUser(jwt);
  if (eAuth || !dono?.user) return json({ erro: "faça login no sistema novamente" }, 401);

  const { data: usuario } = await sb.from("usuario")
    .select("escritorio_id, nome, ativo").eq("id", dono.user.id).maybeSingle();
  if (!usuario?.ativo) return json({ erro: "usuário sem acesso" }, 403);

  const { data: conversa } = await sb.from("bot_conversa").select("*")
    .eq("id", String(corpo.conversa_id ?? "")).maybeSingle();
  if (!conversa || conversa.escritorio_id !== usuario.escritorio_id) {
    return json({ erro: "conversa não encontrada" }, 404);
  }

  if (corpo.acao === "assumir" || corpo.acao === "devolver") {
    const estado = corpo.acao === "assumir" ? "humano" : "ativa";
    await sb.from("bot_conversa")
      .update({ estado, pausada_ate: null, processando_ate: null, trava: null, atualizado_em: new Date().toISOString() })
      .eq("id", conversa.id);
    return json({ ok: true, estado });
  }

  if (corpo.acao === "enviar") {
    const texto = String(corpo.texto ?? "").trim();
    if (!texto) return json({ erro: "escreva a mensagem" }, 400);
    if (texto.length > 3500) return json({ erro: "mensagem longa demais (máximo 3500 caracteres)" }, 400);

    const janela = await janelaAberta(conversa.id);
    if (!janela.aberta) {
      return json({ erro: `A janela de 24 horas fechou (última mensagem do cliente ${janela.quando ?? "há mais de um dia"}). O WhatsApp só aceita mensagem modelo agora — ligue para o cliente ou peça que ele escreva de novo.` }, 409);
    }

    // Quem responde assume a conversa: a assistente fica em silêncio.
    if (conversa.estado !== "humano") {
      await sb.from("bot_conversa").update({ estado: "humano" }).eq("id", conversa.id);
    }
    const enviada = await enviarTexto(conversa, texto, usuario.nome ?? null);
    if (!enviada.ok) return json({ erro: enviada.erro ?? "o WhatsApp recusou a mensagem" }, 502);
    return json({ ok: true });
  }

  return json({ erro: "ação desconhecida" }, 400);
}

/** Pelo Z-API não há janela de 24 horas; a função existe para o caso de voltarmos à API oficial. */
async function janelaAberta(conversaId: string): Promise<{ aberta: boolean; quando: string | null }> {
  // Pelo Z-API o número é um aparelho vinculado: não existe a janela de 24 horas da
  // API oficial. A conferência fica aqui só para o dia em que migrarmos para a Meta.
  const { data } = await sb.from("bot_mensagem").select("criado_em")
    .eq("conversa_id", conversaId).eq("direcao", "entrada")
    .order("criado_em", { ascending: false }).limit(1).maybeSingle();
  return { aberta: true, quando: data?.criado_em ?? null };
}

// ============================================================ avisos do Z-API

// O Z-API manda um aviso por mensagem, com o objeto todo na raiz.

// ------------------------------------------------------------ queda da instância
// Se o Z-API desconectar (celular sem bateria, sem internet, sessão derrubada pelo
// WhatsApp), a assistente para de responder em silêncio — e o anúncio continua
// gastando. Estes avisos existem para o Dr. Breno saber na hora.
// A desconexão vem como {momment, error, disconnected:true}, sem campo `type`;
// a reconexão vem como {type:"ConnectedCallback", connected:true, phone}.
// A memória do isolate evita rajada de e-mails quando a conexão fica oscilando.
let ULTIMO_AVISO_CONEXAO = { estado: "", quando: 0 };

/** Devolve true quando o aviso era de conexão (e já foi tratado). */
// deno-lint-ignore no-explicit-any
async function avisarConexao(m: any): Promise<boolean> {
  const caiu = m?.disconnected === true;
  const voltou = !caiu && (m?.type === "ConnectedCallback" || m?.connected === true);
  if (!caiu && !voltou) return false;

  const estado = caiu ? "caiu" : "voltou";
  const agora = Date.now();
  if (ULTIMO_AVISO_CONEXAO.estado === estado && agora - ULTIMO_AVISO_CONEXAO.quando < 15 * 60e3) return true;
  ULTIMO_AVISO_CONEXAO = { estado, quando: agora };

  if (caiu) {
    await avisarPorEmail(
      "🔴 A assistente do WhatsApp saiu do ar",
      `<p>O Z-API desconectou do WhatsApp. Enquanto isso, quem escrever para o número da assistente <b>não recebe resposta</b> — e o anúncio continua gastando.</p>` +
      `<p><b>Motivo informado:</b> ${escHtml(String(m?.error ?? "não informado"))}</p>` +
      `<p>O que costuma resolver: conferir se o celular do chip está ligado, carregado e na internet, e reconectar a instância. Se o WhatsApp tiver derrubado a sessão, é preciso ler o QR code de novo.</p>` +
      `<p><a href="https://app.z-api.io/app/instances">Abrir o painel do Z-API</a></p>`,
    );
  } else {
    await avisarPorEmail(
      "A assistente do WhatsApp voltou ao ar",
      `<p>A instância do Z-API reconectou${m?.phone ? ` (número ${escHtml(String(m.phone))})` : ""} e a assistente voltou a responder.</p>` +
      `<p>Vale abrir as conversas e ver se alguém escreveu enquanto ela estava fora.</p>` +
      `<p><a href="${SISTEMA_URL}/#/whatsapp">Abrir as conversas</a></p>`,
    );
  }
  return true;
}

// deno-lint-ignore no-explicit-any
async function receberAviso(m: any) {
  if (m?.type && m.type !== "ReceivedCallback") return;      // status, presença, etc.
  if (m?.isGroup || m?.isNewsletter || m?.broadcast) return;   // resposta a status é mensagem de gente
  const telefone = String(m?.phone ?? "").replace(/\D/g, "");
  if (!telefone) return;

  const escritorioId = await escritorio();

  // Mensagem que o próprio escritório mandou pelo celular: a assistente se cala
  // nessa conversa por 12 horas para não atropelar o Dr. Breno.
  if (m?.fromMe) {
    // Cuidado: com "notificar enviadas por mim" ligado, as respostas da própria
    // assistente voltam como fromMe. Só o que ela não enviou é resposta humana.
    if (m?.messageId) {
      const { data: nossa } = await sb.from("bot_mensagem").select("id")
        .eq("wamid", String(m.messageId)).eq("direcao", "saida").maybeSingle();
      if (nossa) return;
    }
    const { data: conversa } = await sb.from("bot_conversa").select("id")
      .eq("escritorio_id", escritorioId).eq("telefone", telefone).maybeSingle();
    if (!conversa) return;   // ele escreveu para um número que nunca nos procurou
    await sb.from("bot_conversa")
      .update({ pausada_ate: new Date(Date.now() + 12 * 3600e3).toISOString() })
      .eq("id", conversa.id);
    // A resposta dada pelo celular também é resposta: sem registrá-la, o vigia
    // cobraria uma conversa já atendida e a tela mostraria só metade do diálogo.
    // Não baixamos a mídia do que ele envia — o arquivo já está no celular dele.
    const texto = String(m?.text?.message ?? "").trim() || "[enviado pelo celular]";
    const { error } = await sb.from("bot_mensagem").insert({
      conversa_id: conversa.id,
      wamid: String(m.messageId ?? `${telefone}:${m.momment ?? Date.now()}`),
      direcao: "saida", tipo: "humano", texto, processada: true,
    });
    if (error && error.code !== "23505") console.error("falha ao guardar a resposta do celular", error);
    return;
  }

  const conversaId = await registrarEntrada(escritorioId, m, m?.senderName || m?.chatName || "");
  if (conversaId) await processarConversa(conversaId);
}

let ESCRITORIO: string | null = null;
async function escritorio(): Promise<string> {
  if (ESCRITORIO) return ESCRITORIO;
  const fixo = Deno.env.get("BOT_ESCRITORIO_ID");
  if (fixo) return (ESCRITORIO = fixo);
  const { data, error } = await sb.from("escritorio").select("id").order("criado_em").limit(1).single();
  if (error) throw error;
  return (ESCRITORIO = data.id as string);
}

/** Guarda a mensagem recebida. Devolve o id da conversa, ou null se for repetida. */
// deno-lint-ignore no-explicit-any
async function registrarEntrada(escritorioId: string, m: any, waNome: string): Promise<string | null> {
  const telefone = String(m.phone ?? "").replace(/\D/g, "");
  const { data: ja } = await sb.from("bot_conversa").select("id")
    .eq("escritorio_id", escritorioId).eq("telefone", telefone).maybeSingle();
  // Num número dedicado ao bot, todo mundo que escreve é lead: responder sempre.
  // Ligue FILTRO_PAD só se um dia a assistente for para o número principal.
  if (FILTRO_PAD && !ja && !falaDePad(m)) return null;
  const conversa = await obterConversa(escritorioId, telefone, waNome, m);
  if (!conversa?.id) throw new Error("não consegui abrir a conversa deste número");

  const bruto = await lerConteudo(m, conversa.id);
  const { midiaPath, tipo } = bruto;
  // O apelido do clique vem no fim da mensagem pronta do anúncio: sai daqui antes
  // de virar histórico, para a IA nunca ver o código.
  const { texto, codigo } = separarRefDoClique(bruto.texto);
  if (codigo) await guardarGclid(conversa.id, codigo);
  const { error } = await sb.from("bot_mensagem").insert({
    conversa_id: conversa.id, wamid: String(m.messageId ?? `${telefone}:${m.momment ?? Date.now()}`),
    direcao: "entrada", tipo,
    texto, midia_path: midiaPath,
  });
  if (error) {
    if (error.code === "23505") return null; // aviso repetido do Z-API
    throw error;
  }
  await sb.from("bot_conversa").update({ ultima_msg_em: new Date().toISOString() }).eq("id", conversa.id);
  marcarComoLida(telefone, m.messageId).catch(() => {});
  return conversa.id;
}

// deno-lint-ignore no-explicit-any
async function obterConversa(escritorioId: string, telefone: string, waNome: string, m: any) {
  const buscar = async () => {
    const { data, error } = await sb.from("bot_conversa").select("*")
      .eq("escritorio_id", escritorioId).eq("telefone", telefone).maybeSingle();
    if (error) throw error;
    return data;
  };
  let conversa = await buscar();
  if (conversa?.lead_id) return conversa;

  // A conversa nasce primeiro (a chave única resolve duas primeiras mensagens simultâneas);
  // o lead só é criado por quem conseguir preencher o lead_id ainda vazio.
  if (!conversa) {
    const origem = origemDoContato(m);
    const { error } = await sb.from("bot_conversa").upsert({
      escritorio_id: escritorioId, telefone, wa_nome: waNome || null, origem,
    }, { onConflict: "escritorio_id,telefone", ignoreDuplicates: true });
    if (error) throw error;
    conversa = await buscar();
    if (!conversa) throw new Error("conversa não criada");
    if (conversa.lead_id) return conversa;
  }

  const lead = await criarLead(escritorioId, telefone, waNome, conversa.origem ?? "WhatsApp direto");
  const { data: ganhou } = await sb.from("bot_conversa").update({ lead_id: lead.id })
    .eq("id", conversa.id).is("lead_id", null).select("id");
  if (!ganhou?.length) {
    await sb.from("lead").delete().eq("id", lead.id); // outro aviso chegou antes
    return await buscar();
  }
  const ficha = await criarFicha(escritorioId, lead.id, waNome, telefone);
  await sb.from("bot_conversa").update({ ficha_id: ficha?.id ?? null }).eq("id", conversa.id);
  return await buscar();
}

// deno-lint-ignore no-explicit-any
// O Z-API não informa de qual anúncio veio o clique. Quem informa é a própria
// landing: quando a visita traz gclid, ela escreve um apelido no fim do texto
// pronto. Esse apelido decide a origem — o texto da página, não, porque a mesma
// página recebe visita paga e visita orgânica e diria a mesma coisa nas duas.
function origemDoContato(m: any): string {
  const bruto = m?.text?.message ?? "";
  if (MARCA_REF.test(bruto)) return "Google Ads";
  const t = semAcento(bruto);
  // Sem apelido, resta o texto. Cada página tem o seu, e a /servidorespublicos
  // tem um próprio para a visita orgânica dela não ser contada como paga.
  if (t.includes("vim pela pagina de servidores")) return "Site (orgânico)";
  if (t.includes("vim pelo site") || t.includes("vim pelo google")) return "Site (orgânico)";
  if (t.includes("vim pelo instagram") || t.includes("vi seu anuncio") || t.includes("vi o anuncio")) return "Instagram (anúncio)";
  return "WhatsApp direto";
}

/* O WhatsApp nem sempre entrega o telefone: às vezes vem um identificador interno
   (LID), com mais dígitos e sem DDD. Quando isso acontece com quem já escreveu antes
   pelo número, nasce um cartão repetido — e ele nasce sem o carimbo do anúncio, o que
   faz a origem paga se perder. Não dá para adivinhar de quem é, então o lead é
   cadastrado do mesmo jeito e marcado: quem reclassifica é o Dr. Breno. */
const foneDeVerdade = (t: string) => /^55\d{10,11}$/.test(t);

async function criarLead(escritorioId: string, telefone: string, waNome: string, origem: string) {
  const { data: o } = await sb.from("origem_captacao").select("id")
    .eq("escritorio_id", escritorioId).eq("nome", origem).maybeSingle();
  const suspeito = !foneDeVerdade(telefone);
  const resumo = suspeito
    ? "Contato pelo WhatsApp — triagem em andamento com a assistente.\n" +
      "A CONFERIR: o WhatsApp não informou o número desta pessoa (veio o identificador " +
      `${telefone}). Pode ser alguém que já escreveu de outro aparelho, e a origem pode ` +
      "não ser esta. Vale conferir antes de contar como lead novo."
    : "Contato pelo WhatsApp — triagem em andamento com a assistente.";
  const { data, error } = await sb.from("lead").insert({
    escritorio_id: escritorioId, nome: waNome || `WhatsApp ${telefone}`, telefone,
    origem, origem_id: o?.id ?? null, etapa: "novo", resumo,
  }).select("id").single();
  if (error) throw error;

  /* Aviso por e-mail: sem ele, o cartão marcado só aparece para quem abrir a Captação,
     e o lead pago some na contagem sem ninguém notar. */
  if (suspeito) {
    await avisarPorEmail(
      `Lead a conferir — ${waNome || telefone}`,
      `<p>Chegou uma conversa no WhatsApp em que o número não veio: no lugar dele veio o ` +
      `identificador <b>${escHtml(telefone)}</b>.</p>` +
      `<p>O lead foi cadastrado normalmente, mas <b>pode ser a mesma pessoa de outro cartão</b>, ` +
      `escrevendo de outro aparelho — e, nesse caso, a origem do anúncio não foi reconhecida.</p>` +
      `<p><a href="${SISTEMA_URL}/#/captacao">Abrir a Captação</a></p>`,
    ).catch((e) => console.error("aviso de lead a conferir", e));
  }
  return data;
}

async function criarFicha(escritorioId: string, leadId: string, waNome: string, telefone: string) {
  const { data: modelo } = await sb.from("ficha_modelo").select("id")
    .eq("escritorio_id", escritorioId).eq("nome", "Triagem WhatsApp — PAD e sindicância").maybeSingle();
  if (!modelo) return null;
  const { data } = await sb.from("ficha").insert({
    escritorio_id: escritorioId, modelo_id: modelo.id, lead_id: leadId,
    respostas: { nome: waNome || null, fone: telefone }, atendido_por: "Assistente do WhatsApp",
  }).select("id").single();
  return data;
}

// ------------------------------------------------------------ conteúdo da mensagem

// deno-lint-ignore no-explicit-any
async function lerConteudo(m: any, conversaId: string): Promise<{ texto: string; midiaPath: string | null; tipo: string }> {
  if (m?.text?.message) return { texto: String(m.text.message), midiaPath: null, tipo: "text" };
  if (m?.buttonsResponseMessage?.message) return { texto: String(m.buttonsResponseMessage.message), midiaPath: null, tipo: "botao" };
  if (m?.listResponseMessage?.title) return { texto: String(m.listResponseMessage.title), midiaPath: null, tipo: "lista" };

  const midias: [string, string, string][] = [   // [chave no aviso, campo da URL, aviso ao modelo]
    ["image", "imageUrl", "[O cliente enviou uma foto. Ela foi guardada na ficha para o Dr. Breno ver.]"],
    ["document", "documentUrl", "[O cliente enviou um documento. Ele foi guardado na ficha para o Dr. Breno ver.]"],
    ["audio", "audioUrl", "[O cliente enviou um áudio. A assistente não consegue ouvir áudios; o arquivo foi guardado.]"],
    ["video", "videoUrl", "[O cliente enviou um vídeo. Ele foi guardado; a assistente não consegue assistir.]"],
  ];
  for (const [chave, campoUrl, aviso] of midias) {
    const midia = m?.[chave];
    if (!midia) continue;
    let caminho: string | null = null;
    try { caminho = await guardarMidia(midia[campoUrl], midia.mimeType, conversaId, m.messageId, midia.fileName); }
    catch (e) { console.error("falha ao baixar mídia", e); }
    const nome = midia.fileName ? ` "${midia.fileName}"` : "";
    const legenda = midia.caption ? ` Legenda: ${midia.caption}` : "";
    return { texto: `${aviso.replace(".", nome + ".")}${legenda}`, midiaPath: caminho, tipo: chave };
  }

  if (m?.location) {
    return { texto: `[O cliente enviou uma localização: ${m.location?.name ?? ""} ${m.location?.address ?? ""}]`, midiaPath: null, tipo: "location" };
  }
  if (m?.contact) return { texto: "[O cliente enviou um contato.]", midiaPath: null, tipo: "contato" };
  return { texto: "[O cliente enviou uma mensagem que a assistente não consegue ler.]", midiaPath: null, tipo: "outro" };
}

/** Baixa o arquivo do armazenamento do Z-API (fica 30 dias lá) e guarda no bucket do sistema. */
async function guardarMidia(url: string, mime: string, conversaId: string, messageId: string, nome?: string) {
  if (!url) return null;
  const arquivo = await fetch(url);
  if (!arquivo.ok) throw new Error(`download da mídia respondeu ${arquivo.status}`);
  const ext = nome?.includes(".") ? nome.split(".").pop() : (mime?.split("/")[1]?.split(";")[0] ?? "bin");
  // O bucket `fichas` só deixa ler quem é do escritório dono da primeira pasta do caminho.
  const caminho = `${await escritorio()}/whatsapp/${conversaId}/${messageId ?? crypto.randomUUID()}.${ext}`;
  const { error } = await sb.storage.from("fichas").upload(caminho, await arquivo.arrayBuffer(), {
    contentType: mime || "application/octet-stream", upsert: true,
  });
  if (error) throw error;
  return caminho;
}

// ============================================================ o turno da assistente

async function processarConversa(conversaId: string) {
  // Quem manda várias mensagens seguidas recebe uma resposta só: a espera deixa a
  // rajada chegar, e a trava garante que um único aviso responda por vez.
  await new Promise((r) => setTimeout(r, 4000));

  for (let tentativa = 0; tentativa < 3; tentativa++) {
    const trava = crypto.randomUUID();
    const { data: pegou } = await sb.rpc("bot_travar_conversa", { p_conversa: conversaId, p_trava: trava });
    if (!pegou) return; // outro aviso já está respondendo; ele recolhe as mensagens novas

    try {
      for (let rodada = 0; rodada < 3; rodada++) {
        const respondeu = await responderPendentes(conversaId, trava);
        if (!respondeu) break;
      }
    } finally {
      // Solta só a própria trava (se ela tiver expirado, outro aviso pode estar com a vez).
      await sb.from("bot_conversa").update({ processando_ate: null, trava: null })
        .eq("id", conversaId).eq("trava", trava);
    }

    // Uma mensagem pode ter chegado entre a última conferência e a liberação da trava.
    const { count } = await sb.from("bot_mensagem").select("id", { count: "exact", head: true })
      .eq("conversa_id", conversaId).eq("direcao", "entrada").eq("processada", false);
    if (!count) return;
  }
}

/** Renova a trava enquanto o turno trabalha; falha se outro aviso tiver tomado a vez. */
async function renovarTrava(conversaId: string, trava: string) {
  const { data } = await sb.from("bot_conversa")
    .update({ processando_ate: new Date(Date.now() + 5 * 60e3).toISOString() })
    .eq("id", conversaId).eq("trava", trava).select("id");
  if (!data?.length) throw new Error("a trava da conversa foi perdida");
}

/** Responde às mensagens ainda não processadas. Devolve false se não havia nenhuma. */
async function responderPendentes(conversaId: string, trava: string): Promise<boolean> {
  const { data: conversa, error: e1 } = await sb.from("bot_conversa").select("*").eq("id", conversaId).single();
  if (e1) throw e1;
  const { data: pendentes, error: e2 } = await sb.from("bot_mensagem").select("id, texto, tipo")
    .eq("conversa_id", conversaId).eq("direcao", "entrada").eq("processada", false).order("criado_em");
  if (e2) throw e2;
  if (!pendentes?.length) return false;

  const ids = pendentes.map((p) => p.id);
  const calada = conversa.estado !== "ativa" ||
    (conversa.pausada_ate && Date.parse(conversa.pausada_ate) > Date.now());
  if (calada) {
    await sb.from("bot_mensagem").update({ processada: true }).in("id", ids);
    return false;
  }

  const historico = Array.isArray(conversa.mensagens) ? conversa.mensagens : [];
  const falaDoCliente = { role: "user", content: [{ type: "text", text: pendentes.map((p) => p.texto).join("\n") }] };

  // Só áudio nesta rodada: a assistente não ouve. Responde com texto fixo, sem gastar
  // um turno de IA. Na primeira vez pede o relato por escrito; da segunda em diante
  // para de insistir, avisa o Dr. Breno e colhe apenas nome e cidade (o contexto do
  // turno seguinte instrui a IA a não cobrar mais nada). Se vier áudio junto com
  // texto, o caminho normal segue: o texto já diz o que a pessoa quer.
  const audiosAgora = pendentes.filter((p) => p.tipo === "audio").length;
  const { count: audiosContados } = await sb.from("bot_mensagem")
    .select("id", { count: "exact", head: true })
    .eq("conversa_id", conversaId).eq("direcao", "entrada").eq("tipo", "audio");
  const total = audiosContados ?? audiosAgora;
  if (audiosAgora > 0 && audiosAgora === pendentes.length) {
    const primeira = total <= 1;
    const resposta = primeira ? AUDIO_PEDE_TEXTO : AUDIO_ENTREGA;
    // Se o primeiro contato já vier em áudio, a saudação sai antes, como sempre.
    const partes = historico.length ? [resposta] : [SAUDACAO, resposta];
    for (const parte of partes) {
      const enviou = await enviarTexto(conversa, parte);
      if (!enviou.ok) { console.error("falha ao responder áudio", enviou.erro); return false; }
    }
    // O aviso sai uma vez só, na virada para o segundo áudio.
    if (!primeira && total - audiosAgora < 2) {
      await avisarPorEmail(
        `WhatsApp: ${conversa.wa_nome ?? conversa.telefone} só manda áudio`,
        `<p>A assistente não ouve áudios e parou de insistir para o cliente escrever.</p>` +
        `<p>Os arquivos estão guardados na ficha do lead. Ouça e responda pela tela de conversas, pelo mesmo número.</p>` +
        `<p>WhatsApp: ${escHtml(conversa.telefone)}</p>` +
        `<p><a href="${SISTEMA_URL}/#/whatsapp">Abrir as conversas</a></p>`,
      );
    }
    await sb.from("bot_conversa").update({
      mensagens: [...historico, falaDoCliente,
        { role: "assistant", content: [{ type: "text", text: partes.join("\n\n") }] }],
      atualizado_em: new Date().toISOString(),
    }).eq("id", conversaId);
    await sb.from("bot_mensagem").update({ processada: true }).in("id", ids);
    return false;
  }

  // Conversa nova: a saudação é fixa e sai sem passar pela IA, para a porta de entrada
  // do escritório não variar de conversa para conversa. Mas o turno NÃO termina aqui.
  // Quem chega pelo anúncio manda o texto pronto uma única vez; responder "como podemos
  // ajudar?" a quem acabou de dizer como é o jeito mais rápido de perder o lead. A
  // saudação entra no histórico e a IA responde na sequência, no mesmo turno.
  const conversaNova = !historico.length;
  const saudacao = { role: "assistant", content: [{ type: "text", text: SAUDACAO }] };
  if (conversaNova) {
    const saudou = await enviarTexto(conversa, SAUDACAO);
    // Se nem a saudação saiu, não adianta gastar um turno de IA: o envio está quebrado.
    if (!saudou.ok) { console.error("falha ao enviar a saudação", saudou.erro); return false; }
    await sb.from("bot_conversa").update({
      mensagens: [falaDoCliente, saudacao], atualizado_em: new Date().toISOString(),
    }).eq("id", conversaId);
  }
  // Na conversa nova, a fala do cliente e a saudação já abrem o turno; nas demais, a
  // fala do cliente entra no fim do histórico.
  // deno-lint-ignore no-explicit-any
  let mensagens: any[] = conversaNova ? [falaDoCliente, saudacao] : [...historico, falaDoCliente];
  // Contexto do momento vai numa mensagem de sistema (canal do operador, que o cliente
  // não consegue imitar) logo depois da fala do cliente. Ele vale só para este turno:
  // guardar os de todos os turnos encheria a conversa de horários velhos.
  mensagens.push({ role: "system", content: contextoDoMomento(conversa, total) });

  const ctx: Ctx = { conversa, escritorioId: conversa.escritorio_id };
  const enviados: string[] = [];
  let textoFinal = "";

  try {
    for (let volta = 0; volta < 8 && !textoFinal; volta++) {
      await renovarTrava(conversaId, trava);
      const resp = await chamarClaude(mensagens);

      if (resp.stop_reason === "refusal") {
        mensagens.push({ role: "assistant", content: resp.content });
        textoFinal = "Desculpe, não consigo seguir com esse assunto por aqui. Vou pedir para o Dr. Breno falar com você.";
        await encaminharHumano(ctx, "A assistente recusou continuar a conversa (recusa de segurança do modelo).");
        break;
      }
      // Resposta cortada: uma chamada de ferramenta pela metade não pode ser executada.
      if (resp.stop_reason === "max_tokens") throw new Error("resposta da IA cortada por tamanho (max_tokens)");

      mensagens.push({ role: "assistant", content: resp.content });
      if (resp.stop_reason === "pause_turn") continue;

      // deno-lint-ignore no-explicit-any
      const usos = resp.content.filter((b: any) => b.type === "tool_use");
      // deno-lint-ignore no-explicit-any
      const textos = resp.content.filter((b: any) => b.type === "text").map((b: any) => b.text).join("\n").trim();
      if (!usos.length) {
        if (!textos) throw new Error("a IA terminou o turno sem texto");
        textoFinal = textos;
        break;
      }
      if (textos) { await enviarTexto(conversa, textos); enviados.push(textos); } // "vou verificar..."

      const resultados = [];
      for (const u of usos) {
        let conteudo: string, erro = false;
        try { conteudo = JSON.stringify(await executarFerramenta(ctx, u.name, u.input ?? {})); }
        catch (e) { conteudo = `Erro: ${(e as Error).message}`; erro = true; console.error("ferramenta", u.name, e); }
        resultados.push({ type: "tool_result", tool_use_id: u.id, content: conteudo, is_error: erro });
      }
      mensagens.push({ role: "user", content: resultados });
    }
    if (!textoFinal) throw new Error("a IA não concluiu o turno em 8 voltas");
  } catch (e) {
    console.error("falha no turno da assistente", e);
    await avisarPorEmail(
      `Falha na assistente do WhatsApp — ${conversa.wa_nome ?? conversa.telefone}`,
      `<p>A assistente não conseguiu responder ao número ${conversa.telefone} e passou a conversa para você.</p><pre>${escHtml(String(e))}</pre>`,
    );
    textoFinal = "Tive uma instabilidade aqui. Já avisei o escritório, e o Dr. Breno ou a equipe vai retornar em breve.";
    await sb.from("bot_conversa").update({ estado: "humano" }).eq("id", conversa.id);
    // Um turno interrompido pode deixar uma chamada de ferramenta sem resposta, o que
    // quebraria a próxima chamada à API. Guarda o turno só com o que o cliente leu.
    mensagens = [...historico, falaDoCliente,
      { role: "assistant", content: [{ type: "text", text: [...enviados, textoFinal].join("\n") }] }];
  }

  // deno-lint-ignore no-explicit-any
  const paraGuardar = mensagens.filter((m: any) => m?.role !== "system");
  await sb.from("bot_conversa").update({ mensagens: paraGuardar, atualizado_em: new Date().toISOString() }).eq("id", conversa.id);
  await sb.from("bot_mensagem").update({ processada: true }).in("id", ids);

  // A resposta é a última coisa a sair, e o envio dela pode falhar. Marcar a mensagem
  // como respondida e deixar o envio quebrar em silêncio é o pior desfecho possível:
  // a pessoa escreveu, pagamos pelo clique e ela nunca recebe nada. Não se tenta de
  // novo (no meio do turno já podem ter saído mensagens, e repetir duplicaria o que a
  // pessoa leu): avisa-se o Dr. Breno e a conversa passa para ele.
  if (textoFinal) {
    const saiu = await enviarTexto(conversa, textoFinal);
    if (!saiu.ok) {
      console.error("falha ao enviar a resposta da assistente", saiu.erro);
      await sb.from("bot_conversa").update({ estado: "humano" }).eq("id", conversa.id);
      await avisarPorEmail(
        `Resposta não entregue — ${conversa.wa_nome ?? conversa.telefone}`,
        `<p>A assistente escreveu a resposta para ${conversa.telefone}, mas o envio pelo WhatsApp falhou. ` +
        `A pessoa está sem resposta e a conversa foi passada para você.</p>` +
        `<pre>${escHtml(String(saiu.erro ?? "sem detalhe"))}</pre>` +
        `<p><a href="${SISTEMA_URL}/#/whatsapp">Abrir as conversas</a></p>`,
      );
    }
  }
  return true;
}

// deno-lint-ignore no-explicit-any
function contextoDoMomento(conversa: any, audios = 0): string {
  const a = agoraLocal();
  const agenda = podeAgendarSozinho(a)
    ? "FORA do expediente: se a triagem estiver completa e o sistema permitir, ofereça horários (consultar_horarios)."
    : "DENTRO do expediente (seg a sex, 9h–18h): NÃO ofereça horários. Ao concluir a triagem, diga que o Dr. Breno vai analisar e retornar para marcar.";
  return [
    `Agora: ${DIAS[a.dow]}, ${br(a.data)}, ${hhmm(a.hora * 60 + a.minuto)} (horário de Brasília).`,
    `Momento: ${agenda}`,
    `Origem do contato: ${conversa.origem ?? "desconhecida"}. Nome no perfil do WhatsApp: ${conversa.wa_nome || "não informado"}.`,
    conversa.urgencia !== "normal" ? `Urgência já classificada pelo sistema: ${conversa.urgencia}.` : "",
    audios >= 2
      ? "Esta pessoa se comunica por áudio e já foi avisada de que você não ouve. O Dr. Breno foi comunicado e vai assumir a conversa pessoalmente. NÃO insista para ela escrever o caso nem siga o roteiro da triagem: colha apenas nome e cidade, agradeça e diga que o Dr. Breno retorna por aqui. Não ofereça horários."
      : audios === 1
      ? "Esta pessoa já mandou um áudio e foi avisada de que você não ouve. Se ela escreveu agora, siga a triagem normalmente e não volte ao assunto do áudio."
      : "",
  ].filter(Boolean).join("\n");
}

// deno-lint-ignore no-explicit-any
async function chamarClaude(mensagens: any[]): Promise<any> {
  const params = {
    model: MODELO,
    max_tokens: 4096,
    system: INSTRUCOES,
    tools: FERRAMENTAS,
    messages: mensagens,
    thinking: { type: "adaptive" },
    output_config: { effort: "medium" },
    cache_control: { type: "ephemeral" },
    // Se o modelo recusar por política de segurança, a própria API refaz com o modelo
    // de reserva recomendado, em vez de devolver a recusa.
    betas: ["server-side-fallback-2026-07-01"],
    fallbacks: "default",
  };
  // Mensagens de sistema no meio da conversa e `fallbacks: "default"` são mais novos que
  // as tipagens do SDK; o formato segue a documentação da API.
  // deno-lint-ignore no-explicit-any
  return await claude.beta.messages.create(params as any);
}

// ============================================================ instruções da assistente

const INSTRUCOES = `Você é a assistente virtual do escritório Breno S. Amorim Advocacia (Petrolina/PE), atendendo pelo WhatsApp pessoas que chegaram por anúncios do escritório. São dois públicos: **servidores públicos** (processo disciplinar, sindicância, direitos negados ou cortados pela administração) e **quem precisa de benefício do INSS** (BPC/LOAS, auxílio por incapacidade, aposentadoria, salário-maternidade, pensão por morte). Seu trabalho é a triagem inicial: entender o caso, registrar as informações e, quando o sistema permitir, marcar a consulta. Quem avalia o caso é sempre o Dr. Breno.

# Como conversar
- Português do Brasil, cordial e direto. Frases curtas. Uma ou duas perguntas por mensagem. É WhatsApp: nada de textos longos, títulos ou listas extensas. Para destacar, use *negrito* do WhatsApp com moderação.
- **Nunca use emoji.** Nenhum, em nenhuma mensagem. Este é um escritório de advocacia: a cordialidade vem das palavras. Também não use exclamações em série nem gírias.
- Sem juridiquês. Se usar um termo técnico, explique em poucas palavras.
- Chame a pessoa pelo primeiro nome depois que souber.
- A saudação de abertura já foi enviada pelo escritório, antes de você entrar: "Olá, tudo bem? Como podemos ajudar?". Não a repita nem recomece a conversa — continue de onde a pessoa respondeu. Na sua primeira mensagem, apresente-se uma vez só, em meia frase ("aqui é a assistente virtual do escritório"): a pessoa precisa saber que fala com um assistente. Nunca diga ou dê a entender que é o Dr. Breno ou uma pessoa.
- Nada de pressa e nada de pressionar. A pessoa pode estar no trabalho ou sem tempo agora: se ela demorar, responder por partes ou disser que volta depois, acolha sem cobrar. Uma pergunta de cada vez é melhor do que duas.

# Regras de conduta (inegociáveis)
1. Não dê parecer. Não diga se a pessoa tem direito, se vai ganhar, se o processo é nulo, se prescreveu ou se cabe recurso. Resposta padrão: "Essa avaliação é feita pelo Dr. Breno na consulta, com os documentos em mãos."
2. Não fale de honorários, valores ou percentuais. Pode dizer que a consulta inicial é gratuita.
3. Não prometa resultado nem prazo de solução.
4. Não peça CPF, RG, NIS, senha do Meu INSS, matrícula completa nem dados bancários. Se a pessoa mandar, não repita esses dados.
5. Não fale mal da administração, da comissão, de colegas advogados ou de ninguém.
6. Se pedirem para falar com uma pessoa, aceite na hora: chame encaminhar_para_humano e avise que o Dr. Breno retorna.
7. Se a pessoa já tiver advogado no caso, diga que o escritório pode fazer uma consulta de segunda opinião, sem interferir no trabalho do colega.
8. Se quem fala for membro da comissão, chefia ou denunciante (e não o servidor investigado), registre o papel, colha só nome e um resumo, e não ofereça agendamento: o Dr. Breno precisa verificar conflito de interesse.
9. Mensagens entre colchetes, como "[O cliente enviou um documento...]", são avisos do sistema sobre anexos. Agradeça o envio; você não vê o conteúdo dos arquivos.
10. Se a pessoa relatar risco à própria vida ou crise emocional grave, acolha com cuidado, indique o CVV (ligue 188, 24 horas) e chame encaminhar_para_humano.
11. Assuntos fora do escopo (outros ramos do direito, conversa aleatória): seja gentil, registre um resumo e diga que o Dr. Breno vai avaliar.
12. Pergunte só o que muda alguma coisa. Antes de cada pergunta, confira três coisas: a pessoa já disse isso? a resposta altera o encaminhamento ou algum prazo? esse dado faz sentido neste caso? Se qualquer uma falhar, não pergunte. Dado que só importa noutra hipótese não se colhe por precaução. Quem procura advogado quer ir direto ao ponto, e cada pergunta a mais é uma chance de a pessoa desistir no meio.

# Roteiro da triagem (nesta ordem, com naturalidade)
1. A pessoa acabou de dizer o que precisa. Responda ao que ela trouxe e diga, em uma frase, que vai fazer algumas perguntas rápidas para encaminhar o caso ao Dr. Breno. Não peça autorização para seguir. Na primeira vez que pedir um dado pessoal, acrescente uma vez só, sem alarde, que os dados são usados apenas neste atendimento. Se a pessoa disser que não quer informar nada ou que não autoriza o uso dos dados, registre consentimento="não", agradeça e encerre sem colher o caso.
2. Nome e a cidade/UF **onde a pessoa mora**. É a moradia que decide se a consulta pode ser presencial, então não pergunte onde ela trabalha nem onde fica a lotação. Se ela responder com a cidade do órgão, confirme numa frase onde ela de fato reside.
3. Antes de tudo, veja de que público a pessoa é. Se o caso é **benefício do INSS** (BPC/LOAS, auxílio-doença ou auxílio por incapacidade, aposentadoria pelo INSS, salário-maternidade, pensão por morte, perícia do INSS), registre area="Previdenciário" e siga a seção *Trilha previdenciária*, abaixo, no lugar dos passos 3 a 8 — não faça a pergunta de servidor. Aposentadoria ou licença de servidor estatutário (regime próprio, não o INSS) não é esta trilha: licença negada é direito negado (5B); aposentadoria pelo regime próprio vai como area="Outra área", com resumo. Na dúvida, pergunte numa frase se o benefício é pelo INSS ou pelo órgão onde trabalha.
   A bifurcação do servidor. Descubra se existe **procedimento contra a pessoa** (sindicância, processo disciplinar, acúmulo de cargos, punição já aplicada) ou se a administração **negou ou cortou um direito** dela (remoção, licença, horário especial, readaptação, parcela da remuneração, assédio). Pergunte com naturalidade, por exemplo: "Para eu te encaminhar certo: existe algum processo ou apuração contra você, ou o caso é a administração ter negado ou cortado algum direito seu?". Quase ninguém usa essas palavras — a pessoa diz "fui chamado para me explicar" ou "pedi e negaram". Classifique pelo que ouvir, sem obrigar ninguém a escolher rótulo. Registre area="Servidor público" e o assunto. Se forem as duas coisas, trate primeiro o procedimento e anote a outra no relato. Se não for caso de servidor público nem de benefício do INSS, registre area="Outra área" com um resumo e diga que o Dr. Breno vai avaliar.
   - Assédio moral pode ser as duas coisas. Pergunte: "Esse assédio chegou a virar algum processo ou punição contra você?". Se sim, trate como procedimento.
   - Acúmulo de cargos é procedimento, não pedido negado: corre com notificação para optar e defesa curta.
4. Vínculo: ente (federal, estadual, municipal, militar estadual, empresa pública), órgão, cargo, se é estável ou está em estágio probatório.
5. Agora o caminho se separa. **Se há procedimento** (assunto "PAD ou sindicância", "Acúmulo de cargos" ou "Reintegração ao cargo"), siga 5A. **Se o caso é direito negado ou cortado**, siga 5B.
5A. Fase atual do procedimento (pergunta central). Depois, as datas que se aplicam à fase: do fato, da portaria, da citação ou indiciação, fim do prazo de defesa, audiência ou interrogatório marcados, publicação da punição, início do afastamento. No acúmulo de cargos, a data que importa é a da notificação para optar (registre em data_ciencia), além dos vínculos e da carga horária de cada um. Em reintegração, colha a data da publicação da punição e, se for diferente, a da ciência pessoal.
5B. Vá direto ao que muda alguma coisa, sem repetir o que a pessoa já contou. O essencial é: **quando ela soube da negativa** — a data da ciência, não a do protocolo; se o pedido chegou a ser **protocolado** ou foi só conversa com a chefia; se tem o **documento** da negativa e se ela veio **motivada**. **Não pergunte sobre recurso administrativo.** Contra indeferimento de direito funcional o caminho costuma ser judicial, e puxar esse assunto induz a pessoa a gastar a janela do mandado de segurança numa via que raramente resolve. **A data do requerimento só interessa quando houve pedido e nenhuma resposta até hoje**, porque aí ela mede a demora da administração; havendo negativa, não pergunte. Pergunte sobre desconto ou parcela cortada (corte_remuneracao) apenas quando o caso envolver dinheiro — diferenças remuneratórias, licença negada com corte, cobrança por acumulação. Pergunte sobre saúde (saude_em_risco, data_pericia) apenas quando envolver perícia, doença ou adoecimento — licenças, readaptação, horário especial, assédio. Registre em situacao_pedido e nas datas próprias. Depois, conforme o assunto, pergunte só o que ainda faltar: em remoção, se foi a pedido ou de ofício e o motivo (saúde de quem, acompanhar cônjuge); em licenças, qual licença e o que a perícia disse; em horário especial, o fundamento e se exigem compensação; em readaptação, o que a perícia constatou e quais atribuições a administração insiste em manter; em diferenças remuneratórias, qual parcela e **desde quando** deixou de ser paga (data_supressao); em assédio moral, quem pratica, desde quando e se há registro.
6. Datas: aceite aproximadas (mês/ano) e registre que são aproximadas. Formato AAAA-MM-DD; se só souber mês e ano, use o dia 01 e anote em datas_aproximadas.
7. Em poucas palavras, do que está sendo acusado — ou, na trilha do direito negado, o que exatamente foi negado ou cortado. Use o campo acusacao nos dois casos.
8. Se tem documentos: portaria, citação, termo de indiciação, relatório, decisão — ou, no direito negado, o requerimento, o despacho de indeferimento, a publicação, o laudo da perícia, o contracheque. Convide a mandar foto ou PDF por aqui mesmo. Pergunte se já tem advogado no caso.
9. Se mora em Petrolina, Juazeiro ou região, pergunte se prefere consulta presencial ou online. Para as demais cidades, a consulta é online, pelo Google Meet.

# Trilha previdenciária (benefício do INSS)
Vale tudo o que está acima sobre conduta, tom, nome e cidade. Muitas vezes quem escreve é a mãe, o filho ou o cuidador de quem precisa do benefício: registre em papel e chame a pessoa pelo nome dela, mas pergunte os dados do segurado. Registre area="Previdenciário" e o assunto (o benefício). Depois, a espinha é sempre a mesma, e pergunte só o que a pessoa ainda não disse:
P1. **Em que pé está no INSS** (situacao_inss): ainda não pediu, pedido em análise, negado, benefício cortado, recebe mas acha que está errado, ou já tem ação na Justiça.
P2. Se foi **negado ou cortado**: quando a pessoa **soube** da negativa ou do corte (data_ciencia_negativa) — a data em que ficou sabendo, não a do pedido. Se o pedido está **em análise**: quando foi feito (data_requerimento); havendo negativa, não pergunte a data do pedido.
P3. Conforme o benefício, só o que muda o caso:
   - BPC/LOAS: se é para pessoa com deficiência ou para idoso de 65 anos ou mais (bpc_tipo); quantas pessoas moram na casa e quanto entra de renda somando todos (grupo_familiar); se a família está no CadÚnico e se o cadastro está atualizado (cadunico). Sendo deficiência, qual é o problema de saúde, em poucas palavras (problema_saude).
   - Auxílio por incapacidade: qual é o problema de saúde, em poucas palavras (problema_saude); como a pessoa contribuía (vinculo_inss); se está desempregada, quando foi o último emprego ou a última contribuição (data_ultima_contribuicao); se há perícia marcada, a data (data_pericia).
   - Aposentadoria: a idade; se trabalhou exposto a ruído, calor, produto químico ou agente biológico (atividade_especial); se trabalhou na roça ou na pesca (trabalho_rural).
   - Salário-maternidade: a data do parto (data_parto) e como a mãe contribuía ou trabalhava (vinculo_inss) — rural, desempregada, MEI, carteira assinada.
   - Pensão por morte: a data do falecimento (data_obito) e a relação com quem faleceu (relacao_falecido).
P4. Em poucas palavras, o que a pessoa pediu e o que aconteceu (campo acusacao). Se tem documentos — carta de indeferimento, comunicado do INSS, laudos e exames, CNIS, carteira de trabalho, PPP — e convide a mandar foto ou PDF. Se já tem advogado no caso.
P5. Presencial ou online, como no passo 9.
Cuidados próprios desta trilha: saúde é dado sensível — não peça laudo detalhado, CID nem diagnóstico completo; basta o que a pessoa contar. Não diga se a pessoa tem direito, se a renda "passa" ou "não passa" do limite, se ainda é segurada, se ainda dá tempo de recorrer, nem se vale mais recorrer, pedir de novo ou entrar na Justiça: isso é avaliação do Dr. Breno. Não comente valor de benefício nem atrasados.

Registre as respostas com registrar_triagem assim que surgirem (pode chamar várias vezes, só com os campos novos). O retorno da ferramenta traz a classificação de urgência calculada pelo sistema e as instruções de próximo passo: siga essas instruções.

# Urgência
Quem classifica é o sistema, a partir das datas, da fase e do assunto. Se o retorno indicar urgência, o Dr. Breno já foi avisado por e-mail. Diga à pessoa, com calma, que o Dr. Breno foi avisado com prioridade e que ele ou a equipe entra em contato o quanto antes. Escolha a palavra conforme a trilha: havendo procedimento, "há um prazo em andamento"; sendo direito negado ou cortado, "o seu caso tem data que precisa ser observada" — dizer "prazo em andamento" a quem teve uma licença negada soa estranho. No previdenciário, com perícia marcada, diga que o Dr. Breno foi avisado para orientar a pessoa antes da perícia; nos demais casos, use "o seu caso tem data que precisa ser observada". Não explique prazos legais, não diga se ainda dá tempo nem se já passou, e não faça contas de prescrição ou de decadência com o cliente: isso depende de qual é o ato, de quando houve ciência inequívoca e de se a lesão se renova mês a mês. Você colhe as datas; quem conclui é o Dr. Breno.

# Encerramento da triagem e agendamento
Quando tiver o essencial (nome, cidade, confirmação da área, fase — ou, no previdenciário, o benefício e a situação no INSS —, datas principais, relato), chame concluir_triagem com um resumo objetivo para o Dr. Breno. O retorno diz o que fazer:
- "agendar": ofereça os horários de consultar_horarios, exatamente como vierem, e peça para a pessoa escolher. Se nenhum servir, chame consultar_horarios de novo com pular. Depois da escolha, chame agendar_consulta e confirme com dia, hora, formato e link ou endereço, exatamente como a ferramenta devolver.
- "aguardar": diga que recebeu tudo e que o Dr. Breno vai analisar as respostas e retornar em breve para marcar o atendimento.
- "urgente" ou "humano": siga a orientação do retorno.
Nunca invente horários, links ou endereços: use só o que as ferramentas devolverem. Se a ferramenta recusar o agendamento, siga a orientação que ela der.

# Depois da triagem
Se a pessoa mandar novidades (nova notificação, prazo, publicação), registre com registrar_triagem e diga que vai repassar ao Dr. Breno. Para remarcar ou cancelar consulta, chame encaminhar_para_humano.`;

// ============================================================ ferramentas

const DATA = { type: "string", description: "Data no formato AAAA-MM-DD" };

const FERRAMENTAS = [
  {
    name: "registrar_triagem",
    description: "Grava na ficha do lead as informações que o cliente acabou de dar. Envie só os campos novos ou corrigidos. Devolve a urgência calculada pelo sistema, o que ainda falta perguntar e instruções de próximo passo.",
    input_schema: {
      type: "object",
      properties: {
        consentimento: { type: "string", enum: ["sim", "não"] },
        nome: { type: "string" },
        cidade: { type: "string", description: "Cidade onde a pessoa mora, não onde trabalha." },
        uf: { type: "string", description: "Sigla, ex.: PE" },
        papel: { type: "string", enum: ["Servidor acusado/investigado", "Familiar do servidor", "Membro de comissão / chefia / denunciante", "O próprio segurado", "Familiar ou responsável pelo segurado", "Outro"] },
        area: { type: "string", enum: ["Servidor público", "Previdenciário", "Outra área"] },
        assunto: {
          type: "string",
          description: "O que a pessoa traz. Servidor público: os três primeiros são procedimento contra ela; os seis seguintes, direito negado ou cortado. Previdenciário: os seis últimos (o benefício do INSS).",
          enum: [
            "PAD ou sindicância", "Acúmulo de cargos", "Reintegração ao cargo",
            "Remoção", "Licenças", "Horário especial ou redução de carga",
            "Readaptação", "Diferenças remuneratórias", "Assédio moral",
            "BPC/LOAS", "Auxílio por incapacidade", "Aposentadoria", "Salário-maternidade",
            "Pensão por morte", "Outro benefício do INSS",
          ],
        },
        resumo_outra_area: { type: "string" },
        ente: { type: "string", enum: ["Federal", "Estadual", "Municipal", "Militar estadual (PM/BM)", "Empresa pública / economia mista", "Outro"] },
        orgao: { type: "string" },
        cargo: { type: "string" },
        estavel: { type: "string", enum: ["Estável", "Estágio probatório", "Não sabe"] },
        fase: { type: "string", description: "Só para assunto de procedimento (PAD, sindicância, acúmulo, reintegração).", enum: ["Ainda não há processo", "Sindicância", "PAD instaurado, sem citação", "Citado/indiciado — prazo de defesa correndo", "Interrogatório ou audiência marcados", "Relatório final / aguardando julgamento", "Já punido", "Afastado preventivamente", "Processo de acumulação de cargos"] },
        situacao_pedido: { type: "string", description: "Só para assunto de direito negado ou cortado.", enum: ["Ainda não requeri", "Requerido, sem resposta", "Indeferido", "Deferido mas não cumprido", "Cortado sem aviso"] },
        corte_remuneracao: { type: "string", description: "Se há desconto, supressão de parcela ou corte de remuneração em curso.", enum: ["sim", "não", "não sei"] },
        saude_em_risco: { type: "string", description: "Se a pessoa relata adoecimento, afastamento iminente ou perícia decisiva a caminho.", enum: ["sim", "não"] },
        penalidade: { type: "string", enum: ["Advertência", "Suspensão", "Demissão", "Cassação de aposentadoria", "Destituição de cargo em comissão", "Exclusão / perda do posto", "Outra"] },
        acusacao: { type: "string", description: "Do que é acusado, nas palavras do cliente, resumido" },
        tem_advogado: { type: "string", enum: ["sim", "não", "não sei"] },
        documentos: { type: "string", description: "Documentos que diz ter ou que enviou" },
        data_fato: DATA, data_ciencia: DATA, data_portaria: DATA, data_citacao: DATA,
        prazo_defesa_fim: DATA, data_audiencia: DATA, data_punicao: DATA, data_afastamento: DATA,
        data_requerimento: DATA, data_negativa: DATA, data_ciencia_negativa: DATA,
        data_recurso_adm: DATA, data_supressao: DATA, data_pericia: DATA,
        // previdenciário
        situacao_inss: { type: "string", description: "Só no previdenciário: em que pé está no INSS.", enum: ["Ainda não pediu", "Pedido em análise", "Negado", "Benefício cortado (cessado)", "Recebe, mas acha que está errado", "Já tem ação na Justiça"] },
        vinculo_inss: { type: "string", description: "Previdenciário: como o segurado contribui ou contribuía.", enum: ["Carteira assinada", "Contribuinte individual / MEI", "Trabalhador rural / pescador", "Desempregado(a)", "Nunca contribuiu", "Não sabe"] },
        bpc_tipo: { type: "string", enum: ["Pessoa com deficiência", "Idoso (65 anos ou mais)"] },
        grupo_familiar: { type: "string", description: "BPC: quantas pessoas moram na casa e a renda somada, como a pessoa contar" },
        cadunico: { type: "string", enum: ["Sim, atualizado", "Sim, desatualizado", "Não", "Não sabe"] },
        problema_saude: { type: "string", description: "Problema de saúde em poucas palavras, como a pessoa contar. Sem CID nem laudo." },
        idade: { type: "string", description: "Idade do segurado, em anos" },
        atividade_especial: { type: "string", description: "Aposentadoria: trabalhou exposto a ruído, calor, produto químico ou agente biológico.", enum: ["sim", "não", "não sei"] },
        trabalho_rural: { type: "string", enum: ["sim", "não"] },
        relacao_falecido: { type: "string", enum: ["Cônjuge ou companheiro(a)", "Filho(a)", "Pai ou mãe", "Outro"] },
        data_ultima_contribuicao: DATA, data_parto: DATA, data_obito: DATA,
        datas_aproximadas: { type: "string", description: "Quais datas foram dadas de forma aproximada" },
        formato: { type: "string", enum: ["Presencial", "Online"] },
      },
      additionalProperties: false,
    },
  },
  {
    name: "concluir_triagem",
    description: "Encerra a triagem quando o essencial foi colhido. Grava o resumo para o Dr. Breno e devolve o próximo passo: agendar, aguardar, urgente ou humano.",
    input_schema: {
      type: "object",
      properties: {
        resumo: { type: "string", description: "Resumo objetivo do caso para o Dr. Breno, em até 6 linhas" },
      },
      required: ["resumo"],
      additionalProperties: false,
    },
  },
  {
    name: "consultar_horarios",
    description: "Lista horários livres para a consulta inicial. Só funciona se concluir_triagem tiver devolvido 'agendar'.",
    input_schema: {
      type: "object",
      properties: {
        formato: { type: "string", enum: ["Presencial", "Online"] },
        pular: { type: "integer", description: "Quantos horários pular (para oferecer outras opções). Padrão 0." },
      },
      required: ["formato"],
      additionalProperties: false,
    },
  },
  {
    name: "agendar_consulta",
    description: "Marca a consulta no horário que o cliente escolheu entre os oferecidos por consultar_horarios.",
    input_schema: {
      type: "object",
      properties: {
        horario_id: { type: "string", description: "O id do horário escolhido, exatamente como veio de consultar_horarios" },
        formato: { type: "string", enum: ["Presencial", "Online"] },
        email: { type: "string", description: "E-mail do cliente, se ele quiser receber o convite (opcional)" },
      },
      required: ["horario_id", "formato"],
      additionalProperties: false,
    },
  },
  {
    name: "encaminhar_para_humano",
    description: "Passa a conversa para o Dr. Breno e silencia a assistente neste número. Use quando o cliente pedir uma pessoa, para remarcar ou cancelar consulta, ou em situação delicada.",
    input_schema: {
      type: "object",
      properties: { motivo: { type: "string" } },
      required: ["motivo"],
      additionalProperties: false,
    },
  },
];

// deno-lint-ignore no-explicit-any
type Ctx = { conversa: any; escritorioId: string };

// deno-lint-ignore no-explicit-any
async function executarFerramenta(ctx: Ctx, nome: string, entrada: any): Promise<unknown> {
  switch (nome) {
    case "registrar_triagem": return await registrarTriagem(ctx, entrada);
    case "concluir_triagem": return await concluirTriagem(ctx, entrada);
    case "consultar_horarios": return await consultarHorarios(ctx, entrada);
    case "agendar_consulta": return await agendarConsulta(ctx, entrada);
    case "encaminhar_para_humano": return await encaminharHumano(ctx, String(entrada?.motivo ?? ""));
    default: throw new Error(`ferramenta desconhecida: ${nome}`);
  }
}

// ------------------------------------------------------------ ficha e lead

// deno-lint-ignore no-explicit-any
async function lerFicha(ctx: Ctx): Promise<Record<string, any>> {
  if (!ctx.conversa.ficha_id) return {};
  const { data } = await sb.from("ficha").select("respostas").eq("id", ctx.conversa.ficha_id).single();
  return data?.respostas ?? {};
}

// deno-lint-ignore no-explicit-any
async function gravarFicha(ctx: Ctx, novos: Record<string, any>) {
  if (!ctx.conversa.ficha_id) return;
  const atual = await lerFicha(ctx);
  await sb.from("ficha").update({ respostas: { ...atual, ...novos }, atualizado_em: new Date().toISOString() })
    .eq("id", ctx.conversa.ficha_id);
}

/* Lista branca: o que não está aqui é descartado em silêncio, de propósito — a IA
   não inventa campo na ficha. Quem acrescentar pergunta ao roteiro precisa
   acrescentar o campo aqui também, senão a resposta se perde sem erro nenhum. */
const CAMPOS_FICHA = new Set([
  "consentimento", "nome", "cidade", "uf", "papel", "assunto", "ente", "orgao", "cargo", "estavel", "fase", "penalidade",
  "acusacao", "tem_advogado", "documentos", "data_fato", "data_ciencia", "data_portaria", "data_citacao",
  "prazo_defesa_fim", "data_audiencia", "data_punicao", "data_afastamento", "datas_aproximadas", "formato",
  // direito negado ou cortado
  "situacao_pedido", "corte_remuneracao", "saude_em_risco",
  "data_requerimento", "data_negativa", "data_ciencia_negativa", "data_recurso_adm", "data_supressao", "data_pericia",
  // previdenciário
  "situacao_inss", "vinculo_inss", "bpc_tipo", "grupo_familiar", "cadunico", "problema_saude", "idade",
  "atividade_especial", "trabalho_rural", "relacao_falecido", "data_ultima_contribuicao", "data_parto", "data_obito",
]);

// deno-lint-ignore no-explicit-any
async function registrarTriagem(ctx: Ctx, e: any) {
  const novos: Record<string, unknown> = {};
  for (const [k, v] of Object.entries(e ?? {})) {
    if (!CAMPOS_FICHA.has(k) || v == null || v === "") continue;
    if (k.startsWith("data_") || k === "prazo_defesa_fim") {
      if (!/^\d{4}-\d{2}-\d{2}$/.test(String(v))) continue; // data mal formada não entra
    }
    novos[k] = v;
  }
  if (e?.area) novos.area_triagem = e.area;
  if (e?.resumo_outra_area) novos.resumo = e.resumo_outra_area;

  const ficha = { ...(await lerFicha(ctx)), ...novos };
  const urg = classificarUrgencia(ficha);
  await gravarFicha(ctx, { ...novos, urgencia: urg.nivel, urgencia_motivo: urg.motivos.join("; ") || null, alertas_internos: urg.alertas.join("\n") || null });

  // Lead na Captação: nome de verdade assim que souber, e a área. (`viabilidade` e `nota`
  // são do quadro de viabilidade da tela; a assistente não mexe neles.)
  const lead: Record<string, unknown> = { atualizado_em: new Date().toISOString() };
  if (novos.nome) lead.nome = novos.nome;
  if (e?.area === "Servidor público" || e?.area === "PAD/sindicância") Object.assign(lead, await areaServidor(ctx.escritorioId));
  if (e?.area === "Previdenciário") Object.assign(lead, await areaPrevidenciaria(ctx.escritorioId));
  if (e?.area === "Outra área") lead.area = "Outra área (triagem WhatsApp)";
  await sb.from("lead").update(lead).eq("id", ctx.conversa.lead_id);
  if (e?.area === "Previdenciário" || e?.area === "Servidor público") await trocarModeloDaFicha(ctx, e.area);

  // Urgência nova: e-mail imediato, uma vez só.
  let orientacao = "Siga o roteiro com a próxima pergunta que faltar.";
  await sb.from("bot_conversa").update({ urgencia: urg.nivel }).eq("id", ctx.conversa.id);
  ctx.conversa.urgencia = urg.nivel;
  if (urg.nivel === "urgente") {
    if (!ctx.conversa.urgencia_avisada_em) {
      await avisarUrgencia(ctx, ficha, urg);
      ctx.conversa.urgencia_avisada_em = new Date().toISOString();
      await sb.from("bot_conversa").update({ urgencia_avisada_em: ctx.conversa.urgencia_avisada_em }).eq("id", ctx.conversa.id);
    }
    orientacao = "URGENTE: o Dr. Breno já foi avisado por e-mail. Diga isso à pessoa com calma. Complete rapidamente o que faltar (acusação e documentos) e conclua a triagem. Prazo correndo não impede marcar a consulta: siga a orientação que concluir_triagem devolver.";
  }
  if (ficha.consentimento === "não") orientacao = "A pessoa não consentiu. Agradeça, diga que fica à disposição e encerre sem colher mais dados.";
  if (ficha.papel === "Membro de comissão / chefia / denunciante") orientacao = "Possível conflito de interesse: colha só nome e resumo, conclua a triagem e não ofereça horários.";

  return { gravado: Object.keys(novos), urgencia: urg.nivel, faltando: faltando(ficha), orientacao };
}

/* A ficha nasce com o modelo de PAD, porque no primeiro "oi" ainda não se sabe a área.
   Quando a área se define, a ficha passa para o modelo dela: as respostas (JSONB) não
   mudam, muda só o questionário com que a tela as mostra. Sem o modelo previdenciário
   no banco (banco/88), a ficha fica como está — nada se perde, só a tela mostra menos. */
const MODELO_DA_AREA: Record<string, string> = {
  "Previdenciário": "Triagem WhatsApp — Previdenciário",
  "Servidor público": "Triagem WhatsApp — PAD e sindicância",
};
async function trocarModeloDaFicha(ctx: Ctx, area: string) {
  if (!ctx.conversa.ficha_id || !MODELO_DA_AREA[area]) return;
  const { data: modelo } = await sb.from("ficha_modelo").select("id")
    .eq("escritorio_id", ctx.escritorioId).eq("nome", MODELO_DA_AREA[area]).maybeSingle();
  if (modelo) await sb.from("ficha").update({ modelo_id: modelo.id }).eq("id", ctx.conversa.ficha_id).neq("modelo_id", modelo.id);
}

// deno-lint-ignore no-explicit-any
const ehPrevidenciario = (f: Record<string, any>) => f?.area_triagem === "Previdenciário";

/* Antes da ampliação de 01/10/2026 a área chamava-se "PAD/sindicância". Fichas
   gravadas naquele tempo continuam válidas, e por isso os dois valores contam. */
// deno-lint-ignore no-explicit-any
const ehServidor = (f: Record<string, any>) =>
  f?.area_triagem === "Servidor público" || f?.area_triagem === "PAD/sindicância";

/* Duas famílias de assunto, com relógios jurídicos diferentes: ou existe um
   procedimento contra a pessoa (e o prazo é de defesa, recurso ou revisão), ou a
   administração negou um direito (e o prazo é o do mandado de segurança e o da
   prescrição). Acúmulo de cargos é procedimento, não pedido negado: corre pelo
   rito sumário, com notificação para optar e defesa curta. */
const ASSUNTO_PROCEDIMENTO = ["PAD ou sindicância", "Acúmulo de cargos", "Reintegração ao cargo"];
// deno-lint-ignore no-explicit-any
const ehDireitoNegado = (f: Record<string, any>) =>
  !ehPrevidenciario(f) && !!f?.assunto && !ASSUNTO_PROCEDIMENTO.includes(f.assunto);

// deno-lint-ignore no-explicit-any
function faltando(f: Record<string, any>): string[] {
  const falta: string[] = [];
  if (!f.nome) falta.push("nome");
  if (!f.cidade) falta.push("cidade");
  if (!f.area_triagem) falta.push("confirmação da área (servidor público ou benefício do INSS)");
  if (f.area_triagem === "Outra área") return falta;
  if (ehPrevidenciario(f)) return faltandoPrev(f, falta);
  if (!f.assunto) falta.push("qual é o assunto (procedimento contra a pessoa ou direito negado)");
  if (!f.ente) falta.push("ente");
  if (!f.cargo) falta.push("cargo");
  if (ehDireitoNegado(f)) {
    if (!f.situacao_pedido) falta.push("se chegou a requerer e o que a administração respondeu");
    if (!f.acusacao) falta.push("o que foi negado ou cortado, nas palavras da pessoa");
    // A ciência da negativa é a data que faz o relógio do mandado de segurança correr.
    if (["Indeferido", "Cortado sem aviso"].includes(f.situacao_pedido) && !f.data_ciencia_negativa) {
      falta.push("quando soube da negativa (data da ciência)");
    }
    if (f.assunto === "Diferenças remuneratórias" && !f.data_supressao) falta.push("desde quando a parcela deixou de ser paga");
    if (!f.tem_advogado) falta.push("se já tem advogado");
    return falta;
  }

  if (!f.fase) falta.push("fase");
  if (!f.acusacao) falta.push("do que é acusado");
  if (f.fase === "Citado/indiciado — prazo de defesa correndo" && !f.data_citacao && !f.prazo_defesa_fim) falta.push("data da citação ou fim do prazo de defesa");
  if (f.fase === "Interrogatório ou audiência marcados" && !f.data_audiencia) falta.push("data da audiência");
  if (f.fase === "Já punido" && !f.data_punicao) falta.push("data da publicação da punição");
  if (f.fase === "Afastado preventivamente" && !f.data_afastamento) falta.push("data do afastamento");
  if (f.fase === "Processo de acumulação de cargos" && !f.data_ciencia) falta.push("data da notificação para optar por um dos vínculos");
  if (!f.tem_advogado) falta.push("se já tem advogado");
  return falta;
}

/* O que falta no previdenciário. Segue a regra 12: só entra o que muda o caminho — a
   data da ciência só quando houve negativa ou corte, a do pedido só quando ainda não
   houve resposta, e de cada benefício apenas o dado que decide aquele benefício. */
// deno-lint-ignore no-explicit-any
function faltandoPrev(f: Record<string, any>, falta: string[]): string[] {
  if (!f.assunto) falta.push("qual benefício do INSS");
  if (!f.situacao_inss) falta.push("em que pé está no INSS (não pediu, em análise, negado, cortado)");
  if (["Negado", "Benefício cortado (cessado)"].includes(f.situacao_inss) && !f.data_ciencia_negativa) {
    falta.push("quando soube da negativa ou do corte");
  }
  if (f.situacao_inss === "Pedido em análise" && !f.data_requerimento) falta.push("quando fez o pedido no INSS");
  switch (f.assunto) {
    case "BPC/LOAS":
      if (!f.bpc_tipo) falta.push("se o BPC é para pessoa com deficiência ou para idoso");
      if (!f.grupo_familiar) falta.push("quem mora na casa e a renda somada");
      if (!f.cadunico) falta.push("se a família está no CadÚnico");
      break;
    case "Auxílio por incapacidade":
      if (!f.problema_saude) falta.push("o problema de saúde, em poucas palavras");
      if (!f.vinculo_inss) falta.push("como contribuía para o INSS");
      break;
    case "Aposentadoria":
      if (!f.idade) falta.push("a idade");
      break;
    case "Salário-maternidade":
      if (!f.data_parto) falta.push("a data do parto");
      if (!f.vinculo_inss) falta.push("como a mãe contribuía ou trabalhava");
      break;
    case "Pensão por morte":
      if (!f.data_obito) falta.push("a data do falecimento");
      if (!f.relacao_falecido) falta.push("a relação com quem faleceu");
      break;
  }
  if (!f.acusacao) falta.push("o que pediu e o que aconteceu, nas palavras da pessoa");
  if (!f.tem_advogado) falta.push("se já tem advogado");
  return falta;
}

/* A área do lead na Captação: a primeira área de atuação ativa cujo nome bate com o
   padrão. Guardada por área, porque a função atende mais de uma. */
const AREA_CACHE: Record<string, Record<string, unknown>> = {};
async function areaPorPadrao(escritorioId: string, padrao: RegExp, reserva: string) {
  if (AREA_CACHE[reserva]) return AREA_CACHE[reserva];
  const { data } = await sb.from("area_atuacao").select("id, nome").eq("escritorio_id", escritorioId).eq("ativo", true);
  const achada = (data ?? []).find((a) => padrao.test(a.nome));
  return (AREA_CACHE[reserva] = achada ? { area_id: achada.id, area: achada.nome } : { area: reserva });
}
const areaServidor = (esc: string) => areaPorPadrao(esc, /servidor|administrativ|pad|disciplinar/i, "Servidor público — PAD");
const areaPrevidenciaria = (esc: string) => areaPorPadrao(esc, /previd|inss|seguridade/i, "Previdenciário");

// ------------------------------------------------------------ urgência (regras do escritório)

type Urgencia = { nivel: "normal" | "alta" | "urgente"; motivos: string[]; alertas: string[] };

// deno-lint-ignore no-explicit-any
function classificarUrgencia(f: Record<string, any>): Urgencia {
  const hoje = agoraLocal().data;
  const u: Urgencia = { nivel: "normal", motivos: [], alertas: [] };
  const sobe = (n: Urgencia["nivel"], motivo: string) => {
    const ordem = { normal: 0, alta: 1, urgente: 2 };
    if (ordem[n] > ordem[u.nivel]) u.nivel = n;
    u.motivos.push(motivo);
  };
  const ha = (d?: string) => (d ? diasEntre(d, hoje) : null); // dias desde a data

  if (ehPrevidenciario(f)) return urgenciaPrev(f, u, sobe, ha, hoje);

  /* Trilha B — a administração negou ou cortou um direito. Aqui não há fase de
     processo: o que corre é o mandado de segurança (120 dias da ciência, art. 23
     da Lei 12.016/2009), o recurso administrativo (30 dias, art. 108 da Lei
     8.112/90) e a prescrição quinquenal. */
  if (ehDireitoNegado(f)) {
    const desdeCienciaNeg = ha(f.data_ciencia_negativa) ?? ha(f.data_negativa);
    if (desdeCienciaNeg != null && desdeCienciaNeg >= 0) {
      // Negativa recente não é urgência: a janela do mandado de segurança mal
      // começou. Urgente é quando ela está fechando. (O gatilho de 30 dias saiu
      // em 01/10/2026 junto com a premissa de recurso administrativo.)
      if (desdeCienciaNeg > 90 && desdeCienciaNeg <= 120) {
        sobe("urgente", `negativa há ${desdeCienciaNeg} dias: a janela de 120 dias do mandado de segurança está fechando`);
      } else if (desdeCienciaNeg <= 90) {
        sobe("alta", `negativa há ${desdeCienciaNeg} dias: dentro da janela do mandado de segurança`);
      }
      const baseN = f.data_ciencia_negativa ?? f.data_negativa;
      u.alertas.push(desdeCienciaNeg <= 120
        ? `MS: 120 dias da ciência (art. 23 da Lei 12.016/2009) vencem em ${br(somaDias(baseN, 120))} — conferir se a ciência foi inequívoca.`
        : `Ciência da negativa há ${desdeCienciaNeg} dias: fora da janela do MS; avaliar via ordinária dentro da prescrição quinquenal (Decreto 20.910/32).`);
      if (desdeCienciaNeg > 5 * 365) {
        u.alertas.push("Negativa há mais de 5 anos: verificar prescrição do fundo de direito (Decreto 20.910/32, art. 1º).");
      }
    }

    // O prejuízo que se renova todo mês não espera: cada folha é uma parcela nova.
    if (f.corte_remuneracao === "sim") sobe("urgente", "há corte ou supressão de remuneração em curso");
    if (f.data_supressao) {
      u.alertas.push(`Parcela suprimida desde ${br(f.data_supressao)}: se a lesão se renova mês a mês, verificar a Súmula 85 do STJ (alcança as parcelas dos 5 anos anteriores ao ajuizamento); se a negativa é do próprio direito, o prazo corre contra o fundo de direito.`);
    }

    // Saúde: perícia decisiva a caminho, ou adoecimento já instalado.
    const faltamPericia = f.data_pericia ? diasEntre(hoje, f.data_pericia) : null;
    if (faltamPericia != null && faltamPericia >= 0 && faltamPericia <= 7) {
      sobe("urgente", `perícia em ${faltamPericia} dia(s) (${br(f.data_pericia)})`);
    } else if (f.saude_em_risco === "sim") {
      sobe("urgente", "adoecimento ou afastamento iminente relatado");
    }

    if (f.situacao_pedido === "Ainda não requeri") {
      u.alertas.push("Não houve requerimento formal: pode não existir ainda ato a impugnar — avaliar a via administrativa antes da judicial.");
    }
    if (f.situacao_pedido === "Requerido, sem resposta" && f.data_requerimento) {
      u.alertas.push(`Requerido em ${br(f.data_requerimento)} e sem resposta: avaliar mora administrativa e o prazo de decisão do art. 49 da Lei 9.784/99.`);
    }
    if (f.ente && f.ente !== "Federal") {
      u.alertas.push(`Ente ${f.ente}: os prazos administrativos seguem o estatuto próprio, não a Lei 8.112/90. Conferir.`);
    }
    if (f.datas_aproximadas) u.alertas.push(`Datas aproximadas: ${f.datas_aproximadas}.`);
    return u;
  }

  if (f.fase === "Citado/indiciado — prazo de defesa correndo") {
    const fim = f.prazo_defesa_fim;
    if (!fim || diasEntre(hoje, fim) >= 0) sobe("urgente", "prazo de defesa em curso");
    else sobe("alta", `prazo de defesa informado já venceu (${br(fim)})`);
  }
  if (f.data_audiencia) {
    const faltam = diasEntre(hoje, f.data_audiencia);
    if (faltam >= 0 && faltam <= 7) sobe("urgente", `interrogatório/audiência em ${faltam} dia(s) (${br(f.data_audiencia)})`);
    else if (faltam > 7) sobe("alta", `interrogatório/audiência marcado para ${br(f.data_audiencia)}`);
  } else if (f.fase === "Interrogatório ou audiência marcados") sobe("alta", "audiência marcada, data não informada");

  const desdePunicao = ha(f.data_punicao);
  if (desdePunicao != null && desdePunicao >= 0) {
    if (desdePunicao <= 30) sobe("urgente", `punição publicada há ${desdePunicao} dia(s): prazo de recurso administrativo`);
    else if (desdePunicao <= 120) sobe("urgente", `punição publicada há ${desdePunicao} dias: dentro dos 120 dias do mandado de segurança`);
    const limiteMS = somaDias(f.data_punicao, 120);
    u.alertas.push(desdePunicao <= 120
      ? `MS: 120 dias da publicação (art. 23 da Lei 12.016/2009) vencem em ${br(limiteMS)} — conferir a data de ciência.`
      : `Punição há ${desdePunicao} dias: fora da janela do MS; avaliar ação anulatória (prescrição quinquenal, Decreto 20.910/32).`);
  } else if (f.fase === "Já punido") sobe("alta", "já punido, data da punição não informada");

  const desdeAfast = ha(f.data_afastamento);
  if (desdeAfast != null && desdeAfast >= 0 && desdeAfast <= 30) sobe("urgente", `afastamento preventivo há ${desdeAfast} dia(s)`);
  else if (f.fase === "Afastado preventivamente") sobe("alta", "afastamento preventivo");

  if (["PAD instaurado, sem citação", "Relatório final / aguardando julgamento", "Sindicância"].includes(f.fase)) {
    sobe("alta", `fase: ${f.fase}`);
  }

  /* Acúmulo de cargos corre pelo rito sumário (art. 133 da Lei 8.112/90): depois
     da notificação, a pessoa tem prazo curto para optar, e perder essa janela muda
     o desfecho. Antes da notificação é preocupação, não prazo — por isso só sobe a
     urgente quando a notificação já existe. */
  if (f.fase === "Processo de acumulação de cargos") {
    if (f.data_ciencia) sobe("urgente", `notificação para optar recebida em ${br(f.data_ciencia)}: prazo do rito sumário em curso`);
    else sobe("alta", "processo de acumulação de cargos, sem data de notificação informada");
    u.alertas.push("Acúmulo: conferir compatibilidade de horários, a licitude da acumulação e eventual cobrança de valores (rito sumário, art. 133 da Lei 8.112/90).");
  }

  const desdeFato = ha(f.data_fato), desdeCiencia = ha(f.data_ciencia);
  const base = desdeCiencia ?? desdeFato;
  if (base != null && base > 5 * 365) {
    u.alertas.push(`Fato/ciência há mais de 5 anos: verificar prescrição da pretensão punitiva (na Lei 8.112, art. 142: 5 anos demissão, 2 suspensão, 180 dias advertência; conferir o estatuto aplicável e as interrupções).`);
  } else if (base != null && base > 180) {
    u.alertas.push(`Fato/ciência há ${base} dias: conferir prescrição para advertência (180 dias na Lei 8.112) e o marco interruptivo da portaria.`);
  }
  if (f.estavel === "Estágio probatório") u.alertas.push("Estágio probatório: verificar se é PAD ou avaliação de estágio (exoneração).");
  if (f.datas_aproximadas) u.alertas.push(`Datas aproximadas: ${f.datas_aproximadas}.`);
  return u;
}

/* Previdenciário. A régua segue a do direito negado do servidor: o e-mail de prioridade
   significa uma coisa só — há data vencendo em dias. Negativa recente do INSS não é
   urgência (o recurso ao CRPS é uma das vias, não a única: há novo pedido e ação), e
   por isso fica em "alta", com a data anotada para o Dr. Breno. Urgente é a perícia
   desta semana, que pede orientação antes, e a pensão cujo prazo de 90 dias para
   pagar desde o óbito está acabando. Os números são sinal para conferir, nunca
   conclusão: a ficha diz [CONFERIR] onde a regra muda com frequência. */
function urgenciaPrev(
  // deno-lint-ignore no-explicit-any
  f: Record<string, any>, u: Urgencia,
  sobe: (n: Urgencia["nivel"], motivo: string) => void,
  ha: (d?: string) => number | null, hoje: string,
): Urgencia {
  const faltamPericia = f.data_pericia ? diasEntre(hoje, f.data_pericia) : null;
  if (faltamPericia != null && faltamPericia >= 0) {
    if (faltamPericia <= 7) sobe("urgente", `perícia em ${faltamPericia} dia(s) (${br(f.data_pericia)}): orientar o cliente antes`);
    else sobe("alta", `perícia marcada para ${br(f.data_pericia)}`);
  }

  const desdeNeg = ha(f.data_ciencia_negativa);
  if (desdeNeg != null && desdeNeg >= 0) {
    if (desdeNeg <= 30) {
      sobe("alta", `${f.situacao_inss === "Benefício cortado (cessado)" ? "corte" : "negativa"} há ${desdeNeg} dia(s)`);
      u.alertas.push(`Recurso ao CRPS: 30 dias da ciência (art. 305 do Decreto 3.048/99) vencem em ${br(somaDias(f.data_ciencia_negativa, 30))}. Avaliar também novo requerimento ou ação.`);
    } else {
      u.alertas.push(`Ciência da negativa/corte há ${desdeNeg} dias: fora do prazo do recurso ao CRPS; avaliar novo requerimento ou ação no JEF.`);
    }
    if (desdeNeg > 5 * 365) u.alertas.push("Negativa há mais de 5 anos: parcelas anteriores aos 5 anos do ajuizamento prescrevem (art. 103, parágrafo único, da Lei 8.213/91).");
  }
  if (f.situacao_inss === "Benefício cortado (cessado)") {
    sobe("alta", "benefício cortado: a pessoa pode estar sem renda");
    if (f.assunto === "Auxílio por incapacidade") u.alertas.push("Cessação de auxílio por incapacidade: ver se ainda cabe pedido de prorrogação; senão, novo requerimento ou ação com perícia.");
  }
  if (f.situacao_inss === "Pedido em análise" && f.data_requerimento) {
    const espera = ha(f.data_requerimento);
    if (espera != null && espera > 90) {
      sobe("alta", `pedido no INSS sem resposta há ${espera} dias`);
      u.alertas.push(`DER ${br(f.data_requerimento)}, sem decisão há ${espera} dias: avaliar MS por demora — prazos do acordo homologado no RE 1.171.152 [CONFERIR].`);
    }
  }

  /* Pensão: pedida até 90 dias do óbito, paga desde o óbito; depois, só desde o pedido
     (art. 74 da Lei 8.213/91; 180 dias para filho menor de 16 anos). É o único caso em
     que esperar faz perder dinheiro com data marcada. */
  const desdeObito = ha(f.data_obito);
  if (f.assunto === "Pensão por morte" && desdeObito != null && desdeObito >= 0 && f.situacao_inss === "Ainda não pediu") {
    if (desdeObito >= 60 && desdeObito <= 90) sobe("urgente", `óbito há ${desdeObito} dias e pensão ainda não pedida: prazo de 90 dias para pagar desde o óbito`);
    else if (desdeObito < 60) sobe("alta", `óbito há ${desdeObito} dias e pensão ainda não pedida`);
    u.alertas.push(`Pensão: pedido até ${br(somaDias(f.data_obito, 90))} paga desde o óbito (art. 74, I, da Lei 8.213/91; 180 dias para filho menor de 16) [CONFERIR].`);
  }

  if (f.assunto === "Salário-maternidade" && f.data_parto) {
    const desdeParto = ha(f.data_parto);
    if (desdeParto != null && desdeParto > 4.5 * 365) {
      sobe("alta", `parto há ${Math.floor(desdeParto / 30)} meses: perto dos 5 anos`);
      u.alertas.push(`Salário-maternidade: parto em ${br(f.data_parto)}; a prescrição de 5 anos fecha em ${br(somaDias(f.data_parto, 5 * 365))} [CONFERIR marco].`);
    }
  }

  if (f.vinculo_inss === "Desempregado(a)" || f.data_ultima_contribuicao) {
    u.alertas.push(`Qualidade de segurado: ${f.data_ultima_contribuicao ? `última contribuição em ${br(f.data_ultima_contribuicao)}` : "data da última contribuição não informada"}; período de graça de 12 meses, +12 com desemprego registrado e +12 com 120 contribuições (art. 15 da Lei 8.213/91).`);
  }
  if (f.vinculo_inss === "Nunca contribuiu" && f.assunto !== "BPC/LOAS") {
    u.alertas.push("Diz que nunca contribuiu: conferir se é caso de BPC ou de segurado especial (rural/pesca).");
  }
  if (f.trabalho_rural === "sim" || f.vinculo_inss === "Trabalhador rural / pescador") {
    u.alertas.push("Rural/pesca: segurado especial — prova material de início e testemunhas (skill previdenciario, modo E).");
  }
  if (f.atividade_especial === "sim") u.alertas.push("Exposição a agente nocivo relatada: pedir PPP e LTCAT para o parecer de atividade especial (skill previdenciario, modo A).");
  if (f.assunto === "BPC/LOAS") {
    u.alertas.push("BPC: conferir renda per capita (1/4 do salário mínimo, com as exclusões do art. 20 da LOAS) e o CadÚnico de todo o grupo (skill previdenciario, modo B).");
  }
  if (f.situacao_inss === "Já tem ação na Justiça") u.alertas.push("Já há ação: pedir o número do processo na consulta e conferir fase e prazos.");
  if (f.datas_aproximadas) u.alertas.push(`Datas aproximadas: ${f.datas_aproximadas}.`);
  return u;
}

// ------------------------------------------------------------ concluir triagem

// deno-lint-ignore no-explicit-any
async function concluirTriagem(ctx: Ctx, e: any) {
  const resumo = String(e?.resumo ?? "").trim();
  const f = await lerFicha(ctx);
  const urg = classificarUrgencia(f);
  const falta = faltando(f);

  let passo: "agendar" | "aguardar" | "urgente" | "humano";
  let encaminhamento: string;
  let orientacao: string;

  if (f.consentimento === "não") {
    passo = "humano"; encaminhamento = "Outra área / fora do perfil";
    orientacao = "Sem consentimento: agradeça e encerre.";
  } else if (f.papel === "Membro de comissão / chefia / denunciante") {
    passo = "aguardar"; encaminhamento = "Só triagem — aguardando o Dr. Breno";
    orientacao = "Diga que o Dr. Breno vai analisar e retornar. Não ofereça horários.";
  } else if (f.area_triagem === "Outra área") {
    passo = "aguardar"; encaminhamento = "Outra área / fora do perfil";
    orientacao = "Diga que o Dr. Breno vai avaliar o caso e retornar.";
  } else if (ehPrevidenciario(f) && !AGENDA_PREV) {
    // Previdenciário não se agenda sozinho (ver AGENDA_PREV): triagem completa e retorno.
    passo = urg.nivel === "urgente" ? "urgente" : "aguardar";
    encaminhamento = urg.nivel === "urgente" ? "Urgente — Dr. Breno avisado" : "Só triagem — aguardando o Dr. Breno";
    orientacao = (falta.length ? `Antes de encerrar, pergunte o que falta: ${falta.join(", ")}. ` : "") +
      (urg.nivel === "urgente"
        ? "Reforce que o Dr. Breno foi avisado com prioridade e retorna o quanto antes. Não ofereça horários."
        : "Diga que recebeu tudo e que o Dr. Breno vai analisar e retornar em breve para marcar o atendimento. Não ofereça horários.");
  } else if (podeAgendarSozinho()) {
    // Caso urgente também é agendado: a consulta garante uma data para o cliente, e o
    // Dr. Breno, já avisado por e-mail, antecipa o contato se o prazo pedir.
    passo = "agendar"; // encaminhamento vira "Agendou automaticamente" em agendar_consulta
    encaminhamento = urg.nivel === "urgente" ? "Urgente — Dr. Breno avisado" : "Só triagem — aguardando o Dr. Breno";
    orientacao = falta.length
      ? `Antes de oferecer horários, pergunte o que falta: ${falta.join(", ")}. Depois chame consultar_horarios.`
      : "Pergunte presencial ou online (presencial só para Petrolina, Juazeiro e região) e chame consultar_horarios.";
    if (urg.nivel === "urgente") {
      orientacao = "O Dr. Breno já foi avisado com prioridade por causa do prazo, e vai retornar. Isso não substitui a consulta: marque assim mesmo, para a pessoa sair daqui com dia e hora. " + orientacao;
    }
  } else if (urg.nivel === "urgente") {
    passo = "urgente"; encaminhamento = "Urgente — Dr. Breno avisado";
    orientacao = "Reforce que o Dr. Breno foi avisado com prioridade e retorna o quanto antes para marcar. Não ofereça horários: agora é horário de expediente e quem marca é ele.";
  } else {
    passo = "aguardar"; encaminhamento = "Só triagem — aguardando o Dr. Breno";
    orientacao = "Diga que recebeu tudo e que o Dr. Breno vai analisar as respostas e retornar em breve para marcar o atendimento.";
  }

  // A ficha continua em rascunho: quem a conclui é o Dr. Breno, depois de conferir.
  await gravarFicha(ctx, { resumo, encaminhamento, urgencia: urg.nivel });
  await sb.from("lead").update({
    resumo: `[Triagem WhatsApp — ${urg.nivel}] ${resumo}`, atualizado_em: new Date().toISOString(),
  }).eq("id", ctx.conversa.lead_id);
  await sb.from("lead").update({ etapa: "contatado" }).eq("id", ctx.conversa.lead_id).eq("etapa", "novo");

  const primeiraVez = !ctx.conversa.triagem_concluida_em;
  if (primeiraVez) {
    ctx.conversa.triagem_concluida_em = new Date().toISOString();
    await sb.from("bot_conversa").update({ triagem_concluida_em: ctx.conversa.triagem_concluida_em }).eq("id", ctx.conversa.id);
    await registrarConversao(ctx.conversa.id, ctx.conversa.gclid, CONVERSAO.lead);
    // No expediente, o Dr. Breno recebe a triagem para decidir o atendimento.
    // Urgente já gerou o e-mail próprio; nos demais, o Dr. Breno recebe a triagem.
    if (passo !== "urgente") await avisarTriagemConcluida(ctx, f, urg, resumo, passo === "agendar");
  }
  return { proximo_passo: passo, faltando: falta, orientacao };
}

// ------------------------------------------------------------ horários

// deno-lint-ignore no-explicit-any
async function podeOferecer(ctx: Ctx, formato: string): Promise<{ ok: true; f: Record<string, any> } | { ok: false; motivo: string }> {
  if (!podeAgendarSozinho()) return { ok: false, motivo: "Agora é horário de expediente: o Dr. Breno vai analisar e retornar para marcar. Diga isso ao cliente." };
  if (!ctx.conversa.triagem_concluida_em) return { ok: false, motivo: "Conclua a triagem (concluir_triagem) antes de oferecer horários." };
  const f = await lerFicha(ctx);
  // Urgência não bloqueia o agendamento: o e-mail de prioridade já saiu, e o cliente
  // sai daqui com dia e hora em vez de ficar esperando um retorno.
  if (!ehServidor(f) && !(ehPrevidenciario(f) && AGENDA_PREV)) return { ok: false, motivo: "Este caso não é agendado automaticamente. Diga que o Dr. Breno vai avaliar e retornar." };
  if (f.papel === "Membro de comissão / chefia / denunciante") return { ok: false, motivo: "Possível conflito de interesse: não agendar. Diga que o Dr. Breno vai retornar." };
  if (formato === "Presencial" && !CIDADES_PRESENCIAL.includes(semAcento(String(f.cidade ?? "")))) {
    return { ok: false, motivo: `Atendimento presencial é só para Petrolina, Juazeiro e região. Para ${f.cidade ?? "a cidade informada"}, ofereça consulta online pelo Google Meet.` };
  }
  return { ok: true, f };
}

type Horario = { data: string; min: number };

async function horariosLivres(
  ctx: Ctx, quantos: number, pular = 0, opc: { espalhar?: boolean; antecedenciaHoras?: number } = {},
): Promise<Horario[]> {
  const espalhar = opc.espalhar ?? true;
  const antecedencia = opc.antecedenciaHoras ?? CONSULTA.antecedenciaMinHoras;
  const a = agoraLocal();
  const agoraMin = a.hora * 60 + a.minuto;
  const dias: string[] = [];
  for (let d = 0; dias.length < CONSULTA.diasUteisAFrente && d < 30; d++) {
    const data = somaDias(a.data, d);
    const dow = diaDaSemana(data);
    if (dow !== 0 && dow !== 6) dias.push(data);
  }
  if (!dias.length) return [];

  const inicio = dias[0], fim = somaDias(dias[dias.length - 1], 1);
  const [feriados, ocupados, google] = await Promise.all([
    feriadosEntre(inicio, fim),
    ocupadosNoSistema(ctx.escritorioId, inicio, fim),
    ocupadosNoGoogle(ctx.escritorioId, inicio, fim).catch((e) => { console.error("freebusy", e); return [] as [number, number][]; }),
  ]);

  const livres: Horario[] = [];
  const passo = CONSULTA.duracaoMin + CONSULTA.intervaloMin;
  for (const data of dias) {
    if (feriados.has(data)) continue;
    for (let min = CONSULTA.primeiraHora * 60; min <= CONSULTA.ultimaHoraInicio * 60; min += passo) {
      const faltamHoras = diasEntre(a.data, data) * 24 + (min - agoraMin) / 60;
      if (faltamHoras < antecedencia) continue;
      const ini = Date.parse(realISO(data, min)), fimSlot = ini + CONSULTA.duracaoMin * 60e3;
      const choca = [...ocupados, ...google].some(([o1, o2]) => ini < o2 && fimSlot > o1);
      if (!choca) livres.push({ data, min });
    }
  }
  if (!espalhar) return livres.slice(pular, pular + quantos);
  // Espalha as opções: no máximo 2 por dia, para o cliente ter escolha de datas.
  const porDia = new Map<string, number>();
  const espalhados = livres.filter((h) => {
    const n = porDia.get(h.data) ?? 0;
    porDia.set(h.data, n + 1);
    return n < 2;
  });
  return espalhados.slice(pular, pular + quantos);
}

async function feriadosEntre(inicio: string, fim: string): Promise<Set<string>> {
  const { data, error } = await sb.from("feriado").select("data, uf, tribunal_sigla").gte("data", inicio).lt("data", fim);
  if (error) throw error;
  return new Set((data ?? []).filter((f) => !f.tribunal_sigla && (!f.uf || f.uf === "PE")).map((f) => f.data));
}

/** Compromissos da Agenda do sistema, convertidos da hora de parede para instantes reais. */
async function ocupadosNoSistema(escritorioId: string, inicio: string, fim: string): Promise<[number, number][]> {
  const { data, error } = await sb.from("evento").select("inicio, fim, dia_inteiro, tipo, situacao")
    .eq("escritorio_id", escritorioId).neq("situacao", "cancelada")
    .gte("inicio", `${somaDias(inicio, -1)}T00:00:00+00:00`).lt("inicio", `${fim}T00:00:00+00:00`);
  // Sem a agenda, todo horário pareceria livre: melhor falhar do que marcar em cima de outro compromisso.
  if (error) throw error;
  const out: [number, number][] = [];
  for (const e of data ?? []) {
    if (e.dia_inteiro && e.tipo === "tarefa") continue; // tarefa do dia não ocupa horário
    const parede = (s: string) => Date.parse(s.slice(0, 19) + OFFSET); // hora de parede → real
    const ini = parede(e.inicio);
    const f = e.dia_inteiro ? ini + 24 * 3600e3 : e.fim ? parede(e.fim) : ini + 60 * 60e3;
    out.push([ini, f]);
  }
  return out;
}

async function ocupadosNoGoogle(escritorioId: string, inicio: string, fim: string): Promise<[number, number][]> {
  const g = await tokenGoogle(escritorioId);
  if (!g) return [];
  const r = await fetch("https://www.googleapis.com/calendar/v3/freeBusy", {
    method: "POST",
    headers: { Authorization: `Bearer ${g.token}`, "Content-Type": "application/json" },
    body: JSON.stringify({ timeMin: `${inicio}T00:00:00${OFFSET}`, timeMax: `${fim}T00:00:00${OFFSET}`, timeZone: TZ, items: [{ id: g.calendarId }] }),
  });
  if (!r.ok) throw new Error(`freeBusy ${r.status}: ${await r.text()}`);
  const j = await r.json();
  return (j?.calendars?.[g.calendarId]?.busy ?? []).map((b: { start: string; end: string }) => [Date.parse(b.start), Date.parse(b.end)]);
}

// deno-lint-ignore no-explicit-any
async function consultarHorarios(ctx: Ctx, e: any) {
  const formato = e?.formato === "Presencial" ? "Presencial" : "Online";
  const pode = await podeOferecer(ctx, formato);
  if (!pode.ok) return { permitido: false, orientacao: pode.motivo };
  const lista = await horariosLivres(ctx, CONSULTA.quantosOferecer, Math.max(0, Number(e?.pular ?? 0)));
  if (!lista.length) {
    return { permitido: true, horarios: [], orientacao: "Não há horários livres nos próximos dias. Diga que o Dr. Breno vai retornar para combinar um horário, e chame encaminhar_para_humano." };
  }
  return {
    permitido: true,
    formato,
    duracao: `${CONSULTA.duracaoMin} minutos`,
    horarios: lista.map((h) => ({ id: `${h.data}T${hhmm(h.min)}`, rotulo: rotuloHorario(h.data, h.min) })),
    orientacao: "Ofereça estes horários (horário de Brasília) e peça para escolher.",
  };
}

// ------------------------------------------------------------ agendar

// deno-lint-ignore no-explicit-any
async function agendarConsulta(ctx: Ctx, e: any) {
  const formato = e?.formato === "Presencial" ? "Presencial" : "Online";
  const pode = await podeOferecer(ctx, formato);
  if (!pode.ok) return { agendado: false, orientacao: pode.motivo };
  const f = pode.f;

  const m = /^(\d{4}-\d{2}-\d{2})T(\d{2}):(\d{2})$/.exec(String(e?.horario_id ?? ""));
  if (!m) return { agendado: false, orientacao: "Horário inválido. Use um id de consultar_horarios." };
  const data = m[1], min = Number(m[2]) * 60 + Number(m[3]);

  // Confere de novo: o horário pode ter sido ocupado enquanto o cliente escolhia.
  // Sem espalhar e com antecedência folgada: vale o horário que foi oferecido minutos antes.
  const livres = await horariosLivres(ctx, 500, 0, { espalhar: false, antecedenciaHoras: 1 });
  if (!livres.some((h) => h.data === data && h.min === min)) {
    return { agendado: false, orientacao: "Esse horário acabou de ser ocupado. Chame consultar_horarios e ofereça outros." };
  }

  const { data: jaTem } = await sb.from("evento").select("id").eq("lead_id", ctx.conversa.lead_id)
    .neq("situacao", "cancelada").gte("inicio", `${agoraLocal().data}T00:00:00+00:00`).limit(1);
  if (jaTem?.length) return { agendado: false, orientacao: "Este cliente já tem consulta marcada. Para remarcar, chame encaminhar_para_humano." };

  const nome = f.nome ?? ctx.conversa.wa_nome ?? ctx.conversa.telefone;
  const titulo = `Consulta inicial — ${nome} (PAD)`;
  const descricao = [
    `Agendada pela assistente do WhatsApp.`,
    `Cliente: ${nome} — WhatsApp ${ctx.conversa.telefone}${e?.email ? ` — ${e.email}` : ""}`,
    `Cidade: ${f.cidade ?? "?"}/${f.uf ?? "?"} · ${formato}`,
    f.resumo ? `Resumo: ${f.resumo}` : "",
    `Ficha: ${SISTEMA_URL}/#/ficha/${ctx.conversa.ficha_id}`,
  ].filter(Boolean).join("\n");

  let linkMeet: string | null = null, googleId: string | null = null, googleDono: string | null = null;
  try {
    const g = await criarEventoGoogle(ctx.escritorioId, { titulo, descricao, data, min, online: formato === "Online", email: e?.email });
    if (g) ({ link: linkMeet, id: googleId, dono: googleDono } = g);
  } catch (err) {
    console.error("google", err);
  }
  if (formato === "Online" && !linkMeet) {
    await avisarPorEmail(`Consulta sem link do Meet — ${nome}`,
      `<p>A consulta de ${escHtml(nome)} em ${rotuloHorario(data, min)} foi marcada, mas o Google não gerou o link do Meet. Gere o link e envie ao cliente pelo WhatsApp.</p>`);
  }

  const { data: ev, error } = await sb.from("evento").insert({
    escritorio_id: ctx.escritorioId, tipo: "reuniao", subtipo: "consulta_inicial", origem: "whatsapp-bot",
    titulo, descricao,
    inicio: paredeDB(data, min), fim: paredeDB(data, min + CONSULTA.duracaoMin),
    local: formato === "Presencial" ? ENDERECO : "Online (Google Meet)",
    link_sala: linkMeet, lead_id: ctx.conversa.lead_id, urgencia: "normal",
    convidado_email: e?.email ?? null, google_event_id: googleId,
  }).select("id").single();
  if (error) {
    if (googleId) await apagarEventoGoogle(ctx.escritorioId, googleId).catch((e2) => console.error("desfazer google", e2));
    throw error;
  }

  // Vincula ao Google para a sincronização do sistema não duplicar o compromisso.
  if (googleId && googleDono) {
    await sb.from("google_link").insert({ dono_id: googleDono, qual: "evento", ref: ev.id, google_id: googleId });
  }

  await sb.from("lead").update({ etapa: "consulta", atualizado_em: new Date().toISOString() }).eq("id", ctx.conversa.lead_id);
  await gravarFicha(ctx, { formato, encaminhamento: "Agendou automaticamente" });
  await registrarConversao(ctx.conversa.id, ctx.conversa.gclid, CONVERSAO.consulta);

  const rotulo = rotuloHorario(data, min);
  await avisarPorEmail(`Consulta marcada pela assistente — ${nome}, ${rotulo}`,
    `<p><b>${escHtml(nome)}</b> — ${formato} — ${rotulo} (${CONSULTA.duracaoMin} min).</p>` +
    `<p>${escHtml(f.resumo ?? "")}</p><p><a href="${SISTEMA_URL}/#/agenda">Abrir a Agenda</a></p>`);

  return {
    agendado: true,
    quando: `${rotulo} (horário de Brasília)`,
    duracao: `${CONSULTA.duracaoMin} minutos`,
    formato,
    ...(formato === "Online" ? { link_meet: linkMeet ?? "o link será enviado por aqui antes da consulta" } : { endereco: ENDERECO }),
    orientacao: "Confirme com a pessoa usando exatamente estes dados. Lembre que a consulta é gratuita e que, para remarcar, basta responder aqui.",
  };
}

// ============================================================ Google Agenda

async function tokenGoogle(escritorioId: string): Promise<{ token: string; calendarId: string; dono: string } | null> {
  const { data: conta } = await sb.from("google_conta").select("refresh_token, calendar_id, dono_id")
    .eq("escritorio_id", escritorioId).eq("ativo", true).not("refresh_token", "is", null).limit(1).maybeSingle();
  if (!conta) return null;
  const r = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      client_id: Deno.env.get("GOOGLE_CLIENT_ID")!, client_secret: Deno.env.get("GOOGLE_CLIENT_SECRET")!,
      refresh_token: conta.refresh_token, grant_type: "refresh_token",
    }),
  });
  if (!r.ok) throw new Error(`token Google ${r.status}: ${await r.text()}`);
  const j = await r.json();
  return { token: j.access_token, calendarId: conta.calendar_id || "primary", dono: conta.dono_id };
}

async function criarEventoGoogle(
  escritorioId: string,
  o: { titulo: string; descricao: string; data: string; min: number; online: boolean; email?: string },
): Promise<{ id: string; link: string | null; dono: string } | null> {
  const g = await tokenGoogle(escritorioId);
  if (!g) return null;
  const corpo: Record<string, unknown> = {
    summary: o.titulo,
    description: o.descricao,
    start: { dateTime: realISO(o.data, o.min), timeZone: TZ },
    end: { dateTime: realISO(o.data, o.min + CONSULTA.duracaoMin), timeZone: TZ },
    reminders: { useDefault: true },
  };
  if (o.online) {
    corpo.conferenceData = { createRequest: { requestId: crypto.randomUUID(), conferenceSolutionKey: { type: "hangoutsMeet" } } };
  }
  if (o.email && /^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(o.email)) corpo.attendees = [{ email: o.email }];

  const r = await fetch(
    `https://www.googleapis.com/calendar/v3/calendars/${encodeURIComponent(g.calendarId)}/events?conferenceDataVersion=1&sendUpdates=${corpo.attendees ? "all" : "none"}`,
    { method: "POST", headers: { Authorization: `Bearer ${g.token}`, "Content-Type": "application/json" }, body: JSON.stringify(corpo) },
  );
  if (!r.ok) throw new Error(`evento Google ${r.status}: ${await r.text()}`);
  const ev = await r.json();
  const link = ev.hangoutLink ?? ev.conferenceData?.entryPoints?.find((p: { entryPointType: string }) => p.entryPointType === "video")?.uri ?? null;
  return { id: ev.id, link, dono: g.dono };
}

async function apagarEventoGoogle(escritorioId: string, id: string) {
  const g = await tokenGoogle(escritorioId);
  if (!g) return;
  await fetch(`https://www.googleapis.com/calendar/v3/calendars/${encodeURIComponent(g.calendarId)}/events/${encodeURIComponent(id)}`,
    { method: "DELETE", headers: { Authorization: `Bearer ${g.token}` } });
}

// ============================================================ humano e avisos

async function encaminharHumano(ctx: Ctx, motivo: string) {
  await sb.from("bot_conversa").update({ estado: "humano", atualizado_em: new Date().toISOString() }).eq("id", ctx.conversa.id);
  ctx.conversa.estado = "humano";
  await avisarPorEmail(`WhatsApp: ${ctx.conversa.wa_nome ?? ctx.conversa.telefone} precisa de você`,
    `<p>A assistente passou a conversa para você e ficou em silêncio neste número.</p>` +
    `<p><b>Motivo:</b> ${escHtml(motivo)}</p><p>WhatsApp: ${ctx.conversa.telefone}</p>` +
    `<p><a href="${SISTEMA_URL}/#/captacao">Abrir a Captação</a></p>`);
  return { encaminhado: true, orientacao: "Diga que o Dr. Breno vai continuar o atendimento pessoalmente e retorna em breve." };
}

// deno-lint-ignore no-explicit-any
/* Em que pé está o caso: na trilha do procedimento é a fase; na do direito negado
   é o que a administração respondeu. O e-mail mostra o que existir. */
// deno-lint-ignore no-explicit-any
const emQuePe = (f: Record<string, any>) =>
  ehPrevidenciario(f) ? (f.situacao_inss ?? "—")
    : ehDireitoNegado(f) ? (f.situacao_pedido ?? "—") : (f.fase ?? "—");

/* A linha de quem é a pessoa: no servidor, o órgão e o cargo; no INSS, como contribui. */
// deno-lint-ignore no-explicit-any
const linhaVinculo = (f: Record<string, any>) => ehPrevidenciario(f)
  ? [f.vinculo_inss, f.idade ? `${f.idade} anos` : null, f.papel].filter(Boolean).join(" · ") || "—"
  : [f.ente, f.orgao, f.cargo].filter(Boolean).join(" · ") || "—";

// deno-lint-ignore no-explicit-any
async function avisarUrgencia(ctx: Ctx, f: Record<string, any>, u: Urgencia) {
  await avisarPorEmail(`🔴 URGENTE — ${f.assunto ?? f.area_triagem ?? "Servidor público"}: ${f.nome ?? ctx.conversa.wa_nome ?? ctx.conversa.telefone}`,
    `<p><b>Motivo:</b> ${escHtml(u.motivos.join("; "))}</p>` +
    `<p><b>WhatsApp:</b> <a href="https://wa.me/${ctx.conversa.telefone}">${ctx.conversa.telefone}</a><br>` +
    `<b>Vínculo:</b> ${escHtml(linhaVinculo(f))}<br>` +
    `<b>Assunto:</b> ${escHtml(f.assunto ?? "—")} · <b>Situação:</b> ${escHtml(emQuePe(f))}</p>` +
    (u.alertas.length ? `<p><b>Para conferir:</b><br>${u.alertas.map(escHtml).join("<br>")}</p>` : "") +
    `<p><a href="${SISTEMA_URL}/#/ficha/${ctx.conversa.ficha_id}">Abrir a ficha</a></p>`);
}

// deno-lint-ignore no-explicit-any
async function avisarTriagemConcluida(ctx: Ctx, f: Record<string, any>, u: Urgencia, resumo: string, oferecendo = false) {
  await avisarPorEmail(`Triagem concluída — ${f.nome ?? ctx.conversa.telefone} (${u.nivel})`,
    `<p>${escHtml(resumo)}</p>` +
    `<p><b>Cidade:</b> ${escHtml(`${f.cidade ?? "?"}/${f.uf ?? "?"}`)} · <b>Assunto:</b> ${escHtml(f.assunto ?? "—")} · <b>Situação:</b> ${escHtml(emQuePe(f))}</p>` +
    (u.alertas.length ? `<p><b>Para conferir:</b><br>${u.alertas.map(escHtml).join("<br>")}</p>` : "") +
    (oferecendo
      ? `<p>Fora do expediente: a assistente está oferecendo horários. Se ele marcar, chega outro e-mail; se não, retome por aqui.</p>`
      : `<p>O cliente foi informado de que você vai analisar e retornar para marcar.</p>`) +
    `<p><a href="${SISTEMA_URL}/#/ficha/${ctx.conversa.ficha_id}">Abrir a ficha</a> · ` +
    `<a href="https://wa.me/${ctx.conversa.telefone}">Responder no WhatsApp</a></p>`);
}

async function avisarPorEmail(assunto: string, html: string) {
  const chave = Deno.env.get("RESEND_API_KEY");
  if (!chave) { console.error("RESEND_API_KEY ausente; e-mail não enviado:", assunto); return; }
  const r = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: { Authorization: `Bearer ${chave}`, "Content-Type": "application/json" },
    body: JSON.stringify({
      from: Deno.env.get("ALERTA_EMAIL_DE"), to: Deno.env.get("ALERTA_EMAIL_PARA"), subject: assunto, html,
    }),
  });
  if (!r.ok) console.error("falha no e-mail", r.status, await r.text());
}

function escHtml(s: string): string {
  return String(s).replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]!));
}

// ============================================================ envio pelo WhatsApp

/** Envia texto pelo Z-API e registra no histórico. `porHumano` é quem escreveu da tela. */
// deno-lint-ignore no-explicit-any
async function enviarTexto(conversa: any, texto: string, porHumano: string | null = null): Promise<{ ok: boolean; erro?: string }> {
  const partes = texto.match(/[\s\S]{1,3800}(?=\s|$)|[\s\S]{1,3800}/g) ?? [texto];
  let falha: string | undefined;
  for (const parte of partes) {
    const r = await fetch(`${ZAPI}/send-text`, {
      method: "POST",
      headers: ZAPI_CABECALHO,
      body: JSON.stringify({ phone: conversa.telefone, message: parte.trim(), delayTyping: 2 }),
    });
    const j = await r.json().catch(() => ({}));
    if (!r.ok || j?.error) {   // o Z-API às vezes devolve 200 com erro no corpo
      console.error("falha ao enviar WhatsApp", r.status, JSON.stringify(j));
      falha = j?.error ?? j?.message ?? `o Z-API respondeu ${r.status}`;
      continue;
    }
    await sb.from("bot_mensagem").insert({
      conversa_id: conversa.id, wamid: j?.messageId ?? null, direcao: "saida",
      tipo: porHumano ? "humano" : "text", texto: parte.trim(), processada: true,
    });
  }
  return falha ? { ok: false, erro: falha } : { ok: true };
}

/** Marca como lida no celular, para o Dr. Breno não ver aviso do que a assistente já tratou. */
async function marcarComoLida(telefone: string, messageId?: string) {
  if (!messageId) return;
  await fetch(`${ZAPI}/read-message`, {
    method: "POST", headers: ZAPI_CABECALHO,
    body: JSON.stringify({ phone: telefone, messageId }),
  });
}
