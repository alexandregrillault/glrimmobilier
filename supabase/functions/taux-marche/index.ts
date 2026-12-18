// Bon taux national par durée (15/20/25 ans), scrapé depuis le baromètre Meilleurtaux.
// Mis en cache 24h dans simulateur_taux_marche (le baromètre est mis à jour chaque semaine côté Meilleurtaux) :
// on ne re-scrape que si le cache a plus de 24h ou si ?force=1. Si le scrape échoue (site indisponible,
// tableau introuvable), on retombe sur le dernier cache connu (marqué stale:true) plutôt que de casser le simulateur.
// GET            → { t15, t20, t25, date_site, fetched_at, cache, stale? }
// GET ?force=1    → force un nouveau scrape même si le cache est frais
//
// Version 2, PRÉPARÉE le 18/12/2026, NON DÉPLOYÉE (attend « déploie » d'Alex) : la page budget du site
// (https://www.glrimmobilier.com/budget/) est ajoutée aux origines autorisées. Avant, la réponse portait
// l'origine du CRM seulement, le navigateur la bloquait et la page calculait avec ses taux de secours.
// Rien d'autre ne change. Version 1 en ligne : anciennes/index_v1.ts.
import { createClient } from 'jsr:@supabase/supabase-js@2';

const ALLOWED = ['https://alexandregrillault.github.io', 'https://www.glrimmobilier.com', 'http://localhost', 'http://127.0.0.1', 'null'];
function cors(req: Request) {
  const o = req.headers.get('origin') || '';
  const ok = ALLOWED.some(a => o === a || o.startsWith(a + ':')) || o === '';
  return { 'Access-Control-Allow-Origin': ok ? (o || '*') : 'https://alexandregrillault.github.io', 'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type', 'Access-Control-Allow-Methods': 'GET, OPTIONS', 'Vary': 'Origin' };
}
function json(obj: unknown, status: number, H: Record<string, string>) {
  return new Response(JSON.stringify(obj), { status, headers: { ...H, 'Content-Type': 'application/json' } });
}

const CACHE_MS = 24 * 3600 * 1000;
const SRC = 'https://www.meilleurtaux.com/credit-immobilier/barometre-des-taux.html';

async function scrape() {
  const r = await fetch(SRC, { headers: { 'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0 Safari/537.36' } });
  if (!r.ok) throw new Error('site meilleurtaux ' + r.status);
  const html = await r.text();
  const tableM = html.match(/summary="Tableau des taux immobiliers par dur[ée]e[^"]*"[\s\S]*?<\/table>/i);
  if (!tableM) throw new Error('tableau des taux introuvable (page modifiée)');
  const table = tableM[0];
  const taux: Record<string, number> = {};
  const rowRe = /<td><strong>(\d+)\s*ans<\/strong><\/td>\s*<td>([\d,]+)\s*%<\/td>/g;
  let m: RegExpExecArray | null;
  while ((m = rowRe.exec(table))) {
    taux[m[1]] = parseFloat(m[2].replace(',', '.'));
  }
  if (!taux['15'] || !taux['20'] || !taux['25']) throw new Error('durées manquantes dans le tableau scrapé');
  const dateM = html.match(/id="dyn_date_2">([\d/]{8,10})</);
  return { t15: taux['15'], t20: taux['20'], t25: taux['25'], date_site: dateM ? dateM[1] : null };
}

Deno.serve(async (req: Request) => {
  const H = cors(req);
  if (req.method === 'OPTIONS') return new Response('ok', { headers: H });
  const sb = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
  const force = new URL(req.url).searchParams.get('force') === '1';
  let cached: any = null;
  try {
    const { data } = await sb.from('simulateur_taux_marche').select('*').eq('id', 1).maybeSingle();
    cached = data;
  } catch (_e) { /* table pas encore lisible : on retente le scrape quand même */ }

  const fresh = cached && cached.fetched_at && (Date.now() - new Date(cached.fetched_at).getTime() < CACHE_MS);
  if (fresh && !force) {
    return json({ t15: cached.t15, t20: cached.t20, t25: cached.t25, date_site: cached.date_site, fetched_at: cached.fetched_at, cache: true }, 200, H);
  }

  try {
    const r = await scrape();
    const fetched_at = new Date().toISOString();
    await sb.from('simulateur_taux_marche').upsert({ id: 1, ...r, fetched_at });
    return json({ ...r, fetched_at, cache: false }, 200, H);
  } catch (e) {
    if (cached) {
      return json({ t15: cached.t15, t20: cached.t20, t25: cached.t25, date_site: cached.date_site, fetched_at: cached.fetched_at, cache: true, stale: true, error: String(e) }, 200, H);
    }
    return json({ error: String(e) }, 502, H);
  }
});
