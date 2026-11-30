-- Esprit Valmy : immeuble 3D passé de 8db4aeab0032-h/ à 8db4aeab0032-i/ (625 731 octets : bascule directe entre
-- logements, message « montrer »), mis en ligne avec le push de glr-site 11794a9 (« oui pousse tout » d'Alex,
-- dit dans la session mère).
--
-- APPLIQUÉ en base par la session mère ; noté ici pour que le dépôt reflète la base. Constaté par la session
-- CRM le 30/11/2026 : la ligne de l'immeuble (id 4) pointe sur 8db4aeab0032-i/immeuble.html ; les 15 logements
-- restent sous 8db4aeab0032-e/. Rien n'est supprimé ; les dossiers précédents restent en place.
--
-- Retour arrière : update public.neuf_visites_3d set fichier = '8db4aeab0032-h/immeuble.html'
--                   where programme_id = 'marignan:130' and lot_id is null;

update public.neuf_visites_3d
   set fichier = '8db4aeab0032-i/immeuble.html'
 where programme_id = 'marignan:130'
   and lot_id is null
   and fichier = '8db4aeab0032-h/immeuble.html';
