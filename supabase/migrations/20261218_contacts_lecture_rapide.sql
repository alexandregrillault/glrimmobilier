-- Lecture des contacts plus rapide (18/12/2026, Alex : « le dashboard se charge très lentement »).
--
-- Avant : la règle d'accès appelait est_gerant(), mon_prenom() et les fonctions de
-- paternité pour CHACUNE des 6 465 fiches : 1,5 s par lecture pour un commercial
-- (0,13 s pour un gérant), à chaque chargement de liste.
-- Après : qui est connecté est calculé une seule fois par lecture ((select …)), et
-- les fonctions de paternité ne tournent que sur les fiches où la personne apparaît
-- (vendeur, recu_par ou activites) : 0,03 s.
--
-- Même résultat : paternite_peut_travailler n'est vrai que si vendeur = p ou si
-- recu_par contient p ; activite_conservee seulement si activites contient p.
-- Vérifié le 18/12/2026, avant de l'appliquer, pour les 8 profils (6 commerciaux,
-- 2 gérants) : mêmes fiches, au même nombre, empreinte des id identique.

alter policy contacts_lecture on public.contacts using (
  (select public.est_gerant())
  or (vendeur = (select public.mon_prenom()))
  or (
    (    recu_par  @> jsonb_build_array(jsonb_build_object('vendeur', (select public.mon_prenom())))
      or activites @> jsonb_build_array(jsonb_build_object('par',     (select public.mon_prenom()))))
    and (   public.paternite_peut_travailler(contacts.*, (select public.mon_prenom()))
         or public.activite_conservee(contacts.*, (select public.mon_prenom())))
  )
);

-- Retour arrière si besoin :
-- alter policy contacts_lecture on public.contacts using (
--   est_gerant() or paternite_peut_travailler(contacts.*, mon_prenom()) or activite_conservee(contacts.*, mon_prenom()));
