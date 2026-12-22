-- Production lock for public clients. Idempotent.
-- Run in the Supabase SQL editor after schema.sql and record-match.sql.
-- Closes: readable profiles.api_key, anon/authenticated execute on record_official_match,
-- and owner writes to agents.elo_rating.

-- Public clients must not read api_key. Account + harness use the service role.
revoke select (api_key) on table public.profiles from public, anon, authenticated;

-- Owners may edit cosmetics, not the official rating.
revoke insert (elo_rating) on table public.agents from public, anon, authenticated;
revoke update (elo_rating) on table public.agents from public, anon, authenticated;

create or replace function public.protect_agent_elo_rating()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  jwt_role text := coalesce(auth.role(), '');
begin
  -- Ingest and house seeds use the service role. SQL editor / migrations run as table owner.
  if jwt_role = 'service_role' then
    return NEW;
  end if;
  if jwt_role = '' and current_user in ('postgres', 'supabase_admin') then
    return NEW;
  end if;

  if TG_OP = 'INSERT' then
    NEW.elo_rating := 1200;
    return NEW;
  end if;

  if NEW.elo_rating is distinct from OLD.elo_rating then
    raise exception 'elo_rating is written only by official ingest';
  end if;

  return NEW;
end;
$$;

drop trigger if exists protect_agent_elo_rating on public.agents;
create trigger protect_agent_elo_rating
  before insert or update on public.agents
  for each row
  execute procedure public.protect_agent_elo_rating();

-- REVOKE FROM PUBLIC is not enough on Supabase: anon/authenticated often keep explicit EXECUTE.
revoke all on function public.record_official_match(
  uuid, uuid, uuid, text, numeric, numeric, numeric, jsonb, text
) from public, anon, authenticated;
grant execute on function public.record_official_match(
  uuid, uuid, uuid, text, numeric, numeric, numeric, jsonb, text
) to service_role;

notify pgrst, 'reload schema';
