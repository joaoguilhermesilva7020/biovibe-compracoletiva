-- Biovibe Compra Coletiva
-- Initial schema: catalog, groups, participations, history and admin-managed payments.
-- Apply this migration in the Supabase SQL Editor after reviewing the project configuration.

create extension if not exists pgcrypto;

create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default '',
  phone text unique,
  role text not null default 'participant' check (role in ('participant', 'admin')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name, phone)
  values (
    new.id,
    coalesce(new.raw_user_meta_data ->> 'full_name', ''),
    new.phone
  )
  on conflict (id) do update
    set phone = excluded.phone;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute procedure public.handle_new_user();

create table if not exists public.products (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  slug text not null unique,
  description text not null default '',
  category text,
  image_url text,
  is_active boolean not null default true,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.product_variants (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete restrict,
  name text not null,
  sku text unique,
  quantity_value numeric(12,3),
  quantity_unit text,
  price numeric(12,2) not null check (price >= 0),
  is_active boolean not null default true,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (product_id, name)
);

create table if not exists public.collective_groups (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  code text not null unique,
  slug text not null unique,
  description text not null default '',
  status text not null default 'open'
    check (status in ('open', 'closed', 'processing', 'completed', 'canceled')),
  starts_at timestamptz,
  ends_at timestamptz,
  closed_at timestamptz,
  closed_by uuid references public.profiles(id) on delete set null,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (ends_at is null or starts_at is null or ends_at >= starts_at)
);

-- A group contains selected product variations. The price is snapshotted when
-- the administrator adds the variation to the group, so later catalog changes
-- do not silently change an already published group.
create table if not exists public.group_items (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.collective_groups(id) on delete cascade,
  product_id uuid not null references public.products(id) on delete restrict,
  product_variant_id uuid not null references public.product_variants(id) on delete restrict,
  product_name_snapshot text not null,
  variant_name_snapshot text not null,
  unit_price numeric(12,2) not null check (unit_price >= 0),
  is_available boolean not null default true,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  unique (group_id, product_variant_id)
);

create table if not exists public.participations (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.collective_groups(id) on delete restrict,
  user_id uuid not null references public.profiles(id) on delete restrict,
  status text not null default 'active'
    check (status in ('active', 'canceled')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (group_id, user_id)
);

create table if not exists public.participation_items (
  id uuid primary key default gen_random_uuid(),
  participation_id uuid not null references public.participations(id) on delete cascade,
  group_item_id uuid not null references public.group_items(id) on delete restrict,
  product_name_snapshot text not null,
  variant_name_snapshot text not null,
  unit_price_snapshot numeric(12,2) not null check (unit_price_snapshot >= 0),
  quantity integer not null check (quantity > 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (participation_id, group_item_id)
);

create table if not exists public.participation_history (
  id uuid primary key default gen_random_uuid(),
  participation_id uuid not null references public.participations(id) on delete cascade,
  actor_user_id uuid references public.profiles(id) on delete set null,
  action text not null,
  previous_selection jsonb not null default '{}'::jsonb,
  new_selection jsonb not null default '{}'::jsonb,
  notes text,
  created_at timestamptz not null default now()
);

create table if not exists public.payments (
  id uuid primary key default gen_random_uuid(),
  participation_id uuid not null references public.participations(id) on delete restrict,
  status text not null default 'pending'
    check (status in ('pending', 'awaiting_instructions', 'under_review', 'confirmed', 'rejected', 'refunded')),
  amount numeric(12,2) not null check (amount >= 0),
  payment_method text,
  reference text,
  paid_at timestamptz,
  confirmed_at timestamptz,
  confirmed_by uuid references public.profiles(id) on delete set null,
  admin_notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_product_variants_product on public.product_variants(product_id);
create index if not exists idx_groups_status_end on public.collective_groups(status, ends_at);
create index if not exists idx_group_items_group on public.group_items(group_id);
create index if not exists idx_participations_user on public.participations(user_id, created_at desc);
create index if not exists idx_participations_group on public.participations(group_id);
create index if not exists idx_participation_items_participation on public.participation_items(participation_id);
create index if not exists idx_participation_history_participation on public.participation_history(participation_id, created_at desc);
create index if not exists idx_payments_participation on public.payments(participation_id);

drop trigger if exists profiles_set_updated_at on public.profiles;
create trigger profiles_set_updated_at before update on public.profiles
for each row execute procedure public.set_updated_at();

drop trigger if exists products_set_updated_at on public.products;
create trigger products_set_updated_at before update on public.products
for each row execute procedure public.set_updated_at();

drop trigger if exists product_variants_set_updated_at on public.product_variants;
create trigger product_variants_set_updated_at before update on public.product_variants
for each row execute procedure public.set_updated_at();

drop trigger if exists groups_set_updated_at on public.collective_groups;
create trigger groups_set_updated_at before update on public.collective_groups
for each row execute procedure public.set_updated_at();

drop trigger if exists participations_set_updated_at on public.participations;
create trigger participations_set_updated_at before update on public.participations
for each row execute procedure public.set_updated_at();

drop trigger if exists participation_items_set_updated_at on public.participation_items;
create trigger participation_items_set_updated_at before update on public.participation_items
for each row execute procedure public.set_updated_at();

drop trigger if exists payments_set_updated_at on public.payments;
create trigger payments_set_updated_at before update on public.payments
for each row execute procedure public.set_updated_at();

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.profiles
    where id = (select auth.uid()) and role = 'admin'
  );
$$;

alter table public.profiles enable row level security;
alter table public.products enable row level security;
alter table public.product_variants enable row level security;
alter table public.collective_groups enable row level security;
alter table public.group_items enable row level security;
alter table public.participations enable row level security;
alter table public.participation_items enable row level security;
alter table public.participation_history enable row level security;
alter table public.payments enable row level security;

-- Profiles: users can read and update their own basic contact data.
create policy "profiles_select_own_or_admin" on public.profiles
for select to authenticated
using (id = (select auth.uid()) or (select public.is_admin()));

create policy "profiles_update_own_or_admin" on public.profiles
for update to authenticated
using (id = (select auth.uid()) or (select public.is_admin()))
with check (id = (select auth.uid()) or (select public.is_admin()));

-- Prevent participants from changing their own role through the API.
revoke update on public.profiles from authenticated;
grant update (full_name, phone, updated_at) on public.profiles to authenticated;

-- Public catalog and non-canceled groups are readable; only admins manage them.
create policy "products_read_active" on public.products
for select to anon, authenticated
using (is_active or (select public.is_admin()));
create policy "products_admin_all" on public.products
for all to authenticated
using ((select public.is_admin()))
with check ((select public.is_admin()));

create policy "variants_read_active" on public.product_variants
for select to anon, authenticated
using (is_active or (select public.is_admin()));
create policy "variants_admin_all" on public.product_variants
for all to authenticated
using ((select public.is_admin()))
with check ((select public.is_admin()));

create policy "groups_read_visible" on public.collective_groups
for select to anon, authenticated
using (status <> 'canceled' or (select public.is_admin()));
create policy "groups_admin_all" on public.collective_groups
for all to authenticated
using ((select public.is_admin()))
with check ((select public.is_admin()));

create policy "group_items_read_visible" on public.group_items
for select to anon, authenticated
using (
  exists (
    select 1 from public.collective_groups g
    where g.id = group_id and g.status <> 'canceled'
  )
  or (select public.is_admin())
);
create policy "group_items_admin_all" on public.group_items
for all to authenticated
using ((select public.is_admin()))
with check ((select public.is_admin()));

-- Customer writes to participations, selection items, history and payments will
-- be performed through validated database functions added in the next migration.
create policy "participations_read_own_or_admin" on public.participations
for select to authenticated
using (user_id = (select auth.uid()) or (select public.is_admin()));

create policy "participation_items_read_own_or_admin" on public.participation_items
for select to authenticated
using (
  exists (
    select 1 from public.participations p
    where p.id = participation_id
      and (p.user_id = (select auth.uid()) or (select public.is_admin()))
  )
);

create policy "participation_history_read_own_or_admin" on public.participation_history
for select to authenticated
using (
  exists (
    select 1 from public.participations p
    where p.id = participation_id
      and (p.user_id = (select auth.uid()) or (select public.is_admin()))
  )
);

create policy "payments_read_own_or_admin" on public.payments
for select to authenticated
using (
  exists (
    select 1 from public.participations p
    where p.id = participation_id
      and (p.user_id = (select auth.uid()) or (select public.is_admin()))
  )
);

create policy "participations_admin_all" on public.participations
for all to authenticated
using ((select public.is_admin()))
with check ((select public.is_admin()));
create policy "participation_items_admin_all" on public.participation_items
for all to authenticated
using ((select public.is_admin()))
with check ((select public.is_admin()));
create policy "participation_history_admin_all" on public.participation_history
for all to authenticated
using ((select public.is_admin()))
with check ((select public.is_admin()));
create policy "payments_admin_all" on public.payments
for all to authenticated
using ((select public.is_admin()))
with check ((select public.is_admin()));

-- Explicitly grant only the access required by the browser application.
grant select on public.products, public.product_variants, public.collective_groups, public.group_items to anon, authenticated;
grant select on public.profiles, public.participations, public.participation_items, public.participation_history, public.payments to authenticated;
grant insert, update, delete on public.products, public.product_variants, public.collective_groups, public.group_items to authenticated;
grant insert, update, delete on public.participations, public.participation_items, public.participation_history, public.payments to authenticated;
