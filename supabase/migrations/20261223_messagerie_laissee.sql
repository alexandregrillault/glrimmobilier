-- Boutons « Messagerie » et « SMS » de la fiche client (demande d'Alex du
-- 23/12/2026 : « quand ils ont appuyé sur messagerie, je veux qu'il y ait marqué
-- dans l'historique du client […] la date […] pour qu'ils aient un suivi », puis
-- « tu rajoutes un bouton messagerie et tu rajoutes un bouton SMS […] parfois ils
-- envoient un message vocal et parfois ils font un SMS », « SMS ou WhatsApp »).
--
-- Chaque message laissé au client est noté
-- (date, commercial, type : 'messagerie' = vocal sur son répondeur,
-- 'sms' = SMS ou WhatsApp, un seul bouton « SMS / WhatsApp ») dans contacts.messages_laisses, à part des tentatives
-- d'appel (contacts.appels) : rien ne change dans la relance jusqu'au 3e essai,
-- le statut, le rappel ou la paternité (la colonne n'entre pas dans les champs
-- que contacts_touch_action compte comme une action).
--
-- Droits de l'appelant (security invoker) : la policy contacts_maj et le trigger
-- contacts_touch_action s'appliquent, comme pour contact_appel_sans_reponse.

alter table public.contacts add column if not exists messages_laisses jsonb not null default '[]'::jsonb;

create or replace function public.contact_message_laisse(p_id uuid, p_type text)
returns jsonb
language plpgsql
security invoker
set search_path to 'public'
as $$
declare
  v_liste jsonb;
begin
  if p_type is null or p_type not in ('messagerie', 'sms') then
    raise exception 'Type de message inconnu : %', coalesce(p_type, '—');
  end if;

  update public.contacts
     set messages_laisses = coalesce(messages_laisses, '[]'::jsonb) || jsonb_build_array(
           jsonb_build_object('le', now(), 'vendeur', coalesce(public.mon_prenom(), vendeur), 'type', p_type))
   where id = p_id
  returning messages_laisses into v_liste;

  if not found then
    raise exception 'Modification refusée sur ce client';
  end if;
  return v_liste;
end;
$$;

revoke all on function public.contact_message_laisse(uuid, text) from public, anon;
grant execute on function public.contact_message_laisse(uuid, text) to authenticated, service_role;
