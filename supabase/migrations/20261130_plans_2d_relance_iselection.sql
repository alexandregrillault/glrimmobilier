-- Plans 2D : 5 lots iSelection remis dans la liste du robot (appliqué le 30/11/2026, à la demande de la
-- session mère). Leurs fichiers contiennent le plan en page 1 suivi de diagnostics (21 et 50 pages) ; le
-- script de Pige et robots est corrigé (glr-pige 84aa280). Rien n'est supprimé : la ligne d'erreur reste,
-- son adresse est marquée « #relance » et le lot revient dans neuf_plans_2d_a_faire (vérifié : 5 sur 5).
-- Non touchés : les 2 Valority et catella:22926 (vider leur plan_url attend l'accord d'Alex).

update public.neuf_plans_2d_erreurs
   set source_url = source_url || '#relance',
       erreur = erreur || ' (relancé le 30/11/2026 : script corrigé pour le plan en page 1 suivi de diagnostics, glr-pige 84aa280)'
 where lot_id in ('iselection:273405', 'iselection:273408', 'iselection:273409', 'iselection:273435', 'iselection:322124')
   and source_url not like '%#relance';
