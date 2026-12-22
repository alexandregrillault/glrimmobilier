# Colonne « Honoraires GLR » de la liste des ventes (demande d'Alex du 22/12/2026) :
# honoraires HT facturés, taux, net après offre GLR ; tri ; bureau et iPhone.
# Lancer : ~/glr-pige-robot/.venv/bin/python tests/ventes_honoraires_glr.py [dossier des captures]
import pathlib, sys
from playwright.sync_api import sync_playwright

ICI = pathlib.Path(__file__).resolve().parent
INDEX = ICI.parent / 'index.html'
SORTIE = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else ICI

VENDEURS = [{'id': 'v1', 'prenom': 'Louis', 'nom': 'Test', 'tauxDefaut': 30}]
VENTES = [
    {'id': 'a', 'programme': 'Scène 3', 'client': 'Client A', 'vendeurId': 'v1', 'prix': 300000, 'tauxHonoraires': 5, 'honoraires': 15000,
     'offreGlr': 1000, 'taux': 30, 'date': '2026-10-10', 'statut': 'reservation', 'promoteur': 'Promo'},
    {'id': 'b', 'programme': 'Hameau du Lac', 'client': 'Client B', 'vendeurId': 'v1', 'prix': 646480, 'tauxHonoraires': 5, 'honoraires': 32324,
     'offreGlr': 0, 'taux': 30, 'date': '2026-10-12', 'statut': 'reservation', 'promoteur': 'Promo'},
]

erreurs = []
with sync_playwright() as p:
    nav = p.chromium.launch()
    for nom, vp in (('bureau', {'width': 1400, 'height': 900}), ('iphone', {'width': 390, 'height': 844})):
        page = nav.new_page(viewport=vp)
        page.on('pageerror', lambda e: erreurs.append(f'{nom} : {e}'))
        page.route('**/*', lambda r: r.fulfill(status=200, content_type='application/json', body='[]') if 'supabase.co' in r.request.url else r.continue_())
        page.goto(INDEX.as_uri())
        if nom == 'bureau':
            res = page.evaluate("""() => [...document.querySelectorAll('script:not([src])')].map((s, i) => {
                try { new Function(s.textContent); return 'ok'; } catch (e) { return 'bloc ' + i + ' : ' + e.message; } })""")
            erreurs += [x for x in res if x != 'ok']
        page.evaluate("""([vd, vt]) => { _hideLogin(); data.vendeurs = vd; data.ventes = vt.map(rowToVente);
            currentPeriod = 'tout'; goTo('ventes'); renderAllVentes(); }""", [VENDEURS, VENTES])
        entetes = page.eval_on_selector_all('#ventes-thead th', 'e => e.map(x => x.textContent.trim())')
        if not any(t.startswith('Honoraires GLR') for t in entetes): erreurs.append(f'{nom} : colonne absente {entetes}')
        idx = next(i for i, t in enumerate(entetes) if t.startswith('Honoraires GLR'))
        page.evaluate("sortVentes('honoraires')")
        cell = lambda r: page.eval_on_selector_all('#all-ventes-tbody tr', f'e => e.map(x => x.children[{idx}].innerText)')[r].replace('\u202f', ' ').replace('\xa0', ' ')
        c0, c1 = cell(0), cell(1)
        if '32 324' not in c0: erreurs.append(f'{nom} : tri décroissant attendu, 1re ligne {c0!r}')
        if '15 000' not in c1 or '5 % HT' not in c1 or 'net 14 000' not in c1: erreurs.append(f'{nom} : cellule avec offre {c1!r}')
        page.screenshot(path=str(SORTIE / f'ventes_honoraires_glr_{nom}.png'))
        print(nom, '|', c0.replace('\n', ' / '), '|', c1.replace('\n', ' / '))
    nav.close()

print('\n'.join(erreurs) if erreurs else 'TOUT EST BON')
sys.exit(1 if erreurs else 0)
