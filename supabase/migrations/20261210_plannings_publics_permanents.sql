-- Plannings publics permanents (décision d'Alex du 10/12/2026 : « Oui, sans expiration »).
--
-- Le lien public d'un commercial (rdv_liens.origine = 'public', adresse rdv/?v=<prénom>)
-- recevait à sa création la date de fin par défaut de la table (now() + 90 jours), comme un
-- lien client. Ceux de Théophile, Anaïs, Alexandre, Louis (et Jules, Nour) créés le 02/09 ou
-- le 09/09/2026 ont expiré le 01/12/2026 : depuis, la page affiche « Ce lien a expiré » à tout
-- visiteur, dont ceux du bouton « Voir le planning » du robot Instagram. Fabien et Madina
-- expiraient les 03 et 05/01/2027.
-- Les liens personnels des clients (origine null, 'public_pris'…) gardent leurs 90 jours.
--
-- Valeurs avant correction (pour mémoire) :
--   Alexandre 2026-12-01 15:03, Anais 2026-12-01 11:50, Fabien 2027-01-03 17:52,
--   Jules 2026-12-01 13:52, Louis 2026-12-01 12:00, Madina 2027-01-05 15:07,
--   Nour 2026-12-01 14:01, Théophile 2026-12-01 11:48 (UTC).

update public.rdv_liens set expires_at = null where origine = 'public';

-- Un lien public créé ou modifié plus tard n'a jamais de date de fin.
create or replace function public.rdv_liens_public_sans_fin()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if new.origine = 'public' then
    new.expires_at := null;
  end if;
  return new;
end;
$$;

drop trigger if exists rdv_liens_public_sans_fin on public.rdv_liens;
create trigger rdv_liens_public_sans_fin
  before insert or update of origine, expires_at on public.rdv_liens
  for each row execute function public.rdv_liens_public_sans_fin();

revoke all on function public.rdv_liens_public_sans_fin() from public, anon, authenticated;
