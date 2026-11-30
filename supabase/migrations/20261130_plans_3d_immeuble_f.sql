-- Esprit Valmy : nouvel immeuble 3D où le plan 3D du logement se pose dans l'immeuble (8db4aeab0032-f/).
--
-- APPLIQUÉE le 30/11/2026 par la session mère, notée ici pour que le dépôt reflète la base. Alex a validé ce
-- nouvel immeuble chez Plans 3D (« Oui, on garde ») et demandé de le passer en priorité ; page correspondante
-- poussée par Site (glr-site 23db6db). Fichier déposé : 8db4aeab0032-f/immeuble.html (622 816 octets, sans nom
-- de promoteur). Seule la ligne de l'immeuble change ; les 15 logements restent sous 8db4aeab0032-e/.
-- Constaté en base par la session CRM : immeuble = 8db4aeab0032-f/immeuble.html. Rien n'est supprimé.
--
-- Retour arrière : update public.neuf_visites_3d set fichier = '8db4aeab0032-e/immeuble.html'
--                   where programme_id = 'marignan:130' and lot_id is null;

update public.neuf_visites_3d
   set fichier = '8db4aeab0032-f/immeuble.html'
 where programme_id = 'marignan:130'
   and lot_id is null
   and fichier = '8db4aeab0032-e/immeuble.html';
