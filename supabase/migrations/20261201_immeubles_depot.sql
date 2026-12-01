-- Documents d'immeuble du promoteur (plans d'étage, parking, notice, façades, coupes, toiture, situation,
-- perspectives) déposés par le robot de pige dans un espace privé « immeubles ».
--
-- Demande de la session Pige et robots (01/12/2026) après la décision d'Alex, relayée par la session mère, de ranger
-- ces documents « chez les deux » (Mac mini et base, en privé). Affichés nulle part (ni CRM ni site) tant qu'Alex
-- ne le demande pas.
-- APPLIQUÉE le 01/12/2026 (migration « immeubles_depot ») sur les mots d'Alex transmis par la session mère :
-- « applique, déploie et pousse » ; puis edge function immeubles-depot v1 déployée.
-- Relu après application : espace immeubles privé (public = false, 60 Mo, 6 types), aucune policy de stockage
-- qui l'ouvre ; trois fonctions security definer, exécution pour service_role seulement (ni anon ni authenticated).
--
-- Additive : un espace de stockage privé et trois fonctions réservées à la clé de service. Rien n'est retiré,
-- effacé ni réécrit ; aucune policy de stockage (seule la clé de service lit et écrit l'espace).
-- Dépend de 20261201_documents_programme_plans_etage.sql (colonne plans_etage_urls et son contrôle de forme).
-- Volume prévu : environ 9,5 Go pour l'Île-de-France (le stockage du projet faisait 32 Go le 01/12/2026).

-- 1. Espace privé : PDF, images et zip, 60 Mo par fichier au plus.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('immeubles', 'immeubles', false, 62914560,
        array['application/pdf', 'image/jpeg', 'image/png', 'image/webp',
              'application/zip', 'application/x-zip-compressed'])
on conflict (id) do nothing;

-- 2. Clé du robot (app_secrets « robot_pige ») et programme connu, avant tout dépôt.
create or replace function public.robot_immeubles_verifier(p_cle text, p_programme_id text)
returns text
language sql
stable
security definer
set search_path = public
as $$
  select case
    when p_cle is null or length(p_cle) < 32
         or not exists (select 1 from public.app_secrets s where s.name = 'robot_pige' and s.value = p_cle) then 'acces_refuse'
    when p_programme_id is null
         or not exists (select 1 from public.pige_programmes p where p.id = p_programme_id) then 'inconnu'
    else 'ok' end;
$$;

-- 3. Ajout d'un plan d'étage à documents_programme.plans_etage_urls, sans doublon sur l'adresse.
--    Les champs vides (niveau, batiment, nom) sont omis de l'entrée. Crée la ligne du programme si elle manque,
--    sans toucher au plan de masse, à la plaquette ni à la maquette.
create or replace function public.robot_immeubles_etage_ajouter(
  p_cle text, p_programme_id text, p_url text, p_niveau int, p_batiment text, p_nom text)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v text := public.robot_immeubles_verifier(p_cle, p_programme_id);
  e jsonb;
begin
  if v <> 'ok' then return v; end if;
  if p_url is null or p_url !~ '^https?://' then return 'invalide'; end if;
  e := jsonb_strip_nulls(jsonb_build_object(
         'url', p_url, 'niveau', p_niveau,
         'batiment', nullif(btrim(left(p_batiment, 40)), ''),
         'nom', nullif(btrim(left(p_nom, 200)), '')));
  insert into public.documents_programme (programme_id) values (p_programme_id)
    on conflict (programme_id) do nothing;
  update public.documents_programme d
     set plans_etage_urls = coalesce(d.plans_etage_urls, '[]'::jsonb) || jsonb_build_array(e),
         maj_le = now()
   where d.programme_id = p_programme_id
     and not jsonb_path_exists(coalesce(d.plans_etage_urls, '[]'::jsonb), '$[*] ? (@.url == $u)',
                               jsonb_build_object('u', p_url));
  return 'ok';
end;
$$;

-- 4. Lien de la maquette 3D du promoteur (remplace le lien précédent s'il y en a un).
create or replace function public.robot_immeubles_maquette(p_cle text, p_programme_id text, p_url text)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v text := public.robot_immeubles_verifier(p_cle, p_programme_id);
begin
  if v <> 'ok' then return v; end if;
  if p_url is null or p_url !~ '^https?://' or length(p_url) > 2000 then return 'invalide'; end if;
  insert into public.documents_programme (programme_id, maquette_3d_url, maj_le) values (p_programme_id, p_url, now())
    on conflict (programme_id) do update set maquette_3d_url = excluded.maquette_3d_url, maj_le = excluded.maj_le;
  return 'ok';
end;
$$;

revoke all on function public.robot_immeubles_verifier(text, text) from public, anon, authenticated;
revoke all on function public.robot_immeubles_etage_ajouter(text, text, text, int, text, text) from public, anon, authenticated;
revoke all on function public.robot_immeubles_maquette(text, text, text) from public, anon, authenticated;
grant execute on function public.robot_immeubles_verifier(text, text) to service_role;
grant execute on function public.robot_immeubles_etage_ajouter(text, text, text, int, text, text) to service_role;
grant execute on function public.robot_immeubles_maquette(text, text, text) to service_role;
