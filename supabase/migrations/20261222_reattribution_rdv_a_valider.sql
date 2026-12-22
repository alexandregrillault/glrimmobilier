-- Réattribution : les demandes de rendez-vous non validées suivent le nouveau vendeur
-- Demande d'Alex du 22/12/2026 (« Oui, fais suivre ») : quand un client change de
-- vendeur, sa demande de rendez-vous arrive chez le nouveau propriétaire, même si
-- l'heure est passée. Constat : deux clients transférés de Théophile à Fabien
-- restaient « à valider » chez Théophile, leur créneau du matin étant déjà passé.
--
-- Avant : seuls les rendez-vous à venir (fin > now()) étaient déplacés.
-- Maintenant : en plus, les créneaux « reserve » (réservés par le client, pas
-- validés) et « propose » (proposés au client, sans réponse) sont déplacés quelle
-- que soit leur date. Un rendez-vous confirmé et passé reste chez l'ancien
-- vendeur : c'est lui qui l'a tenu.
-- Si le nouveau vendeur a déjà un rendez-vous (autre qu'un créneau libre) à la
-- même heure, le créneau n'est pas déplacé (contrainte unique vendeur + début),
-- pour ne jamais bloquer la réattribution.
-- Sauvegarde de l'ancienne fonction : table fonctions_backup_20261222.

create or replace function public.contacts_reattribution_activites()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  r record; conserve boolean;
begin
  if new.vendeur is null or old.vendeur is null or new.vendeur = old.vendeur then
    return null;
  end if;
  conserve := jsonb_typeof(new.activites) = 'array' and exists (
    select 1 from jsonb_array_elements(new.activites) e
     where e->>'par' = old.vendeur and coalesce((e->>'conserve')::boolean, false));

  for r in
    select * from public.creneaux
     where contact_id = new.id
       and vendeur = old.vendeur
       and (
         (statut in ('reserve','propose','confirme') and fin > now())
         or statut in ('reserve','propose')
       )
       and not (conserve and coalesce(origine, '') = 'rappel')
  loop
    if coalesce(r.bloquant, true) then
      delete from public.creneaux
       where vendeur = new.vendeur and statut = 'libre'
         and debut < r.fin and fin > r.debut;
    end if;
    if exists (select 1 from public.creneaux
                where vendeur = new.vendeur and debut = r.debut and id <> r.id) then
      continue;
    end if;
    update public.creneaux set vendeur = new.vendeur where id = r.id;
  end loop;

  update public.rdv_liens set vendeur = new.vendeur
   where contact_id = new.id and vendeur is distinct from new.vendeur
     and (expires_at is null or expires_at > now());

  update public.selections set vendeur = new.vendeur
   where contact_id = new.id and vendeur = old.vendeur
     and (expires_at is null or expires_at > now());

  return null;
end;
$function$;
