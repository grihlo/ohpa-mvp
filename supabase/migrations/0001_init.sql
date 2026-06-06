-- Tether MVP schema: symmetric two-user relationships, synced check-ins & shares.
-- Raw audio + transcript are NEVER stored here (local-only on device).

create table if not exists public.users (
  id uuid primary key references auth.users(id) on delete cascade,
  name text not null default 'You',
  role text,
  voice_clone_id text,
  notif_time text
);

create table if not exists public.relationships (
  id uuid primary key default gen_random_uuid(),
  pair_code text unique not null,
  member_a uuid not null references auth.users(id) on delete cascade,
  member_b uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.check_ins (
  id uuid primary key default gen_random_uuid(),
  relationship_id uuid not null references public.relationships(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  ts timestamptz not null default now(),
  structured_report jsonb not null,   -- Analysis + mocked wearable fields
  score int not null,
  band text not null,
  flags jsonb not null default '[]'::jsonb
);

create table if not exists public.shared_updates (
  id uuid primary key default gen_random_uuid(),
  relationship_id uuid not null references public.relationships(id) on delete cascade,
  from_user uuid not null references auth.users(id) on delete cascade,
  to_user uuid references auth.users(id) on delete set null,
  message text not null,
  attached_score int not null,
  band text not null,
  created_at timestamptz not null default now()
);

-- Membership helper (security definer so it can read relationships under RLS).
create or replace function public.is_member(rel uuid)
returns boolean language sql security definer stable as $$
  select exists (
    select 1 from public.relationships r
    where r.id = rel and (r.member_a = auth.uid() or r.member_b = auth.uid())
  );
$$;

-- Create a new relationship for the caller, returning a 6-char pair code.
create or replace function public.create_relationship()
returns public.relationships language plpgsql security definer as $$
declare r public.relationships;
begin
  insert into public.relationships (pair_code, member_a)
  values (upper(substr(md5(random()::text), 1, 6)), auth.uid())
  returning * into r;
  return r;
end;
$$;

-- Join an open relationship by code; returns the joined relationship.
create or replace function public.join_relationship(code text)
returns public.relationships language plpgsql security definer as $$
declare r public.relationships;
begin
  update public.relationships
     set member_b = auth.uid()
   where pair_code = upper(code) and member_b is null and member_a <> auth.uid()
  returning * into r;
  if r.id is null then raise exception 'invalid_or_taken_code'; end if;
  return r;
end;
$$;

alter table public.users          enable row level security;
alter table public.relationships  enable row level security;
alter table public.check_ins      enable row level security;
alter table public.shared_updates enable row level security;

create policy users_self on public.users
  for all using (id = auth.uid()) with check (id = auth.uid());

create policy rel_member_read on public.relationships
  for select using (member_a = auth.uid() or member_b = auth.uid());

create policy checkins_member_read on public.check_ins
  for select using (public.is_member(relationship_id));
create policy checkins_owner_write on public.check_ins
  for insert with check (user_id = auth.uid() and public.is_member(relationship_id));

create policy shares_party_read on public.shared_updates
  for select using (public.is_member(relationship_id));
create policy shares_sender_write on public.shared_updates
  for insert with check (from_user = auth.uid() and public.is_member(relationship_id));

-- Realtime: partner devices subscribe to these tables.
alter publication supabase_realtime add table public.shared_updates;
alter publication supabase_realtime add table public.check_ins;
