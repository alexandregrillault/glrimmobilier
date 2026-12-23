# « Sans réponse » n'est plus proposé dans les listes de statuts (décision d'Alex du
# 23/12/2026) : seul le bouton « Pas de réponse » le pose. Un client déjà en
# « Sans réponse » le garde affiché. Fiche client et action groupée, bureau et iPhone.
# Lancer : ~/glr-pige-robot/.venv/bin/python tests/statut_sans_reponse_liste.py [dossier des captures]
import pathlib, sys
from playwright.sync_api import sync_playwright

ICI = pathlib.Path(__file__).resolve().parent
INDEX = ICI.parent / 'index.html'
SORTIE = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else ICI
def lead(i, statut):
    return {'id': i, 'nom': 'Martin', 'prenom': 'Claire', 'statut': statut, 'vendeur': 'Louis', 'date_lead': '2026-12-01',
            'recu_le': '2026-12-01T10:00:00+01:00', 'statut_maj': '2026-12-10T10:00:00+01:00', 'rappel_le': '2026-12-30',
            'derniere_action_le': '2026-12-10T10:00:00+01:00', 'appels': [], 'messages_laisses': [], 'telephone': '06 12 34 56 78'}

erreurs = []
with sync_playwright() as p:
    nav = p.chromium.launch()
    for nom, vp in (('bureau', {'width': 1400, 'height': 1000}), ('iphone', {'width': 390, 'height': 844})):
        page = nav.new_page(viewport=vp, timezone_id='Europe/Paris', locale='fr-FR')
        page.on('pageerror', lambda e: erreurs.append(f'{nom} : {e}'))
        page.route('**/*', lambda r: r.continue_() if 'supabase.co' not in r.request.url else r.fulfill(status=200, content_type='application/json', body='[]'))
        page.goto(INDEX.as_uri())
        if nom == 'bureau':
            res = page.evaluate("""() => [...document.querySelectorAll('script:not([src])')].map((s, i) => {
                try { new Function(s.textContent); return 'ok'; } catch (e) { return 'bloc ' + i + ' : ' + e.message; } })""")
            erreurs += [x for x in res if x != 'ok']
        page.evaluate("ls => { _hideLogin(); _eqLeads = ls; _eqSelectionsAll = []; _eqSelections = {}; }", [lead('s', 'Suivi'), lead('r', 'Sans réponse')])
        options = "[...document.querySelectorAll('select[onchange^=\"eqLeadStatutChange\"] option')].map(o => o.value)"
        page.evaluate("eqOuvrirFiche('s')"); page.wait_for_timeout(300)
        o = page.evaluate(options)
        if 'Sans réponse' in o or 'Suivi' not in o: erreurs.append(f'{nom} : fiche Suivi, choix {o}')
        page.screenshot(path=str(SORTIE / f'statut_liste_{nom}.png'))
        page.evaluate("eqOuvrirFiche('r')"); page.wait_for_timeout(300)
        o = page.evaluate(options)
        sel = page.evaluate("document.querySelector('select[onchange^=\"eqLeadStatutChange\"]').value")
        if o.count('Sans réponse') != 1 or sel != 'Sans réponse': erreurs.append(f'{nom} : fiche Sans réponse, choix {o}, affiché {sel}')
        if 'Sans réponse' in page.evaluate("EQ_SEL_STATUTS"): erreurs.append(f'{nom} : encore dans l\'action groupée')
        page.close()
    nav.close()
print('\n'.join(erreurs) if erreurs else 'Tout est bon.')
sys.exit(1 if erreurs else 0)
