# Test des boutons « Messagerie » et « SMS / WhatsApp » de la fiche client (demande
# d'Alex du 23/12/2026) : un clic appelle la RPC contact_message_laisse avec le bon
# type, rien n'est écrit sur la fiche (ni statut, ni rappel), le message apparaît
# dans le bandeau « messages laissés » et dans l'historique, daté. Bureau et iPhone.
# Lancer : ~/glr-pige-robot/.venv/bin/python tests/messages_laisses.py [dossier des captures]
import datetime, json, pathlib, sys
from playwright.sync_api import sync_playwright

ICI = pathlib.Path(__file__).resolve().parent
INDEX = ICI.parent / 'index.html'
SORTIE = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else ICI

LEAD = {'id': 'm', 'nom': 'Martin', 'prenom': 'Claire', 'statut': 'Suivi', 'vendeur': 'Louis', 'date_lead': '2026-12-01',
        'recu_le': '2026-12-01T10:00:00+01:00', 'statut_maj': '2026-12-10T10:00:00+01:00', 'rappel_le': '2026-12-30',
        'derniere_action_le': '2026-12-10T10:00:00+01:00', 'appels': [], 'messages_laisses': [], 'telephone': '06 12 34 56 78'}

erreurs = []
with sync_playwright() as p:
    nav = p.chromium.launch()
    for nom, vp in (('bureau', {'width': 1400, 'height': 1000}), ('iphone', {'width': 390, 'height': 844})):
        page = nav.new_page(viewport=vp, timezone_id='Europe/Paris', locale='fr-FR')
        page.on('pageerror', lambda e: erreurs.append(f'{nom} : {e}'))
        rpc, patchs, base = [], [], []
        def repond(r):
            u, m = r.request.url, r.request.method
            if 'supabase.co' not in u: return r.continue_()
            if '/rpc/contact_message_laisse' in u:
                corps = json.loads(r.request.post_data)
                rpc.append((corps['p_id'], corps['p_type']))
                base.append({'le': datetime.datetime.now(datetime.timezone.utc).isoformat(), 'vendeur': 'Louis', 'type': corps['p_type']})
                return r.fulfill(status=200, content_type='application/json', body=json.dumps(base))
            if m == 'PATCH' and '/contacts' in u:
                patchs.append(json.loads(r.request.post_data))
            return r.fulfill(status=200, content_type='application/json', body='[]')
        page.route('**/*', repond)
        page.goto(INDEX.as_uri())
        if nom == 'bureau':
            res = page.evaluate("""() => [...document.querySelectorAll('script:not([src])')].map((s, i) => {
                try { new Function(s.textContent); return 'bloc ' + i + ' : ok'; } catch (e) { return 'bloc ' + i + ' : ' + e.message; } })""")
            erreurs += [x for x in res if not x.endswith(': ok')]
            print(len(res), 'blocs de script vérifiés')
        page.evaluate("l => { _hideLogin(); _eqLeads = [l]; _eqSelectionsAll = []; _eqSelections = {}; }", LEAD)
        page.evaluate("eqOuvrirFiche('m')")
        page.wait_for_timeout(400)
        page.get_by_role('button', name='Messagerie', exact=True).first.click()
        page.wait_for_timeout(500)
        page.get_by_role('button', name='SMS / WhatsApp', exact=True).first.click()
        page.wait_for_timeout(500)
        if rpc != [('m', 'messagerie'), ('m', 'sms')]: erreurs.append(f'{nom} : RPC appelée {rpc}')
        if patchs: erreurs.append(f'{nom} : la fiche a été modifiée : {patchs}')
        txt = page.inner_text('body')
        if '2 messages laissés' not in txt.lower(): erreurs.append(f'{nom} : bandeau des messages absent')
        if "Noté dans l'historique" not in txt: erreurs.append(f'{nom} : confirmation absente')
        # Historique : on le déplie
        page.evaluate("_eqHistoOuvert = true; _eqHistoRafraichir()")
        page.wait_for_timeout(600)
        h = page.inner_text('#eq-fiche-historique')
        if 'Message vocal laissé sur la messagerie' not in h: erreurs.append(f'{nom} : messagerie absente de l\'historique')
        if 'SMS / WhatsApp envoyé' not in h: erreurs.append(f'{nom} : SMS absent de l\'historique')
        if datetime.date.today().strftime('%d/%m/%Y') not in h: erreurs.append(f'{nom} : date du jour absente de l\'historique')
        page.locator('#eq-fiche-historique').scroll_into_view_if_needed()
        page.screenshot(path=str(SORTIE / f'messages_laisses_{nom}.png'))
        page.close()
    nav.close()

print('\n'.join(erreurs) if erreurs else 'Tout est bon.')
sys.exit(1 if erreurs else 0)
