// Dépôt des perspectives d'immeuble (une image par programme, sans logo) dans l'espace public « perspectives »,
// lues par les pages ville du site. Appelée par le robot du Mac (session Pige et robots), qui n'a pas la clé
// de service.
//
// Version 1, PRÉPARÉE le 18/12/2026, NON DÉPLOYÉE (attend « déploie » d'Alex). Modèle : plans2d-depot v2.
// verify_jwt = false : le robot n'a que la clé publique et la clé du robot (app_secrets « robot_pige »), que la
// fonction vérifie elle-même avant tout dépôt ou retrait. Dépend de 20261218_stockage_perspectives.sql
// (espace, appliquée le 18/12/2026) et de 20261218_perspectives_robot.sql (robot_perspective_verifier, à
// appliquer avant le déploiement).
//
// Appel : POST, corps JSON
//   dépôt   : { cle_robot, cle: <clé publique du programme, 12 caractères 0-9a-f>, image: <WebP en base64> }
//   retrait : { cle_robot, cle, retirer: true }   (photo où un logo aurait échappé au contrôle)
// Réponse : 200 { ok: true, fichier: "<cle>.webp" } (dépôt) ou { ok: true, retire: true|false } (retrait :
//           false = il n'y avait pas d'image) ; sinon { ok: false, erreur } :
//   400 invalid_json, demande_invalide (cle pas sur 12 caractères 0-9a-f, image absente, image ET retirer),
//       image_illisible (base64 faux), pas_webp (signature RIFF…WEBP absente)
//   403 acces_refuse (clé du robot)        404 inconnu (aucun programme n'a cette clé)
//   405 method_not_allowed                 413 image_trop_lourde (plus de 1 Mo)
//   500 depot_impossible / retrait_impossible, 503 indisponible : à retenter.
//
// Contrat garanti ici : un seul fichier possible par appel, <cle>.webp à la racine de « perspectives »
// (remplacé s'il existe) ; rien d'autre ne peut être écrit, ni dans un autre espace, ni sous un autre nom ;
// WebP seulement, 1 Mo au plus (même limite que l'espace) ; aucune écriture en base.

import { createClient } from "npm:@supabase/supabase-js@2";

const ESPACE = "perspectives";
const OCTETS_MAX = 1024 * 1024;     // 1 Mo, comme l'espace
const RE_CLE = /^[0-9a-f]{12}$/;

function repondre(corps: unknown, status: number) {
  return new Response(JSON.stringify(corps), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  });
}

function base64EnOctets(b64: string): Uint8Array {
  const bin = atob(b64.replace(/^data:[^,]*,/, "").replace(/\s/g, ""));
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

// Une image WebP commence par « RIFF » puis, à l'octet 8, « WEBP ».
function estWebp(o: Uint8Array): boolean {
  return o.length > 12 &&
    o[0] === 0x52 && o[1] === 0x49 && o[2] === 0x46 && o[3] === 0x46 &&
    o[8] === 0x57 && o[9] === 0x45 && o[10] === 0x42 && o[11] === 0x50;
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return repondre({ ok: false, erreur: "method_not_allowed" }, 405);

  let b: Record<string, unknown>;
  try {
    b = await req.json();
  } catch {
    return repondre({ ok: false, erreur: "invalid_json" }, 400);
  }
  if (!b || typeof b !== "object" || Array.isArray(b)) return repondre({ ok: false, erreur: "invalid_json" }, 400);

  const cleRobot = String(b.cle_robot ?? "");
  const cle = String(b.cle ?? "");          // exactement 12 caractères 0-9a-f, sans conversion
  const retirer = b.retirer === true;
  const aImage = typeof b.image === "string" && b.image.length > 0;

  if (!RE_CLE.test(cle) || (retirer && aImage) || (!retirer && !aImage)) {
    return repondre({ ok: false, erreur: "demande_invalide" }, 400);
  }
  const fichier = `${cle}.webp`;           // seul nom possible : la clé est contrôlée juste au-dessus

  // Image vérifiée avant tout appel à la base (taille d'abord, pour ne pas décoder plus que nécessaire).
  let image: Uint8Array | null = null;
  if (!retirer) {
    const b64 = String(b.image);
    if (b64.length > Math.ceil(OCTETS_MAX * 4 / 3) + 200) return repondre({ ok: false, erreur: "image_trop_lourde" }, 413);
    try {
      image = base64EnOctets(b64);
    } catch (_) {
      return repondre({ ok: false, erreur: "image_illisible" }, 400);
    }
    if (image.length > OCTETS_MAX) return repondre({ ok: false, erreur: "image_trop_lourde" }, 413);
    if (!estWebp(image)) return repondre({ ok: false, erreur: "pas_webp" }, 400);
  }

  const supabase = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

  // Clé du robot, et programme connu pour cette clé publique, avant tout dépôt ou retrait.
  try {
    const { data: v, error } = await supabase.rpc("robot_perspective_verifier", { p_cle: cleRobot, p_cle_prog: cle });
    if (error) throw error;
    if (v === "acces_refuse") return repondre({ ok: false, erreur: "acces_refuse" }, 403);
    if (v !== "ok") return repondre({ ok: false, erreur: "inconnu" }, 404);
  } catch (_) {
    return repondre({ ok: false, erreur: "indisponible" }, 503);
  }

  if (retirer) {
    const { data, error } = await supabase.storage.from(ESPACE).remove([fichier]);
    if (error) return repondre({ ok: false, erreur: "retrait_impossible" }, 500);
    return repondre({ ok: true, retire: Array.isArray(data) && data.length > 0 }, 200);
  }

  const { error } = await supabase.storage.from(ESPACE).upload(fichier, image!, {
    contentType: "image/webp",
    upsert: true,
    cacheControl: "3600",
  });
  if (error) return repondre({ ok: false, erreur: "depot_impossible" }, 500);
  return repondre({ ok: true, fichier }, 200);
});
