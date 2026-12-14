-- Programmes de la pige « revenus » après une absence (demande d'Alex du 14/12/2026,
-- relayée par la session mère : « une étiquette revenant ou quelque chose comme ça »).
-- La pige (normalize.py) calcule p['revenu'] : absent de la pige d'avant, vu dans une plus ancienne
-- (et met alors p['nouveau'] à faux). Cette migration :
--   1. sauvegarde pige_import_from_brut (fonctions_backup_20261214) ;
--   2. ajoute la colonne pige_programmes.revenu (boolean, faux par défaut), à côté de « nouveau » ;
--   3. fait lire ce champ par pige_import_from_brut. Tolérante : champ absent du tampon,
--      vide ou illisible = faux, jamais d'erreur (un import n'est jamais refusé pour ça).
-- Le reste de la fonction est inchangé, mot pour mot.
-- La carte (pige_carte_construire) lit déjà la ligne complète (colonne data) : p.revenu y arrivera
-- dès que la pige l'enverra, sans autre changement de la base.

create table if not exists public.fonctions_backup_20261214 (nom text, definition text, sauve_le timestamptz default now());
alter table public.fonctions_backup_20261214 enable row level security;
insert into public.fonctions_backup_20261214 (nom, definition)
select 'pige_import_from_brut', pg_get_functiondef('public.pige_import_from_brut'::regproc);

alter table public.pige_programmes add column if not exists revenu boolean not null default false;

CREATE OR REPLACE FUNCTION public.pige_import_from_brut()
 RETURNS TABLE(nb_programmes integer, nb_lots integer, pige_date date)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
#variable_conflict use_column
declare m jsonb; np int; nl int; d date; nlog int; nlib int; nev int;
begin
  select payload into m from pige_brut where kind = 'meta' order by created_at desc limit 1;
  if m is null then raise exception 'pige_brut : pas de ligne meta'; end if;
  d := (m->'meta'->>'pige_date')::date;

  create temp table tp on commit drop as
    select distinct on (r->>'id') r from pige_brut b, jsonb_array_elements(b.payload->'rows') r where b.kind = 'programmes';
  create temp table tl on commit drop as
    select distinct on (r->>'id') r from pige_brut b, jsonb_array_elements(b.payload->'rows') r where b.kind = 'lots';

  -- on conserve la date de première pige de chaque programme déjà connu avant de vider la table
  create temp table anciennes_dates on commit drop as
    select id, premiere_pige from pige_programmes;

  alter table pige_lots drop constraint if exists pige_lots_programme_id_fkey;
  truncate pige_lots, pige_programmes;

  insert into pige_programmes (id,nom,promoteur,extranet,source,ville,cp,dept,lat,lng,livraison,livraison_key,fisc,prix_min,prix_max,nb_lots_piges,nb_libres,commission_pct,gare,gare_dist,nouveau,revenu,data,maj_at,premiere_pige)
  select r->>'id', r->>'nom', r->>'promoteur', r->>'extranet', r->>'source', r->>'ville', r->>'cp', r->>'dept',
         (r->>'lat')::double precision, (r->>'lng')::double precision, r->>'livraison', (r->>'livraison_key')::double precision,
         coalesce(r->'fisc','[]'::jsonb), (r->>'prix_min')::numeric, (r->>'prix_max')::numeric, (r->>'nb_lots_piges')::int, (r->>'nb_libres')::int,
         (r->>'commission_pct')::numeric, r->>'gare', (r->>'gare_dist')::int, coalesce((r->>'nouveau')::boolean,false),
         -- revenu après une absence (14/12/2026) : absent ou illisible = faux, sans erreur
         coalesce(lower(r->>'revenu'), '') in ('true', 't', '1', 'oui'),
         r, now(),
         coalesce((select ad.premiere_pige from anciennes_dates ad where ad.id = r->>'id'), d)
  from tp;
  get diagnostics np = row_count;

  insert into pige_lots (id,programme_id,n,type,typo,pieces,surf,etage,prix,prix_m2,st,ext,pk,top,nouveau,data,maj_at)
  select r->>'id', r->>'programme_id', r->>'n', r->>'type', r->>'typo', (r->>'pieces')::int, (r->>'surf')::numeric, r->>'etage',
         (r->>'prix')::numeric, (r->>'prix_m2')::int, r->>'st', coalesce((r->>'ext')::boolean,false), coalesce((r->>'pk')::boolean,false),
         coalesce((r->>'top')::boolean,false), coalesce((r->>'nouveau')::boolean,false), r, now()
  from tl where exists (select 1 from pige_programmes p where p.id = r->>'programme_id')
  on conflict (id) do nothing;
  get diagnostics nl = row_count;

  alter table pige_lots add constraint pige_lots_programme_id_fkey foreign key (programme_id) references pige_programmes(id) on delete cascade;

  select count(*) filter (where type in ('Appartement','Maison')), count(*) filter (where type in ('Appartement','Maison') and st in ('libre','option')) into nlog, nlib from pige_lots;

  insert into pige_maj (pige_date, prev_date, nb_programmes, nb_lots, nb_logements, nb_libres, nb_nouveaux_programmes, nb_nouveaux_lots, nb_baisses, nb_hausses, nb_liberes, nb_optionnes, nb_vendus, nb_programmes_termines, nb_dedoublonnes, rapport_html)
  values (d, (m->'meta'->>'prev_date')::date, np, nl, nlog, nlib,
    replace((regexp_match(m->>'rapport', '<b>([0-9 ]+)</b><small>nouveaux programmes'))[1],' ','')::int,
    replace((regexp_match(m->>'rapport', '<b>([0-9 ]+)</b><small>nouveaux lots'))[1],' ','')::int,
    replace((regexp_match(m->>'rapport', '<b>([0-9 ]+)</b><small>baisses de prix'))[1],' ','')::int,
    replace((regexp_match(m->>'rapport', '<b>([0-9 ]+)</b><small>hausses de prix'))[1],' ','')::int,
    replace((regexp_match(m->>'rapport', '<b>([0-9 ]+)</b><small>lots redevenus libres'))[1],' ','')::int,
    replace((regexp_match(m->>'rapport', '<b>([0-9 ]+)</b><small>lots passés en option'))[1],' ','')::int,
    replace((regexp_match(m->>'rapport', '<b>([0-9 ]+)</b><small>lots sortis du stock'))[1],' ','')::int,
    replace((regexp_match(m->>'rapport', '<b>([0-9 ]+)</b><small>programmes terminés'))[1],' ','')::int,
    (m->'meta'->>'nb_dedoublonnes')::int, m->>'rapport');

  -- historique append-only : les évènements détectés pour cette pige (jamais tronqué)
  insert into pige_evenements (pige_date, type, programme_id, lot_id, promoteur, ville, nom_programme, ancienne_valeur, nouvelle_valeur)
  select d, r->>'type', r->>'programme_id', r->>'lot_id', r->>'promoteur', r->>'ville', r->>'nom_programme', r->>'ancienne_valeur', r->>'nouvelle_valeur'
  from pige_brut b, jsonb_array_elements(b.payload->'rows') r where b.kind = 'evenements';
  get diagnostics nev = row_count;

  -- archive complète de cette pige (état intégral, jamais écrasée ni tronquée — une ligne par date)
  insert into pige_archives (pige_date, nb_programmes, nb_lots, programmes, lots)
  select d, np, nl, (select jsonb_agg(data) from pige_programmes), (select jsonb_agg(data) from pige_lots)
  on conflict (pige_date) do update set nb_programmes = excluded.nb_programmes, nb_lots = excluded.nb_lots,
    programmes = excluded.programmes, lots = excluded.lots, created_at = now();

  truncate pige_brut;
  drop table if exists pige_programmes_new; drop table if exists pige_lots_new;
  return query select np, nl, d;
end $function$;
