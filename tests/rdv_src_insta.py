# Lien du robot Instagram (?src=insta, 10/12/2026) : la page de rendez-vous transmet
# la marque à la fonction rdv quand le visiteur réserve ; sans ?src=, rien n'est envoyé.
import json, pathlib, sys
from datetime import datetime, timedelta, timezone
from playwright.sync_api import sync_playwright

PAGE = pathlib.Path(__file__).resolve().parent.parent / "rdv.html"
demain = (datetime.now(timezone.utc) + timedelta(days=2)).replace(hour=9, minute=0, second=0, microsecond=0)
CREN = [{"id": "11111111-1111-1111-1111-111111111111", "debut": demain.isoformat(),
         "fin": (demain + timedelta(minutes=10)).isoformat(), "mode": "telephone", "lieu": None, "duree_max": 30}]
DATA = {"ok": True, "expired": False, "public": True, "token": "abcdef123456", "vendeur": "Théophile",
        "bien": None, "rdv": {}, "formats": {"visio": {"duree": 30, "mode": "visio"}, "appel": {"duree": 10, "mode": "telephone"}},
        "creneaux": CREN, "propositions": [], "created_at": "2026-12-01"}
echecs = 0
def ok(c, m):
    global echecs
    print(("ok : " if c else "ÉCHEC : ") + m)
    if not c: echecs += 1

def essai(p, requete, largeur):
    envois = []
    def route(r):
        if r.request.method == "POST":
            envois.append(json.loads(r.request.post_data or "{}"))
            return r.fulfill(status=200, content_type="application/json", body=json.dumps({"ok": True, "token": "fedcba654321", "creneau": CREN[0], "budgetFait": True}))
        return r.fulfill(status=200, content_type="application/json", body=json.dumps(DATA))
    nav = p.chromium.launch()
    page = nav.new_page(viewport={"width": largeur, "height": 900})
    page.route("**/*supabase.co/**", route)
    page.goto(PAGE.as_uri() + requete)
    page.locator(".cren").first.click()
    page.fill("#f-nom", "Marie Essai")
    page.fill("#f-tel", "06 12 34 56 78")
    page.fill("#f-mail", "marie@example.com")
    page.click("#rdv-valider")
    page.wait_for_timeout(800)
    nav.close()
    return [e for e in envois if e.get("action") == "reserver_public"]

with sync_playwright() as p:
    e = essai(p, "?v=theophile&f=appel&src=insta", 390)
    ok(len(e) == 1 and e[0].get("src") == "insta", "iPhone, lien Instagram : la réservation part avec src=insta")
    e = essai(p, "?v=theophile&f=appel", 1280)
    ok(len(e) == 1 and not e[0].get("src"), "bureau, lien ordinaire : aucune marque envoyée")
print("tout est bon" if not echecs else f"{echecs} échec(s)")
sys.exit(1 if echecs else 0)
