-- Espace de stockage public « perspectives » : une perspective de l'immeuble (sans logo) par programme,
-- affichée par les pages ville du site (www.glrimmobilier.com/neuf/<ville>/).
-- Accord d'Alex du 18/12/2026, transmis par la session mère : « Oui, vas-y » (contrôle des 485 photos, puis
-- création de l'espace public et envoi de celles qui passent).
--
-- Contenu : <clé publique de 12 caractères, neuf_cle(id)>.webp uniquement. Jamais de plan ni de document :
-- ceux-là restent dans les espaces privés (plans2d, plans3d, immeubles).
--
-- Choix de sécurité :
--   - public = true : chaque image se lit par son adresse
--     https://hydqfbxdtpmbuooexekp.supabase.co/storage/v1/object/public/perspectives/<clé>.webp,
--     sans policy (le drapeau public suffit pour cette adresse) ;
--   - AUCUNE policy sur storage.objects pour cet espace : personne (anon ou connecté) ne peut lister les
--     fichiers, ni écrire, remplacer ou effacer ; seule la clé de service (robot, scripts) écrit, elle passe
--     outre la RLS ;
--   - WebP seulement, 1 Mo au plus par fichier.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('perspectives', 'perspectives', true, 1048576, array['image/webp'])
on conflict (id) do nothing;

-- Retour arrière (avec l'accord d'Alex seulement, espace vide) :
--   delete from storage.buckets where id = 'perspectives';
