-- Accord du visiteur pour la transmission de ses coordonnées aux promoteurs (dénonciation).
-- PRÉPARÉE le 18/12/2026, NON APPLIQUÉE : attend l'accord d'Alex.
--
-- Décision d'Alex du 18/12/2026, pour le formulaire d'accès des pages /neuf/ du site (edge function plans-3d) :
-- « Quand un client il fait une demande sur une ville, tout de suite ça va le dénoncer sur les programmes, une
-- fois qu'il a rentré ses informations », « Et l'accord du visiteur, tu rajoutes une petite case en dessous,
-- genre, où il accepte les contraintes. »
--
-- contacts.accord_promoteurs :
--   null  = fiche qui ne vient pas de ce formulaire (SeLoger, site-contact, saisie…) : rien ne change pour elle ;
--   true  = le visiteur a coché la case : il peut être dénoncé ;
--   false = fiche créée par le formulaire sans la case cochée : la file des dénonciations doit l'écarter.
-- Écrite par plans-3d v11 seulement (clé de service). Pas de nouvelle table : la RLS et les GRANT de contacts
-- s'appliquent tels quels.
--
-- Ordre de mise en ligne : 1) cette migration ; 2) la file des dénonciations qui écarte accord_promoteurs = false
-- (session Dénonciations) ; 3) plans-3d v11 (lit et écrit la colonne : sans elle, le formulaire répond 502) ;
-- 4) la nouvelle page du site (nom de famille + case).

alter table public.contacts add column if not exists accord_promoteurs boolean;

comment on column public.contacts.accord_promoteurs is
  'Formulaire /neuf/ du site (plans-3d) : true = accord de transmission aux promoteurs donné, false = refusé '
  '(pas de dénonciation), null = fiche venue d''ailleurs. Décision d''Alex du 18/12/2026.';

-- Retour arrière : alter table public.contacts drop column accord_promoteurs;  (avec l'accord d'Alex seulement)
