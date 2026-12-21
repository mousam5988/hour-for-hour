-- =====================================================================
--  Skill Bank (Hour for Hour) — database schema for Supabase
--  بنك المهارات (ساعة بساعة) — قاعدة البيانات على Supabase
--
--  HOW TO USE / طريقة الاستخدام:
--  Supabase dashboard → SQL Editor → New query → paste this whole file → Run.
--  افتح Supabase → SQL Editor → New query → الصق الملف كله → Run.
--
--  Safe to run once on a NEW project. It creates:
--    profiles, listings, exchanges, ledger, reviews, reports, app_settings
--  Every hour movement goes through the functions below, never directly
--  from the browser, so balances cannot be edited by members.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) Settings (one row). Change values here or later with an UPDATE.
-- ---------------------------------------------------------------------
create table if not exists public.app_settings (
  id                     int primary key default 1 check (id = 1),
  welcome_hours          numeric(4,1) not null default 3,   -- hours given when a member is approved
  max_hours_per_exchange numeric(4,1) not null default 8,
  max_open_listings      int          not null default 10   -- per member
);
insert into public.app_settings (id) values (1) on conflict (id) do nothing;

-- ---------------------------------------------------------------------
-- 2) Tables
-- ---------------------------------------------------------------------
create table if not exists public.profiles (
  id               uuid primary key references auth.users(id) on delete cascade,
  full_name        text not null default '' check (char_length(full_name) <= 80),
  phone            text not null default '' check (char_length(phone) <= 20),
  area             text not null default '' check (char_length(area) <= 60),
  bio              text not null default '' check (char_length(bio) <= 400),
  skills           text[] not null default '{}' check (cardinality(skills) <= 12),
  lang             text not null default 'ar' check (lang in ('ar','en')),
  agreed_rules_at  timestamptz,
  status           text not null default 'new'
                   check (status in ('new','pending','approved','suspended')),
  is_admin         boolean not null default false,
  balance          numeric(6,1) not null default 0 check (balance >= 0),
  welcome_given    boolean not null default false,
  rating_sum       int not null default 0,
  rating_count     int not null default 0,
  exchanges_done   int not null default 0,
  created_at       timestamptz not null default now()
);

create table if not exists public.listings (
  id           uuid primary key default gen_random_uuid(),
  owner_id     uuid not null default auth.uid(),
  kind         text not null check (kind in ('offer','request')),
  category     text not null check (category in
                 ('education','languages','tech','career','home','creative','paperwork','care','other')),
  title        text not null check (char_length(title) between 4 and 90),
  description  text not null default '' check (char_length(description) <= 600),
  hours        numeric(3,1) not null check (hours >= 0.5 and hours <= 8 and hours * 2 = floor(hours * 2)),
  mode         text not null default 'online' check (mode in ('online','in_person','either')),
  area         text not null default '' check (char_length(area) <= 60),
  active       boolean not null default true,
  created_at   timestamptz not null default now(),
  constraint listings_owner_fk foreign key (owner_id) references public.profiles(id) on delete cascade
);
create index if not exists listings_active_idx on public.listings (active, kind, created_at desc);
create index if not exists listings_owner_idx  on public.listings (owner_id);

create table if not exists public.exchanges (
  id              uuid primary key default gen_random_uuid(),
  listing_id      uuid references public.listings(id) on delete set null,
  listing_title   text not null,
  listing_kind    text not null,
  category        text not null,
  provider_id     uuid not null,
  receiver_id     uuid not null,
  initiator_id    uuid not null,
  hours           numeric(3,1) not null check (hours > 0),
  note            text not null default '',
  status          text not null default 'proposed' check (status in
                    ('proposed','accepted','completed','declined','cancelled','disputed','refunded')),
  dispute_reason  text,
  disputed_by     uuid,
  created_at      timestamptz not null default now(),
  accepted_at     timestamptz,
  closed_at       timestamptz,
  constraint exchanges_provider_fk foreign key (provider_id) references public.profiles(id) on delete cascade,
  constraint exchanges_receiver_fk foreign key (receiver_id) references public.profiles(id) on delete cascade,
  constraint exchanges_parties_differ check (provider_id <> receiver_id)
);
create index if not exists exchanges_provider_idx on public.exchanges (provider_id, created_at desc);
create index if not exists exchanges_receiver_idx on public.exchanges (receiver_id, created_at desc);
create index if not exists exchanges_status_idx   on public.exchanges (status);

create table if not exists public.ledger (
  id           bigint generated always as identity primary key,
  user_id      uuid not null references public.profiles(id) on delete cascade,
  delta        numeric(6,1) not null,
  reason       text not null check (reason in
                 ('welcome','escrow_hold','escrow_refund','earned','admin_adjust')),
  exchange_id  uuid references public.exchanges(id) on delete set null,
  memo         text not null default '',
  created_at   timestamptz not null default now()
);
create index if not exists ledger_user_idx on public.ledger (user_id, created_at desc);

create table if not exists public.reviews (
  id           bigint generated always as identity primary key,
  exchange_id  uuid not null references public.exchanges(id) on delete cascade,
  rater_id     uuid not null references public.profiles(id) on delete cascade,
  ratee_id     uuid not null references public.profiles(id) on delete cascade,
  stars        int  not null check (stars between 1 and 5),
  comment      text not null default '' check (char_length(comment) <= 300),
  created_at   timestamptz not null default now(),
  unique (exchange_id, rater_id)
);

create table if not exists public.reports (
  id            bigint generated always as identity primary key,
  reporter_id   uuid not null references public.profiles(id) on delete cascade,
  listing_id    uuid references public.listings(id) on delete set null,
  target_user   uuid references public.profiles(id) on delete set null,
  reason        text not null check (char_length(reason) between 3 and 500),
  resolved      boolean not null default false,
  created_at    timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- 3) Helpers
-- ---------------------------------------------------------------------
create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select p.is_admin and p.status = 'approved' from public.profiles p where p.id = auth.uid()), false);
$$;

create or replace function public.is_approved() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select p.status = 'approved' from public.profiles p where p.id = auth.uid()), false);
$$;

-- New sign-up → empty profile row (status 'new').
-- WhatsApp sign-ups get their verified number pre-filled.
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, phone)
  values (new.id, case when coalesce(new.phone, '') <> '' then '+' || ltrim(new.phone, '+') else '' end)
  on conflict (id) do nothing;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Keep listing owners honest: they may edit their listing but not move it to someone else.
create or replace function public.listings_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare s public.app_settings;
begin
  select * into s from public.app_settings where id = 1;
  if new.hours > s.max_hours_per_exchange then
    raise exception 'hours_too_high';
  end if;
  if tg_op = 'INSERT' then
    if (select count(*) from public.listings where owner_id = new.owner_id and active) >= s.max_open_listings then
      raise exception 'too_many_listings';
    end if;
    new.created_at := now();
  else
    new.owner_id := old.owner_id;
    new.created_at := old.created_at;
  end if;
  return new;
end $$;

drop trigger if exists listings_guard_trg on public.listings;
create trigger listings_guard_trg
  before insert or update on public.listings
  for each row execute function public.listings_guard();

-- ---------------------------------------------------------------------
-- 4) Row Level Security
-- ---------------------------------------------------------------------
alter table public.app_settings enable row level security;
alter table public.profiles     enable row level security;
alter table public.listings     enable row level security;
alter table public.exchanges    enable row level security;
alter table public.ledger       enable row level security;
alter table public.reviews      enable row level security;
alter table public.reports      enable row level security;

-- Start from zero: nobody can touch tables directly unless granted below.
revoke all on public.app_settings, public.profiles, public.listings, public.exchanges,
              public.ledger, public.reviews, public.reports from anon, authenticated;

-- settings: any signed-in user may read
grant select on public.app_settings to authenticated;
drop policy if exists settings_read on public.app_settings;
create policy settings_read on public.app_settings for select to authenticated using (true);

-- profiles: public columns only (phone, balance, admin flag stay private)
grant select (id, full_name, area, bio, skills, status, rating_sum, rating_count, exchanges_done, created_at)
  on public.profiles to authenticated;
drop policy if exists profiles_read on public.profiles;
create policy profiles_read on public.profiles for select to authenticated
  using (id = auth.uid() or public.is_admin() or (public.is_approved() and status = 'approved'));

-- listings: approved members read active ones; owners manage their own
grant select, insert, update on public.listings to authenticated;
drop policy if exists listings_read on public.listings;
create policy listings_read on public.listings for select to authenticated
  using (owner_id = auth.uid() or public.is_admin() or (public.is_approved() and active));
drop policy if exists listings_insert on public.listings;
create policy listings_insert on public.listings for insert to authenticated
  with check (owner_id = auth.uid() and public.is_approved());
drop policy if exists listings_update on public.listings;
create policy listings_update on public.listings for update to authenticated
  using (owner_id = auth.uid() or public.is_admin())
  with check (owner_id = auth.uid() or public.is_admin());

-- exchanges: only the two parties (and admins) can see; changes via functions only
grant select on public.exchanges to authenticated;
drop policy if exists exchanges_read on public.exchanges;
create policy exchanges_read on public.exchanges for select to authenticated
  using (auth.uid() in (provider_id, receiver_id) or public.is_admin());

-- ledger: own rows only
grant select on public.ledger to authenticated;
drop policy if exists ledger_read on public.ledger;
create policy ledger_read on public.ledger for select to authenticated
  using (user_id = auth.uid() or public.is_admin());

-- reviews: parties and admins
grant select on public.reviews to authenticated;
drop policy if exists reviews_read on public.reviews;
create policy reviews_read on public.reviews for select to authenticated
  using (auth.uid() in (rater_id, ratee_id) or public.is_admin());

-- reports: admins only (members create them through report_content)
grant select on public.reports to authenticated;
drop policy if exists reports_read on public.reports;
create policy reports_read on public.reports for select to authenticated
  using (public.is_admin());

-- ---------------------------------------------------------------------
-- 5) Member functions (called from the app with supabase.rpc)
-- ---------------------------------------------------------------------
create or replace function public.get_my_profile() returns jsonb
language sql stable security definer set search_path = public as $$
  select to_jsonb(p) - 'welcome_given' from public.profiles p where p.id = auth.uid();
$$;

create or replace function public.save_profile(
  p_full_name text, p_phone text, p_area text, p_bio text,
  p_skills text[], p_lang text, p_agree boolean
) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.profiles;
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  if char_length(trim(coalesce(p_full_name,''))) < 2 then raise exception 'name_required'; end if;
  if coalesce(p_phone,'') !~ '^\+?[0-9 ]{8,16}$' then raise exception 'phone_invalid'; end if;

  update public.profiles set
    full_name       = left(trim(p_full_name), 80),
    phone           = trim(p_phone),
    area            = left(trim(coalesce(p_area,'')), 60),
    bio             = left(trim(coalesce(p_bio,'')), 400),
    skills          = coalesce(p_skills[1:12], '{}'),
    lang            = case when p_lang in ('ar','en') then p_lang else lang end,
    agreed_rules_at = case when p_agree and agreed_rules_at is null then now() else agreed_rules_at end,
    status          = case when status = 'new' and p_agree then 'pending' else status end
  where id = auth.uid()
  returning * into r;

  if not found then raise exception 'profile_missing'; end if;
  if r.status = 'new' then raise exception 'rules_not_accepted'; end if;
  return to_jsonb(r) - 'welcome_given';
end $$;

-- Ask for a service (on an offer) or offer to help (on a request)
create or replace function public.request_exchange(p_listing uuid, p_note text default '')
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  l public.listings;
  me uuid := auth.uid();
  v_provider uuid; v_receiver uuid; v_id uuid; v_bal numeric;
begin
  if not public.is_approved() then raise exception 'not_approved'; end if;
  select * into l from public.listings where id = p_listing and active;
  if not found then raise exception 'listing_not_found'; end if;
  if l.owner_id = me then raise exception 'own_listing'; end if;
  if not exists (select 1 from public.profiles where id = l.owner_id and status = 'approved') then
    raise exception 'listing_not_found';
  end if;
  if exists (select 1 from public.exchanges
             where listing_id = l.id and initiator_id = me and status in ('proposed','accepted','disputed')) then
    raise exception 'already_requested';
  end if;

  if l.kind = 'offer' then v_provider := l.owner_id; v_receiver := me;
  else                     v_provider := me;         v_receiver := l.owner_id; end if;

  if v_receiver = me then
    select balance into v_bal from public.profiles where id = me;
    if v_bal < l.hours then raise exception 'insufficient_balance'; end if;
  end if;

  insert into public.exchanges (listing_id, listing_title, listing_kind, category,
                                provider_id, receiver_id, initiator_id, hours, note)
  values (l.id, l.title, l.kind, l.category, v_provider, v_receiver, me, l.hours,
          left(coalesce(p_note,''), 300))
  returning id into v_id;
  return v_id;
end $$;

-- The other side accepts or declines. Accepting holds the receiver's hours (escrow).
create or replace function public.respond_exchange(p_exchange uuid, p_accept boolean)
returns text
language plpgsql security definer set search_path = public as $$
declare e public.exchanges; me uuid := auth.uid(); v_other uuid; v_bal numeric;
begin
  if not public.is_approved() then raise exception 'not_approved'; end if;
  select * into e from public.exchanges where id = p_exchange for update;
  if not found then raise exception 'exchange_not_found'; end if;
  if e.status <> 'proposed' then raise exception 'invalid_state'; end if;
  v_other := case when e.initiator_id = e.provider_id then e.receiver_id else e.provider_id end;
  if me <> v_other then raise exception 'forbidden'; end if;

  if not p_accept then
    update public.exchanges set status = 'declined', closed_at = now() where id = e.id;
    return 'declined';
  end if;

  select balance into v_bal from public.profiles where id = e.receiver_id for update;
  if v_bal < e.hours then raise exception 'insufficient_balance'; end if;

  update public.profiles set balance = balance - e.hours where id = e.receiver_id;
  insert into public.ledger (user_id, delta, reason, exchange_id, memo)
  values (e.receiver_id, -e.hours, 'escrow_hold', e.id, e.listing_title);
  update public.exchanges set status = 'accepted', accepted_at = now() where id = e.id;
  return 'accepted';
end $$;

-- Only the receiver confirms the service happened → hours go to the provider.
create or replace function public.complete_exchange(p_exchange uuid)
returns text
language plpgsql security definer set search_path = public as $$
declare e public.exchanges;
begin
  select * into e from public.exchanges where id = p_exchange for update;
  if not found then raise exception 'exchange_not_found'; end if;
  if e.receiver_id <> auth.uid() then raise exception 'forbidden'; end if;
  if e.status <> 'accepted' then raise exception 'invalid_state'; end if;

  update public.profiles set balance = balance + e.hours, exchanges_done = exchanges_done + 1
   where id = e.provider_id;
  update public.profiles set exchanges_done = exchanges_done + 1 where id = e.receiver_id;
  insert into public.ledger (user_id, delta, reason, exchange_id, memo)
  values (e.provider_id, e.hours, 'earned', e.id, e.listing_title);
  update public.exchanges set status = 'completed', closed_at = now() where id = e.id;
  return 'completed';
end $$;

-- Before acceptance: either side may cancel.
-- After acceptance: only the provider may cancel (hours go back to the receiver).
-- A receiver with a problem uses dispute_exchange instead.
create or replace function public.cancel_exchange(p_exchange uuid)
returns text
language plpgsql security definer set search_path = public as $$
declare e public.exchanges; me uuid := auth.uid();
begin
  select * into e from public.exchanges where id = p_exchange for update;
  if not found then raise exception 'exchange_not_found'; end if;
  if me not in (e.provider_id, e.receiver_id) then raise exception 'forbidden'; end if;

  if e.status = 'proposed' then
    update public.exchanges set status = 'cancelled', closed_at = now() where id = e.id;
    return 'cancelled';
  elsif e.status = 'accepted' then
    if me <> e.provider_id then raise exception 'receiver_must_dispute'; end if;
    update public.profiles set balance = balance + e.hours where id = e.receiver_id;
    insert into public.ledger (user_id, delta, reason, exchange_id, memo)
    values (e.receiver_id, e.hours, 'escrow_refund', e.id, e.listing_title);
    update public.exchanges set status = 'refunded', closed_at = now() where id = e.id;
    return 'refunded';
  end if;
  raise exception 'invalid_state';
end $$;

create or replace function public.dispute_exchange(p_exchange uuid, p_reason text)
returns text
language plpgsql security definer set search_path = public as $$
declare e public.exchanges; me uuid := auth.uid();
begin
  select * into e from public.exchanges where id = p_exchange for update;
  if not found then raise exception 'exchange_not_found'; end if;
  if me not in (e.provider_id, e.receiver_id) then raise exception 'forbidden'; end if;
  if e.status <> 'accepted' then raise exception 'invalid_state'; end if;
  if char_length(trim(coalesce(p_reason,''))) < 3 then raise exception 'reason_required'; end if;
  update public.exchanges
     set status = 'disputed', dispute_reason = left(trim(p_reason), 500), disputed_by = me
   where id = e.id;
  return 'disputed';
end $$;

-- Contact details of the other party, only once an exchange is accepted.
create or replace function public.get_exchange_contact(p_exchange uuid)
returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare e public.exchanges; me uuid := auth.uid(); v_other uuid; r jsonb;
begin
  select * into e from public.exchanges where id = p_exchange;
  if not found then raise exception 'exchange_not_found'; end if;
  if me not in (e.provider_id, e.receiver_id) then raise exception 'forbidden'; end if;
  if e.status not in ('accepted','disputed','completed') then raise exception 'not_yet_accepted'; end if;
  v_other := case when me = e.provider_id then e.receiver_id else e.provider_id end;
  select jsonb_build_object('full_name', full_name, 'phone', phone) into r
    from public.profiles where id = v_other;
  return r;
end $$;

create or replace function public.leave_review(p_exchange uuid, p_stars int, p_comment text default '')
returns text
language plpgsql security definer set search_path = public as $$
declare e public.exchanges; me uuid := auth.uid(); v_ratee uuid;
begin
  select * into e from public.exchanges where id = p_exchange;
  if not found then raise exception 'exchange_not_found'; end if;
  if me not in (e.provider_id, e.receiver_id) then raise exception 'forbidden'; end if;
  if e.status <> 'completed' then raise exception 'invalid_state'; end if;
  if p_stars not between 1 and 5 then raise exception 'stars_invalid'; end if;
  v_ratee := case when me = e.provider_id then e.receiver_id else e.provider_id end;
  begin
    insert into public.reviews (exchange_id, rater_id, ratee_id, stars, comment)
    values (e.id, me, v_ratee, p_stars, left(coalesce(p_comment,''), 300));
  exception when unique_violation then
    raise exception 'already_reviewed';
  end;
  update public.profiles set rating_sum = rating_sum + p_stars, rating_count = rating_count + 1
   where id = v_ratee;
  return 'ok';
end $$;

create or replace function public.report_content(p_listing uuid, p_user uuid, p_reason text)
returns text
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  if char_length(trim(coalesce(p_reason,''))) < 3 then raise exception 'reason_required'; end if;
  insert into public.reports (reporter_id, listing_id, target_user, reason)
  values (auth.uid(), p_listing, p_user, left(trim(p_reason), 500));
  return 'ok';
end $$;

-- ---------------------------------------------------------------------
-- 6) Coordinator (admin) functions
-- ---------------------------------------------------------------------
create or replace function public.admin_list_members(p_status text default null)
returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', p.id, 'full_name', p.full_name, 'phone', p.phone, 'email', u.email, 'auth_phone', u.phone,
      'area', p.area, 'bio', p.bio, 'skills', p.skills, 'status', p.status,
      'is_admin', p.is_admin, 'balance', p.balance, 'exchanges_done', p.exchanges_done,
      'rating_sum', p.rating_sum, 'rating_count', p.rating_count, 'created_at', p.created_at)
      order by case p.status when 'pending' then 0 when 'new' then 1 when 'approved' then 2 else 3 end,
               p.created_at desc)
    from public.profiles p join auth.users u on u.id = p.id
    where p_status is null or p.status = p_status), '[]'::jsonb);
end $$;

create or replace function public.admin_set_status(p_user uuid, p_status text)
returns text
language plpgsql security definer set search_path = public as $$
declare r public.profiles; v_welcome numeric;
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  if p_status not in ('approved','suspended','pending') then raise exception 'invalid_status'; end if;
  if p_user = auth.uid() and p_status <> 'approved' then raise exception 'cannot_change_self'; end if;

  update public.profiles set status = p_status where id = p_user returning * into r;
  if not found then raise exception 'profile_missing'; end if;

  if p_status = 'approved' and not r.welcome_given then
    select welcome_hours into v_welcome from public.app_settings where id = 1;
    update public.profiles set balance = balance + v_welcome, welcome_given = true where id = p_user;
    insert into public.ledger (user_id, delta, reason) values (p_user, v_welcome, 'welcome');
  end if;
  if p_status = 'suspended' then
    update public.listings set active = false where owner_id = p_user;
  end if;
  return p_status;
end $$;

create or replace function public.admin_adjust_hours(p_user uuid, p_delta numeric, p_memo text)
returns numeric
language plpgsql security definer set search_path = public as $$
declare v_bal numeric;
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  if p_delta = 0 or abs(p_delta) > 50 then raise exception 'delta_invalid'; end if;
  if char_length(trim(coalesce(p_memo,''))) < 3 then raise exception 'reason_required'; end if;
  select balance into v_bal from public.profiles where id = p_user for update;
  if not found then raise exception 'profile_missing'; end if;
  if v_bal + p_delta < 0 then raise exception 'insufficient_balance'; end if;
  update public.profiles set balance = balance + p_delta where id = p_user;
  insert into public.ledger (user_id, delta, reason, memo) values (p_user, p_delta, 'admin_adjust', left(trim(p_memo), 200));
  return v_bal + p_delta;
end $$;

-- Settle a dispute: 'pay_provider' (service happened) or 'refund_receiver'.
create or replace function public.admin_resolve_dispute(p_exchange uuid, p_outcome text)
returns text
language plpgsql security definer set search_path = public as $$
declare e public.exchanges;
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  select * into e from public.exchanges where id = p_exchange for update;
  if not found then raise exception 'exchange_not_found'; end if;
  if e.status <> 'disputed' then raise exception 'invalid_state'; end if;

  if p_outcome = 'pay_provider' then
    update public.profiles set balance = balance + e.hours, exchanges_done = exchanges_done + 1 where id = e.provider_id;
    update public.profiles set exchanges_done = exchanges_done + 1 where id = e.receiver_id;
    insert into public.ledger (user_id, delta, reason, exchange_id, memo)
    values (e.provider_id, e.hours, 'earned', e.id, e.listing_title);
    update public.exchanges set status = 'completed', closed_at = now() where id = e.id;
    return 'completed';
  elsif p_outcome = 'refund_receiver' then
    update public.profiles set balance = balance + e.hours where id = e.receiver_id;
    insert into public.ledger (user_id, delta, reason, exchange_id, memo)
    values (e.receiver_id, e.hours, 'escrow_refund', e.id, e.listing_title);
    update public.exchanges set status = 'refunded', closed_at = now() where id = e.id;
    return 'refunded';
  end if;
  raise exception 'invalid_outcome';
end $$;

create or replace function public.admin_list_disputes()
returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', e.id, 'listing_title', e.listing_title, 'hours', e.hours,
      'dispute_reason', e.dispute_reason, 'created_at', e.created_at,
      'provider', jsonb_build_object('id', pv.id, 'full_name', pv.full_name, 'phone', pv.phone),
      'receiver', jsonb_build_object('id', rc.id, 'full_name', rc.full_name, 'phone', rc.phone),
      'disputed_by', case when e.disputed_by = e.provider_id then 'provider' else 'receiver' end)
      order by e.created_at)
    from public.exchanges e
    join public.profiles pv on pv.id = e.provider_id
    join public.profiles rc on rc.id = e.receiver_id
    where e.status = 'disputed'), '[]'::jsonb);
end $$;

create or replace function public.admin_list_reports()
returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', r.id, 'reason', r.reason, 'created_at', r.created_at,
      'reporter', rp.full_name,
      'listing_id', r.listing_id, 'listing_title', l.title,
      'target_user', r.target_user, 'target_name', tp.full_name)
      order by r.created_at desc)
    from public.reports r
    join public.profiles rp on rp.id = r.reporter_id
    left join public.listings l on l.id = r.listing_id
    left join public.profiles tp on tp.id = r.target_user
    where not r.resolved), '[]'::jsonb);
end $$;

create or replace function public.admin_close_report(p_report bigint, p_hide_listing boolean default false)
returns text
language plpgsql security definer set search_path = public as $$
declare v_listing uuid;
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  update public.reports set resolved = true where id = p_report returning listing_id into v_listing;
  if not found then raise exception 'report_not_found'; end if;
  if p_hide_listing and v_listing is not null then
    update public.listings set active = false where id = v_listing;
  end if;
  return 'ok';
end $$;

create or replace function public.admin_stats()
returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  return jsonb_build_object(
    'members_approved', (select count(*) from public.profiles where status = 'approved'),
    'members_pending',  (select count(*) from public.profiles where status = 'pending'),
    'listings_active',  (select count(*) from public.listings where active),
    'exchanges_completed', (select count(*) from public.exchanges where status = 'completed'),
    'hours_exchanged',  (select coalesce(sum(hours),0) from public.exchanges where status = 'completed'),
    'exchanges_open',   (select count(*) from public.exchanges where status in ('proposed','accepted')),
    'disputes_open',    (select count(*) from public.exchanges where status = 'disputed'),
    'reports_open',     (select count(*) from public.reports where not resolved));
end $$;

-- ---------------------------------------------------------------------
-- 7) Function permissions: signed-in users only
-- ---------------------------------------------------------------------
do $$
declare f text;
begin
  foreach f in array array[
    'is_admin()', 'is_approved()', 'get_my_profile()',
    'save_profile(text,text,text,text,text[],text,boolean)',
    'request_exchange(uuid,text)', 'respond_exchange(uuid,boolean)',
    'complete_exchange(uuid)', 'cancel_exchange(uuid)', 'dispute_exchange(uuid,text)',
    'get_exchange_contact(uuid)', 'leave_review(uuid,int,text)', 'report_content(uuid,uuid,text)',
    'admin_list_members(text)', 'admin_set_status(uuid,text)', 'admin_adjust_hours(uuid,numeric,text)',
    'admin_resolve_dispute(uuid,text)', 'admin_list_disputes()', 'admin_list_reports()',
    'admin_close_report(bigint,boolean)', 'admin_stats()']
  loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
  execute 'revoke all on function public.handle_new_user() from public, anon, authenticated';
  execute 'revoke all on function public.listings_guard() from public, anon, authenticated';
end $$;

-- ---------------------------------------------------------------------
-- 8) Make someone a coordinator (admin). Run from the SQL Editor only.
--    The person must have signed in to the app once first (WhatsApp or email).
--    لازم الشخص يكون سجّل دخول على التطبيق مرة الأول.
-- ---------------------------------------------------------------------
drop function if exists public.bootstrap_admin(text);
create or replace function public.bootstrap_admin(p_login text) returns text
language plpgsql set search_path = public as $$
declare v_id uuid; v_welcome numeric; v_digits text;
begin
  -- p_login = the email OR the WhatsApp number the person signed in with
  v_digits := regexp_replace(coalesce(p_login, ''), '\D', '', 'g');
  if v_digits ~ '^0[0-9]{10}$' then v_digits := '20' || substr(v_digits, 2); end if;   -- 010… → 2010…
  if v_digits ~ '^00' then v_digits := substr(v_digits, 3); end if;
  select id into v_id from auth.users
   where (position('@' in p_login) > 0 and lower(email) = lower(trim(p_login)))
      or (position('@' in p_login) = 0 and v_digits <> '' and regexp_replace(coalesce(phone, ''), '\D', '', 'g') = v_digits)
   limit 1;
  if v_id is null then
    raise exception 'No account for %. Sign in to the app once with it, then run this again.', p_login;
  end if;
  update public.profiles set
    is_admin        = true,
    status          = 'approved',
    full_name       = case when full_name = '' then 'Coordinator' else full_name end,
    phone           = case when phone = '' then '+' || v_digits else phone end,
    agreed_rules_at = coalesce(agreed_rules_at, now())
  where id = v_id;
  if not (select welcome_given from public.profiles where id = v_id) then
    select welcome_hours into v_welcome from public.app_settings where id = 1;
    update public.profiles set balance = balance + v_welcome, welcome_given = true where id = v_id;
    insert into public.ledger (user_id, delta, reason) values (v_id, v_welcome, 'welcome');
  end if;
  return 'OK: ' || p_login || ' is now a coordinator';
end $$;
revoke all on function public.bootstrap_admin(text) from public, anon, authenticated;

-- =====================================================================
-- AFTER RUNNING THIS FILE / بعد تشغيل الملف ده:
-- 1) Open your app and sign in once (WhatsApp or email).
--    افتح التطبيق وسجّل دخول مرة (بالواتساب أو الإيميل).
-- 2) Back here in SQL Editor, run ONE of these with YOUR number or email:
--    ارجع هنا وشغّل سطر واحد من دول برقمك أو إيميلك:
--
--      select public.bootstrap_admin('01012345678');
--      select public.bootstrap_admin('you@example.com');
--
-- 3) Refresh the app: you are now the coordinator, with the welcome hours.
--    حدّث التطبيق: بقيت المنسّق ومعاك الساعات الهدية.
-- =====================================================================
