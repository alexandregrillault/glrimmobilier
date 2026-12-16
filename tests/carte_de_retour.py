# Test de la pastille des programmes revenus dans la pige (14/12/2026, puis 16/12/2026 : « Revenu le
# JJ/MM/AAAA », rang à partir du 2e retour, aligné sur les clients, « Oui, aligne » d'Alex). Sans
# revenu_le, l'ancienne pastille « De retour » reste. « Nouveau » inchangé, rien sur un picking. Bureau et iPhone.
# Lancer : ~/glr-pige-robot/.venv/bin/python tests/carte_de_retour.py [dossier des captures]
import json, pathlib, re, shutil, subprocess, sys, tempfile
from playwright.sync_api import sync_playwright

ICI = pathlib.Path(__file__).resolve().parent
CARTE = ICI.parent / 'carte.html'
SORTIE = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else ICI
html = CARTE.read_text(encoding='utf-8')
NODE = shutil.which('node') or str(pathlib.Path.home() / '.local/bin/node')

erreurs = []
with tempfile.TemporaryDirectory() as d:
    for i, b in enumerate(re.findall(r'<script(?![^>]*src)[^>]*>(.*?)</script>', html, re.S)):
        p = pathlib.Path(d) / f'b{i}.js'; p.write_text(b, encoding='utf-8')
        r = subprocess.run([NODE, '--check', str(p)], capture_output=True, text=True)
        if r.returncode: erreurs.append(f'syntaxe bloc {i} : {r.stderr[:200]}')

def prog(i, nom, **k):
    return dict({'id': f't:{i}', 'nom': nom, 'promoteur': 'Promoteur Test', 'ville': 'Colombes', 'cp': '92700', 'dept': '92',
                 'lat': 48.92 + i / 100, 'lng': 2.25, 'nb_lots': 1, 'nb_dispo': 1, 'nb_libres': 1, 'prix_min': 250000, 'prix_max': 250000}, **k)
PROGS = [prog(1, 'Résidence Revenue', revenu=True, revenu_le='2026-12-14', revenu_vu='2026-11-27', revenu_nb=2), prog(2, 'Résidence Neuve', nouveau=True), prog(3, 'Résidence Picking', revenu=True, picking=True), prog(4, 'Résidence Simple'), prog(5, 'Résidence Ancienne', revenu=True)]
LOTS = [{'id': f't:l{i}', 'programme_id': f't:{i}', 'n': f'A{i}', 'type': 'Appartement', 'typo': 'T2', 'pieces': 2, 'surf': 45, 'prix': 250000, 'st': 'libre'} for i in range(1, 6)]
DATA = {'meta': {'pige_date': '2026-12-16'}, 'genere': '2026-12-16', 'programmes': PROGS, 'lots': LOTS}

def base(route):
    nom = route.request.url.rsplit('/', 1)[-1].split('?')[0]
    if '/rpc/' in route.request.url:
        return route.fulfill(status=200, body=json.dumps('v-test' if nom == 'pige_carte_version' else DATA), content_type='application/json')
    route.fulfill(status=200, body='[]', content_type='application/json')

def site(route):
    chemin = route.request.url.split('glr.test/', 1)[1].split('?')[0]
    f = ICI.parent / chemin
    if f.exists(): route.fulfill(status=200, body=f.read_bytes(), content_type='text/html' if chemin.endswith('.html') else 'application/json')
    else: route.fulfill(status=404, body='')

with sync_playwright() as pw:
    nav = pw.chromium.launch()
    for nom, vp in (('bureau', {'width': 1400, 'height': 900}), ('iphone', {'width': 390, 'height': 844})):
        ctx = nav.new_context(viewport=vp)
        ctx.route('**/glr.test/**', site)
        ctx.route('**/hydqfbxdtpmbuooexekp.supabase.co/**', base)
        page = ctx.new_page()
        page.on('pageerror', lambda e: erreurs.append(f'{nom} : {e}'))
        page.add_init_script("localStorage.setItem('glr_session', JSON.stringify({access_token: 'jeton-test'}))")
        page.goto('http://glr.test/carte.html?embed=1')
        page.wait_for_function("!document.getElementById('chargement')", timeout=20000)
        page.evaluate("typeof setVue === 'function' && setVue('prog')")
        page.wait_for_timeout(600)
        tags = page.evaluate("""() => [...document.querySelectorAll('.tag.rv')].map(t => {
            const c = t.closest('[data-p]') || t.parentElement.parentElement; return (c ? c.innerText : '').split('\\n')[0] + ' | ' + t.textContent; })""")
        attendu = {'Revenu le 14/12/2026 · 2e retour', 'De retour'}
        if len(tags) != 2 or {t.split(' | ')[-1] for t in tags} != attendu: erreurs.append(f'{nom} : pastilles de retour : {tags}')
        titre = page.evaluate("[...document.querySelectorAll('.tag.rv')].map(t => t.title).find(t => t.includes('27/11/2026'))")
        if not titre: erreurs.append(f'{nom} : info-bulle « Absent après la pige du 27/11/2026 » absente')
        nw = page.evaluate("[...document.querySelectorAll('.tag.nw')].map(t => t.textContent)")
        if 'Nouveau' not in nw: erreurs.append(f'{nom} : pastille « Nouveau » disparue : {nw}')
        st = page.evaluate("(() => { const t = document.querySelector('.tag.rv'); if (!t) return null; const s = getComputedStyle(t); return [s.color, s.backgroundColor]; })()")
        if st and st != ['rgb(0, 88, 117)', 'rgb(220, 231, 236)']: erreurs.append(f'{nom} : couleurs {st}')
        if page.evaluate('document.documentElement.scrollWidth > innerWidth + 1'): erreurs.append(f'{nom} : page plus large que l’écran')
        page.screenshot(path=str(SORTIE / f'carte_de_retour_{nom}.png'))
        print(nom, tags)
    nav.close()

if erreurs:
    print('ÉCHEC'); [print(' -', e) for e in erreurs]; sys.exit(1)
print('Pastille « Revenu le » : tout est bon (bureau et iPhone).')
