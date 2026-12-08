# Réattribution depuis « Mes activités » (demande d'Alex du 08/12/2026) : un gérant coche des lignes
# « Premier appel » et les transfère à un autre vendeur ; un vendeur ne voit pas la liste. Bureau et iPhone.
# Lancer : ~/glr-pige-robot/.venv/bin/python tests/reattribution_activites.py [dossier des captures]
import datetime, json, pathlib, sys, urllib.parse
from playwright.sync_api import sync_playwright

ICI = pathlib.Path(__file__).resolve().parent
INDEX = ICI.parent / 'index.html'
SORTIE = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else ICI
MAINTENANT = datetime.datetime.now(datetime.timezone.utc)

def uid(c): return f'00000000-0000-4000-8000-00000000000{c}'
A, B, C = uid('a'), uid('b'), uid('c')
def lead(i, nom):
    p, f = nom.split(' ')
    recu = (MAINTENANT - datetime.timedelta(hours=3)).isoformat()
    return {'id': i, 'nom': nom, 'prenom': p, 'nom_famille': f, 'statut': 'Nouveau', 'vendeur': 'Alexandre',
            'vendeur_depuis': recu, 'vendeur_historique': [], 'date_lead': recu[:10], 'recu_le': recu, 'appels': []}
LEADS = [lead(A, 'Anne Alpha'), lead(B, 'Bruno Beta'), lead(C, 'Chloe Gamma')]
VENDEURS = [{'id': 'v0', 'prenom': 'Alexandre', 'nom': 'G'}, {'id': 'v1', 'prenom': 'Louis', 'nom': 'G'}, {'id': 'v2', 'prenom': 'Jules', 'nom': 'F'}]

erreurs = []
with sync_playwright() as p:
    nav = p.chromium.launch()
    for nom, vp in (('bureau', {'width': 1400, 'height': 1000}), ('iphone', {'width': 390, 'height': 844})):
        page = nav.new_page(viewport=vp, timezone_id='Europe/Paris', locale='fr-FR')
        page.on('pageerror', lambda e: erreurs.append(f'{nom} : {e}'))
        page.on('dialog', lambda d: d.accept())
        patchs = {}
        def repond(r):
            u, m = urllib.parse.unquote(r.request.url), r.request.method
            if 'supabase.co' not in u: return r.continue_()
            if '/rest/v1/contacts' in u and m == 'GET' and 'id=in.(' in u:
                ids = u.split('id=in.(')[1].split(')')[0].split(',')
                return r.fulfill(status=200, content_type='application/json', body=json.dumps([l for l in LEADS if l['id'] in ids]))
            if '/rest/v1/contacts' in u and m == 'PATCH':
                i = u.split('id=eq.')[1].split('&')[0]
                patchs[i] = json.loads(r.request.post_data)
                return r.fulfill(status=200, content_type='application/json', body=json.dumps([{'id': i, 'vendeur': patchs[i]['vendeur']}]))
            return r.fulfill(status=200, content_type='application/json', body='[]')
        page.route('**/*', repond)
        page.goto(INDEX.as_uri())
        page.evaluate("""([ls, vd]) => {
            _hideLogin(); MON_ROLE = { prenom: 'Alexandre', role: 'gerant' }; data.vendeurs = vd;
            goTo('equipe-leads', null);
            renderEquipeLeads = async () => { _eqLeads = _eqLeads.filter(l => l.vendeur === 'Alexandre'); renderEqNotifs(); };
            _eqLeads = JSON.parse(JSON.stringify(ls)); _eqSelectionsAll = []; _eqSelections = {};
            renderEqNotifs();
        }""", [LEADS, VENDEURS])
        cases = page.locator('#eq-notif-liste .eq-act-case')
        if cases.count() < 3: erreurs.append(f'{nom} : {cases.count()} cases au lieu de 3'); page.close(); continue
        page.evaluate("id => eqActCocher(id, true)", A)
        page.evaluate("id => eqActCocher(id, true)", B)
        liste = page.locator('#eq-notif-liste select', has_text='Réattribuer à')
        if liste.count() != 1: erreurs.append(f'{nom} : liste « Réattribuer à… » absente'); page.close(); continue
        if page.evaluate("document.documentElement.scrollWidth > window.innerWidth + 1"): erreurs.append(f'{nom} : déborde en largeur')
        liste.scroll_into_view_if_needed()
        page.screenshot(path=str(SORTIE / f'reattribution_activites_{nom}.png'))
        liste.select_option('Louis')
        page.wait_for_timeout(800)
        if sorted(patchs) != sorted([A, B]): erreurs.append(f'{nom} : fiches transférées {sorted(patchs)}')
        if any(p.get('vendeur') != 'Louis' for p in patchs.values()): erreurs.append(f'{nom} : mauvais vendeur {patchs}')
        h = (patchs.get(A) or {}).get('vendeur_historique') or []
        if not h or h[-1].get('vendeur') != 'Alexandre': erreurs.append(f'{nom} : historique {h}')
        if page.evaluate("_eqActSel.size"): erreurs.append(f'{nom} : des lignes restent cochées')
        t = page.evaluate("document.getElementById('eq-notif-liste').innerText")
        if 'Anne Alpha' in t or 'Bruno Beta' in t: erreurs.append(f'{nom} : les fiches transférées restent dans les activités')
        if 'Chloe Gamma' not in t: erreurs.append(f'{nom} : la fiche non cochée a disparu')
        # Un vendeur (pas gérant) ne voit pas la liste
        page.evaluate("MON_ROLE = { prenom: 'Alexandre', role: 'vendeur' }; _eqActSel.add(%r); renderEqNotifs()" % C)
        if page.locator('#eq-notif-liste select', has_text='Réattribuer à').count(): erreurs.append(f'{nom} : un vendeur voit « Réattribuer à… »')
        page.close()
    nav.close()
print('\n'.join(erreurs) if erreurs else 'Réattribution depuis les activités : tout est bon (bureau et iPhone).')
sys.exit(1 if erreurs else 0)
