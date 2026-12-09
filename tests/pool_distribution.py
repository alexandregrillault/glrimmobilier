# Lead envoyé du pool (distribution automatique du 09/12/2026) : la ligne « Premier appel » dit
# quand il est arrivé chez le vendeur, pas seulement sa vieille date de réception. Bureau et iPhone.
# Lancer : ~/glr-pige-robot/.venv/bin/python tests/pool_distribution.py [dossier des captures]
import datetime, pathlib, sys
from playwright.sync_api import sync_playwright
ICI = pathlib.Path(__file__).resolve().parent
INDEX = ICI.parent / 'index.html'
SORTIE = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else ICI
M = datetime.datetime.now(datetime.timezone.utc)
iso = lambda d: (M - datetime.timedelta(days=d)).isoformat()
def lead(i, nom, recu, depuis):
    p, f = nom.split(' ')
    return {'id': i, 'nom': nom, 'prenom': p, 'nom_famille': f, 'statut': 'Nouveau', 'vendeur': 'Louis', 'recu_le': iso(recu),
            'date_lead': iso(recu)[:10], 'vendeur_depuis': iso(depuis), 'statut_maj': iso(depuis), 'vendeur_historique': [], 'appels': []}
LEADS = [lead('p1', 'Pool Envoye', 24, 0), lead('n1', 'Tout Neuf', 0, 0)]
attendu_pool = 'arrivé chez toi le ' + (M.astimezone().date()).strftime('%d/%m')
erreurs = []
with sync_playwright() as p:
    nav = p.chromium.launch()
    for nom, vp in (('bureau', {'width': 1400, 'height': 1000}), ('iphone', {'width': 390, 'height': 844})):
        page = nav.new_page(viewport=vp, timezone_id='Europe/Paris', locale='fr-FR')
        page.on('pageerror', lambda e: erreurs.append(f'{nom} : {e}'))
        page.route('**/*', lambda r: r.continue_() if 'supabase.co' not in r.request.url else r.fulfill(status=200, content_type='application/json', body='[]'))
        page.goto(INDEX.as_uri())
        page.evaluate("""ls => { _hideLogin(); MON_ROLE = { prenom: 'Louis', role: 'commercial' }; goTo('equipe-leads', null);
            renderEquipeLeads = async () => {}; _eqLeads = ls; _eqSelectionsAll = []; _eqSelections = {}; renderEqNotifs(); }""", LEADS)
        t = page.evaluate("document.getElementById('eq-notif-liste').innerText")
        if 'Premier appel — Pool Envoye' not in t: erreurs.append(f'{nom} : ligne du lead du pool absente')
        if 'arrivé chez toi le' not in t: erreurs.append(f'{nom} : date d’arrivée absente : {t[:400]!r}')
        if 'Nouveau lead reçu le' not in t: erreurs.append(f'{nom} : le lead neuf a perdu son libellé')
        if 'toujours sans premier appel' in t: erreurs.append(f'{nom} : lead du pool affiché en retard dès son arrivée')
        if page.evaluate("document.documentElement.scrollWidth > window.innerWidth + 1"): erreurs.append(f'{nom} : déborde en largeur')
        page.screenshot(path=str(SORTIE / f'pool_distribution_{nom}.png'))
        page.close()
    nav.close()
print('\n'.join(erreurs) if erreurs else 'Lead envoyé du pool : tout est bon (bureau et iPhone).')
sys.exit(1 if erreurs else 0)
