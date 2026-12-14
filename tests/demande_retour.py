# Test « Revenu le … » sous la date de demande (demande d'Alex du 14/12/2026) :
# Mes leads et onglet Contacts, bureau et iPhone.
# Lancer : ~/glr-pige-robot/.venv/bin/python tests/demande_retour.py [dossier des captures]
import json, pathlib, sys
from playwright.sync_api import sync_playwright

ICI = pathlib.Path(__file__).resolve().parent
INDEX = ICI.parent / 'index.html'
SORTIE = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else ICI

LEADS = [
    # une seule demande
    {'id': 'a', 'nom': 'Client Une Fois', 'email': 'a@x.fr', 'lieu': 'Clamart (92140)', 'statut': 'Nouveau', 'vendeur': 'Théophile',
     'date_lead': '2026-12-10', 'recu_le': '2026-12-10T08:00:00Z', 'recu_par': [{'vendeur': 'Théophile', 'le': '2026-12-10T08:00:00Z'}]},
    # deux demandes le même jour : pas de « revenu »
    {'id': 'b', 'nom': 'Client Même Jour', 'email': 'b@x.fr', 'lieu': 'Sceaux (92330)', 'statut': 'Nouveau', 'vendeur': 'Théophile',
     'date_lead': '2026-12-12', 'recu_le': '2026-12-12T16:00:00Z', 'recu_par': [{'vendeur': 'Anais', 'le': '2026-12-12T08:00:00Z'}, {'vendeur': 'Théophile', 'le': '2026-12-12T16:00:00Z'}]},
    # revenu une fois
    {'id': 'c', 'nom': 'Client Revenu', 'email': 'c@x.fr', 'lieu': 'Antony (92160)', 'statut': 'Suivi', 'vendeur': 'Théophile',
     'date_lead': '2026-12-03', 'recu_le': '2026-12-13T13:56:26Z', 'recu_par': [{'vendeur': 'Madina', 'le': '2026-12-03T09:42:20Z'}, {'vendeur': 'Théophile', 'le': '2026-12-13T13:56:26Z'}]},
    # revenu trois fois (4e demande), date_lead antérieure au premier recu_par, dernier à 23 h 38 UTC = 14/12 à Paris
    {'id': 'd', 'nom': 'Client Fidèle', 'email': 'd@x.fr', 'lieu': 'Drancy (93700)', 'statut': 'Sans réponse', 'vendeur': 'Théophile',
     'date_lead': '2026-06-12', 'recu_le': '2026-12-13T23:38:50Z', 'recu_par': [{'vendeur': 'Louis', 'le': '2026-09-01T07:37:25Z'}, {'vendeur': 'Alexandre', 'le': '2026-11-14T23:48:44Z'}, {'vendeur': 'Théophile', 'le': '2026-12-13T23:38:50Z'}]},
    # ancienne fiche sans recu_par
    {'id': 'e', 'nom': 'Client Ancien', 'email': 'e@x.fr', 'lieu': 'Paris', 'statut': 'Nouveau', 'vendeur': 'Théophile', 'date_lead': '2026-09-01'},
]
ATTENDU = {'a': '', 'b': '', 'c': 'Revenu le 13/12/2026', 'd': 'Revenu le 14/12/2026 · 4e demande', 'e': ''}

erreurs = []
with sync_playwright() as p:
    nav = p.chromium.launch()
    for nom, vp in (('bureau', {'width': 1400, 'height': 1000}), ('iphone', {'width': 390, 'height': 844})):
        page = nav.new_page(viewport=vp, timezone_id='Europe/Paris', locale='fr-FR')
        page.on('pageerror', lambda e: erreurs.append(f'{nom} : {e}'))
        page.route('**/*', lambda r: r.fulfill(status=200, content_type='application/json', body='[]') if 'supabase.co' in r.request.url else r.continue_())
        page.goto(INDEX.as_uri())
        if nom == 'bureau':
            res = page.evaluate("""() => [...document.querySelectorAll('script:not([src])')].map((s, i) => {
                try { new Function(s.textContent); return 'bloc ' + i + ' : ok'; } catch (e) { return 'bloc ' + i + ' : ' + e.message; } })""")
            erreurs += [x for x in res if not x.endswith(': ok')]
            print(len(res), 'blocs de script vérifiés')
        # la fonction seule
        for l in LEADS:
            t = page.evaluate("l => { const d = document.createElement('div'); d.innerHTML = demandeRetourHtml(l); return d.textContent; }", l)
            if t != ATTENDU[l['id']]: erreurs.append(f"{nom} : {l['id']} : attendu « {ATTENDU[l['id']]} », obtenu « {t} »")
        # Mes leads
        page.evaluate("""ls => { _hideLogin(); document.querySelectorAll('.page').forEach(x => x.classList.remove('active'));
            document.getElementById('page-equipe-leads').classList.add('active');
            _eqLeads = ls; _eqSelectionsAll = []; _eqSelections = {}; renderEquipeLeadsTable(); }""", LEADS)
        txt = page.locator('#eq-leads-tbody').inner_text()
        for k in ('Revenu le 13/12/2026', 'Revenu le 14/12/2026 · 4e demande'):
            if k not in txt: erreurs.append(f'{nom} : Mes leads sans « {k} »')
        if txt.count('Revenu le') != 2: erreurs.append(f'{nom} : Mes leads : {txt.count("Revenu le")} « Revenu le » au lieu de 2')
        if page.evaluate('document.documentElement.scrollWidth > innerWidth + 1') and nom == 'bureau': erreurs.append(f'{nom} : page plus large que l’écran')
        page.screenshot(path=str(SORTIE / f'demande_retour_leads_{nom}.png'))
        # Contacts
        page.evaluate("""c => { document.querySelectorAll('.page').forEach(x => x.classList.remove('active'));
            document.getElementById('page-contacts').classList.add('active'); window._contacts = c; renderContacts(); }""", [dict(l, vendeur="") for l in LEADS])
        txt = page.locator('#contacts-tbody').inner_text()
        if txt.count('Revenu le') != 2: erreurs.append(f'{nom} : Contacts : {txt.count("Revenu le")} « Revenu le » au lieu de 2')
        page.screenshot(path=str(SORTIE / f'demande_retour_contacts_{nom}.png'))
    nav.close()

if erreurs:
    print('ÉCHEC'); [print(' -', e) for e in erreurs]; sys.exit(1)
print('Revenu le … : tout est bon (Mes leads et Contacts, bureau et iPhone).')
