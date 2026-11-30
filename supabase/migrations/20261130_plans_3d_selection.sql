-- « Ma sélection » du site : détail des logements choisis par le client, pour la note de sa fiche.
--
-- Appliquée le 30/11/2026 (migration « plans_3d_selection ») au « Déploie et pousse » d'Alex, juste avant
-- plans-3d v10, qui l'appelle.
-- Demande d'Alex du 30/11/2026 (session mère) : « Le but, ça va être que le client […] puisse sélectionner
-- les appartements qu'il veut mettre dans son panier et sur lequel il veut qu'on discute. »
-- Lecture seule, additive (nouvelle fonction), réservée à la clé de service (edge function plans-3d).
-- Ne renvoie que des logements du programme demandé, montré sur le site (mêmes conditions que
-- neuf_3d_programme) ; une clé inconnue ou d'un autre programme est simplement absente ; 20 clés au plus.

create or replace function public.neuf_3d_selection(p_programme text, p_lots text[])
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  with demandees as (
    select distinct on (c) c, o
      from unnest((coalesce(p_lots, '{}'::text[]))[1:20]) with ordinality as x(c, o)
     where c ~ '^[0-9a-f]{12}$'
     order by c, o
  ), prog as (
    select p.id
      from pige_programmes p
      join neuf_villes v on v.etat = 'publiee' and v.dept = p.dept
       and p.ville = any(coalesce(v.pige_villes, array[v.ville]))
       and (v.cps is null or p.cp = any(v.cps))
     where neuf_cle(p.id) = p_programme
       and coalesce(p.source, '') not in ('picking', 'nomandat')
     limit 1
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'numero', nullif(btrim(l.n), ''), 'typo', l.typo, 'surface', l.surf, 'etage', nullif(btrim(l.etage), ''))
           order by d.o), '[]'::jsonb)
    from prog
    join pige_lots l on l.programme_id = prog.id
    join demandees d on d.c = neuf_cle(l.id);
$$;
revoke all on function public.neuf_3d_selection(text, text[]) from public, anon, authenticated;
grant execute on function public.neuf_3d_selection(text, text[]) to service_role;
