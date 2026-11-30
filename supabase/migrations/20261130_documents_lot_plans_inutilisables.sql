-- Plan de 3 logements au fichier inutilisable : lien vidé pour que la pige le recharge.
--
-- APPLIQUÉE le 30/11/2026 (migration « documents_lot_plans_inutilisables »), pige_brut vide. Accord d'Alex relayé
-- par la session mère : à « le plan de 3 logements au fichier inutilisable à effacer, pour qu'il soit rechargé,
-- oui ou non », réponse « non et oui » (oui pour ce point ; non au remplacement des plans A203 et A204).
--   - catella:22926 (Nexus Clichy, lot A003) : diagnostic énergétique à la place du plan (11 pages) ;
--   - valority:1f0fcfee-423a-649c-8dcd-13b8e0fcc840 (L'Avant Scène Thiais, lot 407) : fichier tronqué (0 page) ;
--   - valority:1f0fcfee-9347-6d62-bb6e-13b8e0fcc840 (L'Avant Scène Thiais, lot 821) : fichier tronqué (0 page).
-- Aucun fichier du stockage supprimé, aucune ligne supprimée, aucun autre lot touché. Valeurs retirées gardées
-- dans documents_lot_backup_20261130 (RLS, service_role seulement).
--
-- Retour arrière :
--   update public.documents_lot d set plan_url = b.plan_url, plan_urls = b.plan_urls
--     from public.documents_lot_backup_20261130 b where b.lot_id = d.lot_id;

create table if not exists public.documents_lot_backup_20261130 as
select lot_id, plan_url, plan_urls, maj_le, now() as sauve_le
  from public.documents_lot
 where lot_id in ('catella:22926', 'valority:1f0fcfee-423a-649c-8dcd-13b8e0fcc840', 'valority:1f0fcfee-9347-6d62-bb6e-13b8e0fcc840');
alter table public.documents_lot_backup_20261130 enable row level security;
revoke all on public.documents_lot_backup_20261130 from public, anon, authenticated;
grant all on public.documents_lot_backup_20261130 to service_role;

update public.documents_lot
   set plan_url = null, plan_urls = null
 where lot_id in ('catella:22926', 'valority:1f0fcfee-423a-649c-8dcd-13b8e0fcc840', 'valority:1f0fcfee-9347-6d62-bb6e-13b8e0fcc840');
