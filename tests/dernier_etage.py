# Bouton « Dernier étage » sur la fiche client (demande d'Alex du 07/12/2026), question « Étage ou rez-de-jardin ? ».
# Lancer : ~/glr-pige-robot/.venv/bin/python tests/dernier_etage.py [dossier des captures]
import json, pathlib, sys
from playwright.sync_api import sync_playwright
ICI = pathlib.Path(__file__).resolve().parent
INDEX = ICI.parent / 'index.html'
SORTIE = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else ICI
LEADS = [{'id': 'c1', 'nom': 'Client Test', 'prenom': 'Client', 'nom_famille': 'Test', 'statut': 'Suivi', 'vendeur': 'Louis',
          'date_lead': '2026-12-07', 'lieu': 'Clamart (92140)', 'appels': [], 'qualif': {}}]
erreurs = []
with sync_playwright() as p:
    nav = p.chromium.launch()
    for nom, vp in (('bureau', {'width': 1280, 'height': 1000}), ('iphone', {'width': 390, 'height': 844})):
        page = nav.new_page(viewport=vp, locale='fr-FR', timezone_id='Europe/Paris')
        page.on('pageerror', lambda e: erreurs.append(f'{nom} : {e}'))
        patchs = []
        def repond(r):
            if 'supabase.co' not in r.request.url: return r.continue_()
            if r.request.method == 'PATCH': patchs.append(r.request.post_data or '')
            r.fulfill(status=200, content_type='application/json', body='[]')
        page.route('**/*', repond)
        page.goto(INDEX.as_uri())
        page.evaluate("ls => { _hideLogin(); _eqLeads = ls; _eqSelectionsAll = []; _eqSelections = {}; }", LEADS)
        page.evaluate("eqOuvrirFiche('c1')")
        page.evaluate("() => { if (typeof _eqCriteresOuverts !== 'undefined' && !_eqCriteresOuverts) eqCriteresBasculer(); }")
        bouton = page.locator("#eq-fiche-corps button", has_text='Dernier étage')
        if bouton.count() != 1: erreurs.append(f'{nom} : {bouton.count()} bouton « Dernier étage »'); page.close(); continue
        bouton.scroll_into_view_if_needed()
        bouton.click()
        page.wait_for_timeout(500)
        if page.evaluate("(_eqLeads[0].qualif || {}).etage_rdj") != 'dernier': erreurs.append(f'{nom} : choix non retenu')
        if not any('dernier' in d for d in patchs): erreurs.append(f'{nom} : choix non enregistré : {patchs}')
        if page.evaluate("document.documentElement.scrollWidth > window.innerWidth + 1"): erreurs.append(f'{nom} : déborde en largeur')
        page.locator("#eq-fiche-corps button", has_text='Dernier étage').scroll_into_view_if_needed()
        page.screenshot(path=str(SORTIE / f'dernier_etage_{nom}.png'))
        page.close()
    nav.close()
print('\n'.join(erreurs) if erreurs else 'Dernier étage : tout est bon (bureau et iPhone).')
sys.exit(1 if erreurs else 0)
