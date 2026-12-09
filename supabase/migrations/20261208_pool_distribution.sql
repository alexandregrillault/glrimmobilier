-- Distribution automatique du pool (décision d'Alex du 08/12/2026 : « quand les équipes n'ont pas
-- au moins 5 nouvelles appelles, 3 lead du Pool leur soit envoyé », précisé : « plutot nouvel appel »).
--
-- Chaque jour ouvré à 11 h (Paris), pour chaque commercial actif (profils.role = 'commercial', pas
-- « ancien » dans dashboard_data) :
--   - présent = au moins une modification dans le CRM aujourd'hui (journal_audit) ;
--   - s'il a moins de 5 lignes « Premier appel » en attente (même règle que l'écran Mes activités),
--     il reçoit 3 leads du pool, dans la limite du plafond de prises du jour (pool_plafond) ;
--   - leads choisis : jamais un lead qu'il a déjà eu ; d'abord ses villes (celles de ses leads des
--     90 derniers jours), puis ses départements, puis le reste ; d'abord les clients qui ont montré
--     un projet (Retour documentation, Sélections, Suivi, Finaliser la vente), puis Sans réponse,
--     puis Nouveau ; les plus récents d'abord ; moins d'un an ; avec un téléphone.
-- Le lead est pris exactement comme par le bouton « Prendre » (pool_prendre) : il repart en
-- « Nouveau », réservé 14 jours, avec une note « Envoyé du pool à X ». La prise est notée dans
-- pool_prises avec auto = true.

alter table public.pool_prises add column if not exists auto boolean not null default false;

-- Ville et département du premier lieu d'une fiche : « Drancy (93700), Bondy » -> drancy / 93
create or replace function public.lieu_ville(p text) returns text
language sql immutable set search_path = '' as $$
  select nullif(lower(btrim(regexp_replace(split_part(coalesce(p, ''), ',', 1), '\s*\(.*$', ''))), '')
$$;
create or replace function public.lieu_dept(p text) returns text
language sql immutable set search_path = '' as $$
  select substring(split_part(coalesce(p, ''), ',', 1) from '\((\d{2})\d{3}\)')
$$;

-- Lignes « Premier appel » en attente dans Mes activités d'un vendeur (eqArriveeChezMoi + lead Nouveau sans rappel)
create or replace function public.premiers_appels_en_attente(p_vendeur text) returns int
language sql stable security definer set search_path = public as $$
  with c as (
    select c.*, coalesce(nullif(btrim(c.statut), ''), 'Nouveau') s,
      (select h->>'vendeur' from jsonb_array_elements(case when jsonb_typeof(c.vendeur_historique) = 'array' then c.vendeur_historique else '[]'::jsonb end)
         with ordinality x(h, i) order by i desc limit 1) dernier_h
    from public.contacts c where c.vendeur = p_vendeur
  )
  select count(*)::int from c
  where c.rappel_le is null and (
    (c.s = 'Nouveau' and c.activite_masquee_le is null)
    or (c.s not in ('Nouveau', 'Vendu', 'Perdu', 'Non qualifié', 'Stop')
        and c.dernier_h is not null and c.dernier_h <> p_vendeur
        and c.vendeur_depuis > now() - interval '14 days'
        and coalesce(c.statut_maj, c.vendeur_depuis) <= c.vendeur_depuis + interval '1 minute'
        and (c.activite_masquee_le is null or c.activite_masquee_le <= c.vendeur_depuis)
        and not exists (select 1 from jsonb_array_elements(case when jsonb_typeof(c.appels) = 'array' then c.appels else '[]'::jsonb end) a
                        where a->>'vendeur' = p_vendeur and (a->>'le')::timestamptz > c.vendeur_depuis))
  )
$$;

create or replace function public.pool_distribuer() returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  SEUIL constant int := 5;
  PAR_ENVOI constant int := 3;
  v_jour date := (now() at time zone 'Europe/Paris')::date;
  debut timestamptz := (date_trunc('day', now() at time zone 'Europe/Paris')) at time zone 'Europe/Paris';
  v record; l record;
  bilan jsonb := '[]'::jsonb;
  n_pa int; n_pris int; a_donner int; donnes int; ids uuid[];
  ancien text; ancien_statut text; trace text;
begin
  perform set_config('glr.interne', '1', true);
  for v in
    select p.prenom
    from public.profils p
    where p.role = 'commercial'
      and not exists (select 1 from public.dashboard_data d, jsonb_array_elements(coalesce(d.vendeurs, '[]'::jsonb)) x
                      where x->>'id' = p.vendeur_id and coalesce((x->>'ancien')::boolean, false))
    order by public.premiers_appels_en_attente(p.prenom), p.prenom
  loop
    if not exists (select 1 from public.journal_audit j where j.acteur = v.prenom and j.quand >= debut) then
      bilan := bilan || jsonb_build_object('vendeur', v.prenom, 'donnes', 0, 'raison', 'absent (aucune action aujourd''hui)');
      continue;
    end if;
    n_pa := public.premiers_appels_en_attente(v.prenom);
    if n_pa >= SEUIL then
      bilan := bilan || jsonb_build_object('vendeur', v.prenom, 'donnes', 0, 'premiers_appels', n_pa);
      continue;
    end if;
    select count(*) into n_pris from public.pool_prises where vendeur = v.prenom and pool_prises.jour = v_jour;
    a_donner := least(PAR_ENVOI, public.pool_plafond() - n_pris);
    donnes := 0; ids := '{}';
    if a_donner > 0 then
      for l in
        with mes as (
          select distinct public.lieu_ville(c.lieu) ville, public.lieu_dept(c.lieu) dept
          from public.contacts c
          where (c.vendeur = v.prenom or c.recu_par @> jsonb_build_array(jsonb_build_object('vendeur', v.prenom)))
            and c.recu_le > now() - interval '90 days'
        )
        select c.id
        from public.v_pool_leads pl join public.contacts c on c.id = pl.id
        where nullif(btrim(coalesce(c.telephone, '')), '') is not null
          and coalesce(c.recu_le, c.created_at) > now() - interval '365 days'
          and coalesce(c.vendeur, '') <> v.prenom
          and not coalesce(c.vendeur_historique, '[]'::jsonb) @> jsonb_build_array(jsonb_build_object('vendeur', v.prenom))
          and not coalesce(c.recu_par, '[]'::jsonb) @> jsonb_build_array(jsonb_build_object('vendeur', v.prenom))
          and not exists (select 1 from public.pool_prises pp where pp.contact_id = c.id and pp.vendeur = v.prenom)
        order by
          case when public.lieu_ville(c.lieu) in (select ville from mes where ville is not null) then 0
               when public.lieu_dept(c.lieu) in (select dept from mes where dept is not null) then 1 else 2 end,
          case when c.statut in ('Retour documentation', 'Sélections', 'Suivi', 'Finaliser la vente') then 0
               when c.statut = 'Sans réponse' then 1 else 2 end,
          coalesce(c.recu_le, c.created_at) desc
        limit a_donner
      loop
        select vendeur, coalesce(nullif(btrim(statut), ''), 'Nouveau') into ancien, ancien_statut
          from public.contacts where id = l.id for update skip locked;
        if not found then continue; end if;
        ancien := nullif(btrim(coalesce(ancien, '')), '');
        trace := '[' || to_char(now() at time zone 'Europe/Paris', 'YYYY-MM-DD') || '] Envoyé du pool à ' || v.prenom
              || ' (moins de ' || SEUIL || ' premiers appels) — était en « ' || ancien_statut || ' »'
              || case when ancien is not null then ', suivi par ' || ancien else '' end;
        update public.contacts c set
          vendeur = v.prenom, vendeur_depuis = now(), paternite_jusqu_au = now() + interval '14 days', paternite_geree = true,
          premiere_action_le = now(), derniere_action_le = now(),
          statut = 'Nouveau', statut_maj = now(),
          rappel_le = null, rappel_titre = null, rappel_heure = null,
          veille_depuis = null, veille_motif = null, veille_criteres = null, veille_ecartes = '[]'::jsonb,
          activite_masquee_le = null,
          notes = case when nullif(btrim(coalesce(c.notes, '')), '') is null then trace else c.notes || E'\n' || trace end,
          vendeur_historique = case when ancien is null then coalesce(c.vendeur_historique, '[]'::jsonb)
            else coalesce(c.vendeur_historique, '[]'::jsonb) || jsonb_build_array(jsonb_build_object(
              'vendeur', ancien, 'du', c.vendeur_depuis, 'au', now(), 'motif', 'paternité échue — envoyé du pool à ' || v.prenom)) end
        where c.id = l.id
          and exists (select 1 from public.v_pool_leads where id = l.id);
        if not found then continue; end if;
        insert into public.pool_prises (contact_id, vendeur, vendeur_precedent, auto) values (l.id, v.prenom, ancien, true);
        donnes := donnes + 1; ids := ids || l.id;
      end loop;
    end if;
    bilan := bilan || jsonb_build_object('vendeur', v.prenom, 'premiers_appels', n_pa, 'donnes', donnes, 'leads', to_jsonb(ids));
  end loop;
  return jsonb_build_object('le', now(), 'vendeurs', bilan);
end $$;

-- Appelée par pg_cron à 9 h et 10 h UTC : ne fait rien sauf s'il est 11 h à Paris (heure d'été ou d'hiver)
create or replace function public.pool_distribuer_cron() returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if extract(hour from now() at time zone 'Europe/Paris') <> 11
     or extract(isodow from now() at time zone 'Europe/Paris') > 5 then
    return null;
  end if;
  return public.pool_distribuer();
end $$;

revoke all on function public.premiers_appels_en_attente(text) from public, anon, authenticated;
revoke all on function public.pool_distribuer() from public, anon, authenticated;
revoke all on function public.pool_distribuer_cron() from public, anon, authenticated;
grant execute on function public.premiers_appels_en_attente(text) to service_role;
grant execute on function public.pool_distribuer() to service_role;
grant execute on function public.pool_distribuer_cron() to service_role;

select cron.schedule('pool_distribution_11h', '0 9,10 * * 1-5', $$select public.pool_distribuer_cron()$$);
