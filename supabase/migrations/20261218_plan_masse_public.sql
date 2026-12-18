-- Plan de masse visible sans formulaire sur la fiche programme du site (Alex, 18/12/2026, transmis par la
-- session Site : « plan de masse visible »). Utilisée par plans-3d v12 (?p=<clé>&doc=masse[&page=n], sans jeton).
-- PRÉPARÉE le 18/12/2026, NON APPLIQUÉE : à appliquer juste avant le déploiement de plans-3d v12, avec le
-- « déploie » d'Alex.
--
-- neuf_2d_masse_public(clé programme, page, empreinte de l'adresse) → { statut, chemin, pages } :
--   mêmes programmes que neuf_2d_masse (ville publiée, ni picking ni nomandat, plan de masse converti) ;
--   limite contre l'aspiration : 150 pages de plan de masse par adresse et par jour, compteur à part
--   (« mip: » dans neuf_3d_appels), qui ne touche pas celui des visites 3D (« ip: ») ;
--   aucune note sur une fiche (il n'y a plus de jeton, donc plus de client connu).
-- neuf_2d_masse (avec jeton) reste en place, plus appelée par la v12. Réservée à la clé de service.

create or replace function public.neuf_2d_masse_public(p_programme text, p_page integer, p_ip text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $function$
declare
  c_par_ip constant integer := 150;
  v_jour   date := (now() at time zone 'Europe/Paris')::date;
  v_ni     integer;
  v_prog   text;
  v_pages  integer;
  v_page   integer := coalesce(p_page, 1);
begin
  if p_programme is null or p_programme !~ '^[0-9a-f]{12}$' then
    return jsonb_build_object('statut', 'inconnu');
  end if;

  insert into neuf_3d_appels (qui, jour, n) values ('mip:' || coalesce(p_ip, 'inconnue'), v_jour, 1)
  on conflict (qui, jour) do update set n = neuf_3d_appels.n + 1 returning n into v_ni;
  if v_ni > c_par_ip then
    return jsonb_build_object('statut', 'limite');
  end if;

  select p.id, m.pages into v_prog, v_pages
    from pige_programmes p
    join neuf_villes v on v.etat = 'publiee' and v.dept = p.dept
     and p.ville = any(coalesce(v.pige_villes, array[v.ville]))
     and (v.cps is null or p.cp = any(v.cps))
    join neuf_masses_2d m on m.programme_id = p.id and m.pages > 0
   where neuf_cle(p.id) = p_programme
     and coalesce(p.source, '') not in ('picking', 'nomandat')
   limit 1;
  if v_prog is null or v_page < 1 or v_page > v_pages then
    return jsonb_build_object('statut', 'inconnu');
  end if;

  return jsonb_build_object('statut', 'ok', 'chemin', 'masse/' || p_programme || '/' || v_page || '.webp', 'pages', v_pages);
end;
$function$;

revoke all on function public.neuf_2d_masse_public(text, integer, text) from public, anon, authenticated;
grant execute on function public.neuf_2d_masse_public(text, integer, text) to service_role;

-- Retour arrière (avec l'accord d'Alex) : drop function public.neuf_2d_masse_public(text, integer, text);
