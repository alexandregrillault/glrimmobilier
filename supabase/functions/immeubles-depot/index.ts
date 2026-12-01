// Dépôt des documents d'immeuble du promoteur par le robot de pige (session Pige et robots) : plans d'étage,
// parking, notice, façades, coupes, toiture, plan de situation, perspectives, et lien de la maquette 3D.
//
// Version 1, déployée le 01/12/2026 sur les mots d'Alex transmis par la session mère : « applique, déploie et
// pousse ». Décision d'Alex relayée par la session mère : documents rangés « chez les deux » (Mac mini et base,
// en privé), affichés nulle part tant qu'il ne le demande pas. Dépend de 20261201_documents_programme_plans_etage.sql et 20261201_immeubles_depot.sql.
// verify_jwt = false : le robot n'a que la clé publique et la clé du robot (app_secrets « robot_pige »), que la
// fonction vérifie elle-même (robot_immeubles_verifier) avant toute chose.
//
// Le fichier ne passe pas par cette fonction (jusqu'à 60 Mo) : elle donne un lien d'envoi à usage unique, le robot
// envoie le fichier directement dans l'espace privé « immeubles », puis confirme.
//
// 1. POST { action: "preparer", cle_robot, programme_id, type, nom, content_type, taille }
//    type : etage, parking, notice, facade, coupe, toiture, situation, perspective, autre
//    content_type : application/pdf, image/jpeg, image/png, image/webp, application/zip ; taille en octets ≤ 60 Mo
//    → 200 { ok: true, chemin, upload_url, expire_dans: 7200 }
//    Le robot envoie alors le fichier : PUT upload_url, en-tête Content-Type = content_type, corps = octets du
//    fichier. Un fichier déjà présent au même chemin est remplacé.
// 2. POST { action: "confirmer", cle_robot, programme_id, type, chemin, niveau?, batiment?, nom? }
//    Vérifie que le fichier est bien arrivé. Pour type = etage, ajoute { url, niveau, batiment, nom } à
//    documents_programme.plans_etage_urls (sans doublon sur url ; niveau entier, 0 = RDC, négatif = sous-sol,
//    absent ou null si le fichier ne dit pas l'étage). Les autres types restent seulement dans l'espace privé.
//    → 200 { ok: true, url? }
// 3. POST { action: "maquette", cle_robot, programme_id, url } → écrit documents_programme.maquette_3d_url.
//    → 200 { ok: true }
// Erreurs : { ok: false, erreur } avec 400 (demande_invalide, type_invalide, format_refuse, trop_lourd, lien_invalide),
//           403 (acces_refuse), 404 (inconnu : programme absent de la pige ; fichier_absent à la confirmation),
//           500/503 (indisponible, lien_impossible) : à retenter plus tard.
// Jamais de suppression.

import { createClient } from "npm:@supabase/supabase-js@2";

const ESPACE = "immeubles";
const OCTETS_MAX = 60 * 1024 * 1024;
const TYPES = ["etage", "parking", "notice", "facade", "coupe", "toiture", "situation", "perspective", "autre"];
const FORMATS: Record<string, string[]> = {
  "application/pdf": ["pdf"],
  "image/jpeg": ["jpg", "jpeg"],
  "image/png": ["png"],
  "image/webp": ["webp"],
  "application/zip": ["zip"],
};

function repondre(corps: unknown, status: number) {
  return new Response(JSON.stringify(corps), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  });
}

// Dossier du programme : son identifiant de pige, avec tout caractère hors [A-Za-z0-9_-] remplacé par « _ ».
function dossierProgramme(id: string): string {
  return id.replace(/[^A-Za-z0-9_-]/g, "_").slice(0, 120);
}

// Nom de fichier sûr pour le stockage : sans accent, lettres, chiffres, point, tiret, souligné.
function nomFichier(nom: string, ext: string): string {
  let base = nom.normalize("NFD").replace(/\p{M}/gu, "");
  base = base.replace(/\.[A-Za-z0-9]{1,5}$/, "");
  base = base.replace(/[^A-Za-z0-9._-]+/g, "-").replace(/-+/g, "-").replace(/^[-.]+|[-.]+$/g, "").slice(0, 120);
  return (base || "document") + "." + ext;
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return repondre({ ok: false, erreur: "method_not_allowed" }, 405);

  let b: Record<string, unknown>;
  try {
    b = await req.json();
  } catch {
    return repondre({ ok: false, erreur: "invalid_json" }, 400);
  }

  const action = String(b.action ?? "");
  const cleRobot = String(b.cle_robot ?? "");
  const programmeId = String(b.programme_id ?? "").trim();
  if (!["preparer", "confirmer", "maquette"].includes(action) || !programmeId || programmeId.length > 200) {
    return repondre({ ok: false, erreur: "demande_invalide" }, 400);
  }

  const supabase = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

  // Clé du robot et programme connu de la pige, avant toute chose.
  try {
    const { data: v, error } = await supabase.rpc("robot_immeubles_verifier", {
      p_cle: cleRobot, p_programme_id: programmeId,
    });
    if (error) throw error;
    if (v === "acces_refuse") return repondre({ ok: false, erreur: "acces_refuse" }, 403);
    if (v !== "ok") return repondre({ ok: false, erreur: "inconnu" }, 404);
  } catch (_) {
    return repondre({ ok: false, erreur: "indisponible" }, 503);
  }

  // 3. Lien de la maquette 3D.
  if (action === "maquette") {
    const url = String(b.url ?? "").trim();
    if (!/^https?:\/\/\S+$/i.test(url) || url.length > 2000) return repondre({ ok: false, erreur: "lien_invalide" }, 400);
    try {
      const { data: r, error } = await supabase.rpc("robot_immeubles_maquette", {
        p_cle: cleRobot, p_programme_id: programmeId, p_url: url,
      });
      if (error) throw error;
      if (r !== "ok") return repondre({ ok: false, erreur: r === "invalide" ? "lien_invalide" : "inconnu" }, r === "invalide" ? 400 : 404);
    } catch (_) {
      return repondre({ ok: false, erreur: "indisponible" }, 503);
    }
    return repondre({ ok: true }, 200);
  }

  const type = String(b.type ?? "");
  if (!TYPES.includes(type)) return repondre({ ok: false, erreur: "type_invalide" }, 400);
  const prefixe = `${dossierProgramme(programmeId)}/${type}/`;

  // 1. Lien d'envoi à usage unique.
  if (action === "preparer") {
    const ct = String(b.content_type ?? "").toLowerCase();
    const exts = FORMATS[ct];
    if (!exts) return repondre({ ok: false, erreur: "format_refuse" }, 400);
    const taille = Number(b.taille);
    if (!Number.isFinite(taille) || taille <= 0) return repondre({ ok: false, erreur: "demande_invalide" }, 400);
    if (taille > OCTETS_MAX) return repondre({ ok: false, erreur: "trop_lourd" }, 400);
    const nom = String(b.nom ?? "").trim();
    if (!nom) return repondre({ ok: false, erreur: "demande_invalide" }, 400);
    const extNom = (nom.match(/\.([A-Za-z0-9]{1,5})$/)?.[1] || "").toLowerCase();
    const chemin = prefixe + nomFichier(nom, exts.includes(extNom) ? extNom : exts[0]);
    try {
      const { data, error } = await supabase.storage.from(ESPACE).createSignedUploadUrl(chemin, { upsert: true });
      if (error || !data?.signedUrl) throw error ?? new Error("sans lien");
      return repondre({ ok: true, chemin, upload_url: data.signedUrl, expire_dans: 7200 }, 200);
    } catch (_) {
      return repondre({ ok: false, erreur: "lien_impossible" }, 500);
    }
  }

  // 2. Confirmation après l'envoi.
  const chemin = String(b.chemin ?? "");
  if (!chemin.startsWith(prefixe) || chemin.includes("..") || chemin.slice(prefixe.length).includes("/")) {
    return repondre({ ok: false, erreur: "demande_invalide" }, 400);
  }
  const fichier = chemin.slice(prefixe.length);
  try {
    const { data: liste, error } = await supabase.storage.from(ESPACE).list(prefixe.slice(0, -1), { search: fichier, limit: 100 });
    if (error) throw error;
    if (!(liste ?? []).some((o: { name: string }) => o.name === fichier)) {
      return repondre({ ok: false, erreur: "fichier_absent" }, 404);
    }
  } catch (_) {
    return repondre({ ok: false, erreur: "indisponible" }, 503);
  }

  if (type !== "etage") return repondre({ ok: true }, 200);

  let niveau: number | null = null;
  if (b.niveau !== undefined && b.niveau !== null && b.niveau !== "") {
    const n = Number(b.niveau);
    if (!Number.isInteger(n) || n < -10 || n > 100) return repondre({ ok: false, erreur: "demande_invalide" }, 400);
    niveau = n;
  }
  // Adresse privée (lisible seulement avec une session ou la clé de service) : jamais l'adresse publique.
  const url = `${Deno.env.get("SUPABASE_URL")}/storage/v1/object/authenticated/${ESPACE}/${chemin}`;
  try {
    const { data: r, error } = await supabase.rpc("robot_immeubles_etage_ajouter", {
      p_cle: cleRobot, p_programme_id: programmeId, p_url: url, p_niveau: niveau,
      p_batiment: b.batiment == null ? null : String(b.batiment),
      p_nom: b.nom == null ? null : String(b.nom),
    });
    if (error) throw error;
    if (r !== "ok") return repondre({ ok: false, erreur: "inconnu" }, 404);
  } catch (_) {
    return repondre({ ok: false, erreur: "indisponible" }, 503);
  }
  return repondre({ ok: true, url }, 200);
});
