-- Esprit Valmy : visite 3D basculée de 8db4aeab0032-d/ vers 8db4aeab0032-e/ (plans 3D retouchés pour les petits
-- cadres : étiquettes des pièces sous les mentions, en-tête coupé ; immeuble inchangé).
--
-- APPLIQUÉE le 27/11/2026 par la session mère (Alex lui avait demandé de relancer la session CRM restée en
-- attente), après vérification des 16 fichiers sous -e/. Notée ici pour que le dépôt reflète la base.
-- Vérifiée en ligne par la session CRM : immeuble 607 419 octets, logement A001 1 450 175 octets, depuis -e/.
-- Rien n'est supprimé ; les dossiers 8db4aeab0032/, -b/, -c/ et -d/ restent en place.
--
-- Retour arrière : update public.neuf_visites_3d set fichier = replace(fichier, '8db4aeab0032-e/', '8db4aeab0032-d/')
--                   where programme_id = 'marignan:130';

update public.neuf_visites_3d
   set fichier = replace(fichier, '8db4aeab0032-d/', '8db4aeab0032-e/')
 where programme_id = 'marignan:130'
   and fichier like '8db4aeab0032-d/%';
