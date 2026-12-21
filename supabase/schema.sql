-- CineDuniya: run this in Supabase SQL Editor.
-- IMPORTANT: after creating your first account, promote ONLY your own auth user
-- to owner using the one-time SQL statement in supabase/SETUP.md.

create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text,
  role text not null default 'user' check (role in ('user','partner','owner')),
  created_at timestamptz not null default now()
);

create table if not exists public.movies (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  description text,
  category text not null default 'movie',
  language text,
  release_year integer,
  poster_url text,
  playback_url text,
  storage_path text,
  rights_status text not null default 'pending' check (rights_status in ('pending','approved','rejected')),
  rights_evidence text,
  published boolean not null default false,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.partner_requests (
  id uuid primary key default gen_random_uuid(),
  applicant_name text not null,
  applicant_email text not null,
  company text,
  proposal text,
  status text not null default 'pending' check (status in ('pending','reviewing','accepted','declined')),
  created_at timestamptz not null default now()
);

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public
as $$
begin
  insert into public.profiles (id, display_name)
  values (new.id, coalesce(new.raw_user_meta_data->>'display_name',''))
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute procedure public.handle_new_user();

create or replace function public.current_role()
returns text language sql stable security definer set search_path = public
as $$
  select role from public.profiles where id = auth.uid();
$$;

alter table public.profiles enable row level security;
alter table public.movies enable row level security;
alter table public.partner_requests enable row level security;

-- Users may edit only their display name; role changes are never self-service.
revoke update on public.profiles from authenticated;
grant update (display_name) on public.profiles to authenticated;

drop policy if exists "Users can read own profile" on public.profiles;
create policy "Users can read own profile" on public.profiles
for select to authenticated using (id = auth.uid() or public.current_role() = 'owner');

drop policy if exists "Users can update own display name" on public.profiles;
create policy "Users can update own display name" on public.profiles
for update to authenticated using (id = auth.uid())
with check (id = auth.uid() and role = (select p.role from public.profiles p where p.id = auth.uid()));

drop policy if exists "Public can read approved published movies" on public.movies;
create policy "Public can read approved published movies" on public.movies
for select to anon, authenticated
using (published = true and rights_status = 'approved');

drop policy if exists "Owner and partner can read all movies" on public.movies;
create policy "Owner and partner can read all movies" on public.movies
for select to authenticated
using (public.current_role() in ('owner','partner'));

drop policy if exists "Owner and partner can add pending movies" on public.movies;
create policy "Owner and partner can add pending movies" on public.movies
for insert to authenticated
with check (
  public.current_role() in ('owner','partner')
  and created_by = auth.uid()
  and rights_status = 'pending'
  and published = false
);

drop policy if exists "Owner can update movie rights and publishing" on public.movies;
create policy "Owner can update movie rights and publishing" on public.movies
for update to authenticated
using (public.current_role() = 'owner')
with check (public.current_role() = 'owner');

drop policy if exists "Owner can delete movies" on public.movies;
create policy "Owner can delete movies" on public.movies
for delete to authenticated
using (public.current_role() = 'owner');

drop policy if exists "Public can submit partner enquiries" on public.partner_requests;
drop policy if exists "Signed-in users can submit their own partner enquiry" on public.partner_requests;
create policy "Signed-in users can submit their own partner enquiry" on public.partner_requests
for insert to authenticated
with check (
  status = 'pending'
  and lower(applicant_email) = lower(coalesce(auth.jwt()->>'email',''))
);

drop policy if exists "Owner can manage partner enquiries" on public.partner_requests;
create policy "Owner can manage partner enquiries" on public.partner_requests
for all to authenticated
using (public.current_role() = 'owner')
with check (public.current_role() = 'owner');

-- Private media bucket. Do not make the bucket public.
insert into storage.buckets (id, name, public)
values ('cineduniya-media','cineduniya-media',false)
on conflict (id) do nothing;

drop policy if exists "Owner and partner can upload media" on storage.objects;
create policy "Owner and partner can upload media" on storage.objects
for insert to authenticated
with check (
  bucket_id = 'cineduniya-media'
  and public.current_role() in ('owner','partner')
);

drop policy if exists "Owner and partner can read media" on storage.objects;
create policy "Owner and partner can read media" on storage.objects
for select to authenticated
using (
  bucket_id = 'cineduniya-media'
  and public.current_role() in ('owner','partner')
);

drop policy if exists "Owner can delete media" on storage.objects;
create policy "Owner can delete media" on storage.objects
for delete to authenticated
using (
  bucket_id = 'cineduniya-media'
  and public.current_role() = 'owner'
);


-- Owner-only partner application review. Acceptance grants the applicant Partner role
-- only after they have created a CineDuniya account with the same email.
create or replace function public.owner_review_partner_request(
  p_request_id uuid,
  p_decision text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text;
  v_user_id uuid;
begin
  if auth.uid() is null or public.current_role() <> 'owner' then
    raise exception 'Only the CineDuniya Owner can review partner applications';
  end if;
  if p_decision not in ('accepted','declined') then
    raise exception 'Decision must be accepted or declined';
  end if;
  select applicant_email into v_email
  from public.partner_requests
  where id = p_request_id
  for update;
  if v_email is null then
    raise exception 'Partner application not found';
  end if;
  if p_decision = 'accepted' then
    select id into v_user_id
    from auth.users
    where lower(email) = lower(v_email)
    limit 1;
    if v_user_id is null then
      raise exception 'Applicant must create an account with this email before acceptance';
    end if;
    update public.profiles
    set role = 'partner'
    where id = v_user_id and role <> 'owner';
    if not found then
      raise exception 'Applicant profile not found or cannot be assigned Partner access';
    end if;
  end if;
  update public.partner_requests
  set status = p_decision
  where id = p_request_id;
end;
$$;
revoke all on function public.owner_review_partner_request(uuid,text) from public;
grant execute on function public.owner_review_partner_request(uuid,text) to authenticated;
