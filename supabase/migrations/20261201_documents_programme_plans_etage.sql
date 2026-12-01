-- Plans d'étage d'un programme (documents promoteur en plus du plan de masse et de la plaquette).
--
-- Demandée le 01/12/2026 par la session mère, pour la session Plans 3D, où Alex a dit que certains promoteurs
-- donnent d'autres documents utiles pour les immeubles, « comme des plans d'étages, des maquettes 3D ».
-- APPLIQUÉE le 01/12/2026 (migration « documents_programme_plans_etage ») sur les mots d'Alex transmis par la
-- session mère : « applique et pousse ». Alex a choisi de ranger les documents d'immeuble au Mac mini et en base,
-- en privé ; ils ne sont affichés nulle part (ni CRM ni site) tant qu'il ne le demande pas.
-- Relu après application : colonne jsonb présente, contrôle documents_programme_plans_etage_forme en place,
-- 1 440 lignes, 0 remplie, RLS et policy documents_programme_lecture inchangées, aucun accès anon.
--
-- Une seule colonne ajoutée à documents_programme, vide partout au départ. Rien n'est retiré, effacé ni réécrit.
-- Les maquettes 3D ont déjà leur colonne (maquette_3d_url, vide sur les 1 440 lignes au 01/12/2026).
--
-- Forme : une liste, une entrée par document (un PDF peut contenir tous les étages, d'où niveau facultatif) :
--   [{"url": "https://…", "niveau": 0, "batiment": "A", "nom": "Plan RDC bât. A"}, …]
--   url obligatoire (http ou https) ; niveau = entier (0 = RDC, négatif = sous-sol) ou absent ;
--   batiment et nom = texte ou absents.
-- Même principe que documents_lot.plan_urls (liste jsonb), avec le niveau en plus pour Plans 3D.
--
-- Ce qui ne change pas :
--   - Droits : la colonne suit ceux de la table (lecture pour les connectés par la policy
--     documents_programme_lecture ; écriture par la clé de service, via la fonction selection).
--   - La fonction selection fait des upserts qui ne nomment que plan_masse_url / plaquette_url / maj_le :
--     elle ne touche pas la nouvelle colonne. La carte du CRM lit des colonnes nommées : rien ne bouge.
--   - pige_import_from_brut ne touche pas documents_programme (vérifié le 01/12/2026) ; aucune fonction
--     ni tâche cron ne la vide.
--   - Aucune page publique ne la lit : l'exposer au site demandera une décision et une migration à part.

alter table public.documents_programme
  add column if not exists plans_etage_urls jsonb;

comment on column public.documents_programme.plans_etage_urls is
  'Plans d''étage du promoteur : liste [{url, niveau (entier, 0 = RDC), batiment, nom}]. Ajoutée pour Plans 3D (01/12/2026).';

-- Contrôle de forme (ajouté une seule fois, même si la migration est rejouée).
do $$
begin
  if not exists (select 1 from pg_constraint
                  where conrelid = 'public.documents_programme'::regclass
                    and conname = 'documents_programme_plans_etage_forme') then
    alter table public.documents_programme
      add constraint documents_programme_plans_etage_forme check (
        plans_etage_urls is null
        or (jsonb_typeof(plans_etage_urls) = 'array'
            and jsonb_array_length(plans_etage_urls) <= 200
            and not jsonb_path_exists(plans_etage_urls,
                  '$[*] ? (@.type() != "object"
                           || !exists(@.url) || @.url.type() != "string" || !(@.url like_regex "^https?://")
                           || (exists(@.niveau) && @.niveau.type() != "number"))'))
      );
  end if;
end $$;
