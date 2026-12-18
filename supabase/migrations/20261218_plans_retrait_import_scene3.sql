-- Retrait de la permission temporaire plans_import_temp_scene3 sur l'espace de stockage « plans ».
-- Accord d'Alex du 18/12/2026, transmis par la session mère : « Oui, retire-la ».
-- Lancée par Alex le 18/12/2026 dans l'éditeur SQL de Supabase (l'outil de Claude avait refusé l'instruction).
-- Contrôles du même jour : la permission n'existe plus, aucun envoi sans compte n'est permis sur storage.objects,
-- un envoi sans compte dans ce dossier est refusé (« row-level security policy ») et B07.jpg se lit toujours.
--
-- Elle permettait à n'importe qui, sans compte (rôle anon), d'envoyer des fichiers dans
-- plans/programmes/scene-3-plessis-robinson/. Dernier et seul envoi : B07.jpg, le 13/10/2026. Aucun code des
-- dépôts glrimmobilier, glr-site, glr-pige ni du robot du Mac ne nomme ce dossier ou cette permission
-- (recherche du 18/12/2026). Le fichier B07.jpg reste en place et se lit toujours (espace public,
-- policy plans_lecture_publique inchangée) ; aucune sélection ni aucun document de la base ne le cite.
--
-- Définition exacte avant retrait (pg_policies du 18/12/2026), pour la recréer au besoin :
--   create policy plans_import_temp_scene3 on storage.objects
--     as permissive for insert to anon
--     with check ((bucket_id = 'plans'::text) and (name ~~ 'programmes/scene-3-plessis-robinson/%'::text));

drop policy if exists plans_import_temp_scene3 on storage.objects;
