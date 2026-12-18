-- Contrôle des dépôts de l'edge function perspectives-depot (perspective d'immeuble par programme, espace
-- public « perspectives », voir 20261218_stockage_perspectives.sql).
-- PRÉPARÉE le 18/12/2026, NON APPLIQUÉE : à appliquer juste avant le déploiement de perspectives-depot,
-- avec l'accord d'Alex.
--
-- robot_perspective_verifier(clé du robot, clé publique du programme) :
--   'acces_refuse' = clé du robot absente ou fausse (même contrôle que robot_plans_2d_verifier et
--                    robot_masses_2d_verifier : app_secrets « robot_pige ») ;
--   'inconnu'      = aucune ligne de pige_programmes n'a cette clé publique (neuf_cle(id)) ;
--   'ok'           = dépôt ou retrait autorisé.
-- Appelée seulement par l'edge function (clé de service) : fermée à anon et aux comptes connectés.
-- Lecture seule, rien n'est écrit en base (l'image est la seule trace).

create or replace function public.robot_perspective_verifier(p_cle text, p_cle_prog text)
returns text
language sql
stable
security definer
set search_path = public
as $function$
  select case
    when p_cle is null or length(p_cle) < 32
         or not exists (select 1 from public.app_secrets s where s.name = 'robot_pige' and s.value = p_cle) then 'acces_refuse'
    when p_cle_prog is null or p_cle_prog !~ '^[0-9a-f]{12}$'
         or not exists (select 1 from public.pige_programmes p where public.neuf_cle(p.id) = p_cle_prog) then 'inconnu'
    else 'ok' end;
$function$;

revoke all on function public.robot_perspective_verifier(text, text) from public, anon, authenticated;
grant execute on function public.robot_perspective_verifier(text, text) to service_role;

-- Retour arrière (avec l'accord d'Alex) : drop function public.robot_perspective_verifier(text, text);
