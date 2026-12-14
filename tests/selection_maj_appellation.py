# Mail « sélection mise à jour » : même appellation que la page (constat d'Alex du 14/12/2026 :
# Louis avait choisi « Monsieur Gabrien », l'aperçu disait encore « Bonjour Christophe »).
# Lancer : ~/glr-pige-robot/.venv/bin/python tests/selection_maj_appellation.py
import pathlib, sys
from playwright.sync_api import sync_playwright

INDEX = pathlib.Path(__file__).resolve().parent.parent / 'index.html'
LEAD = {'id': 'g', 'nom': 'Christophe gabrien', 'prenom': 'Christophe', 'nom_famille': 'gabrien', 'vendeur': 'Louis', 'email': 'c@x.fr'}
CAS = [('civilité + nom', {'prenom': 'Christophe', 'nomF': 'Gabrien', 'civ': 'Monsieur'}, 'Bonjour Monsieur Gabrien,'),
       ('prénom (par défaut)', {'prenom': 'Christophe', 'nomF': 'Gabrien', 'civ': ''}, 'Bonjour Christophe,')]
erreurs = []
with sync_playwright() as p:
    nav = p.chromium.launch()
    for nom, vp in (('bureau', {'width': 1400, 'height': 1000}), ('iphone', {'width': 390, 'height': 844})):
        page = nav.new_page(viewport=vp)
        page.on('pageerror', lambda e: erreurs.append(f'{nom} : {e}'))
        page.route('**/*', lambda r: r.fulfill(status=200, content_type='application/json', body='[]') if 'supabase.co' in r.request.url else r.continue_())
        page.goto(INDEX.as_uri())
        if nom == 'bureau':
            res = page.evaluate("""() => [...document.querySelectorAll('script:not([src])')].map((s, i) => {
                try { new Function(s.textContent); return 'ok'; } catch (e) { return 'bloc ' + i + ' : ' + e.message; } })""")
            erreurs += [x for x in res if x != 'ok']
        for cas, adr, attendu in CAS:
            txt = page.evaluate("""async ([l, adr]) => { _hideLogin();
                let el = document.getElementById('eq-sel-corps'); if (!el) { el = document.createElement('div'); el.id = 'eq-sel-corps'; document.body.appendChild(el); }
                _selCtx = { lead: l, adresse: adr };
                await _selEcranMiseAJour('tok', [{}, {}], 1, 0);
                const t = el.querySelector('textarea'); return t ? t.value : el.innerText; }""", [LEAD, adr])
            if not txt.startswith(attendu): erreurs.append(f'{nom} : {cas} : « {txt[:40]} »')
        page.close()
    nav.close()
if erreurs:
    print('ÉCHEC'); [print(' -', e) for e in erreurs]; sys.exit(1)
print('Mail de mise à jour : appellation suivie (bureau et iPhone).')
