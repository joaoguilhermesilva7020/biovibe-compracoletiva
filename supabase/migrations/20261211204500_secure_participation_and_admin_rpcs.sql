-- Biovibe Compra Coletiva
-- Secure RPC operations for participant selections and administrative transitions.
-- All functions are SECURITY DEFINER with a fixed empty search_path and explicit grants.

create unique index if not exists idx_payments_one_per_participation
  on public.payments(participation_id);

-- Build a stable JSON snapshot of a participation's current selection.
create or replace function public._participation_selection_snapshot(p_participation_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'group_item_id', pi.group_item_id,
        'product_name', pi.product_name_snapshot,
        'variant_name', pi.variant_name_snapshot,
        'unit_price', pi.unit_price_snapshot,
        'quantity', pi.quantity,
        'line_total', pi.unit_price_snapshot * pi.quantity
      )
      order by pi.created_at, pi.id
    ),
    '[]'::jsonb
  )
  from public.participation_items pi
  where pi.participation_id = p_participation_id;
$$;

revoke all on function public._participation_selection_snapshot(uuid) from public, anon, authenticated;

-- Create or replace the authenticated customer's selection for an open group.
-- p_items format: [{"group_item_id":"<uuid>","quantity":2}, ...]
create or replace function public.save_my_participation(
  p_group_id uuid,
  p_items jsonb
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_group public.collective_groups%rowtype;
  v_participation_id uuid;
  v_previous jsonb := '[]'::jsonb;
  v_new jsonb := '[]'::jsonb;
  v_total numeric(12,2) := 0;
  v_item_count integer;
  v_distinct_count integer;
  v_item record;
  v_action text;
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  if p_items is null or jsonb_typeof(p_items) <> 'array'
     or jsonb_array_length(p_items) = 0
     or jsonb_array_length(p_items) > 100 then
    raise exception 'Selection must contain between 1 and 100 items' using errcode = '22023';
  end if;

  select * into v_group
  from public.collective_groups
  where id = p_group_id
  for update;

  if not found then
    raise exception 'Group not found' using errcode = 'P0002';
  end if;

  if v_group.status <> 'open'
     or (v_group.ends_at is not null and v_group.ends_at <= now()) then
    raise exception 'This group is not open for changes' using errcode = '55000';
  end if;

  select count(*), count(distinct x.group_item_id)
    into v_item_count, v_distinct_count
  from jsonb_to_recordset(p_items) as x(group_item_id uuid, quantity integer);

  if v_item_count = 0 or v_item_count <> v_distinct_count then
    raise exception 'Selection contains invalid or duplicate items' using errcode = '22023';
  end if;

  if exists (
    select 1
    from jsonb_to_recordset(p_items) as x(group_item_id uuid, quantity integer)
    where x.group_item_id is null or x.quantity is null or x.quantity < 1 or x.quantity > 1000
  ) then
    raise exception 'Each quantity must be an integer between 1 and 1000' using errcode = '22023';
  end if;

  if exists (
    select 1
    from jsonb_to_recordset(p_items) as x(group_item_id uuid, quantity integer)
    left join public.group_items gi
      on gi.id = x.group_item_id
     and gi.group_id = p_group_id
     and gi.is_available
    left join public.products pr
      on pr.id = gi.product_id and pr.is_active
    left join public.product_variants pv
      on pv.id = gi.product_variant_id and pv.is_active
    where gi.id is null or pr.id is null or pv.id is null
  ) then
    raise exception 'One or more selected items are unavailable in this group' using errcode = '22023';
  end if;

  insert into public.participations (group_id, user_id, status)
  values (p_group_id, v_user_id, 'active')
  on conflict (group_id, user_id)
  do update set status = 'active', updated_at = now()
  returning id into v_participation_id;

  perform 1
  from public.participations
  where id = v_participation_id and user_id = v_user_id
  for update;

  if exists (
    select 1 from public.payments
    where participation_id = v_participation_id
      and status in ('confirmed', 'refunded')
  ) then
    raise exception 'A paid or refunded participation cannot be changed' using errcode = '55000';
  end if;

  v_previous := public._participation_selection_snapshot(v_participation_id);
  v_action := case when v_previous = '[]'::jsonb then 'created' else 'selection_updated' end;

  delete from public.participation_items
  where participation_id = v_participation_id;

  insert into public.participation_items (
    participation_id, group_item_id, product_name_snapshot,
    variant_name_snapshot, unit_price_snapshot, quantity
  )
  select
    v_participation_id,
    gi.id,
    gi.product_name_snapshot,
    gi.variant_name_snapshot,
    gi.unit_price,
    x.quantity
  from jsonb_to_recordset(p_items) as x(group_item_id uuid, quantity integer)
  join public.group_items gi
    on gi.id = x.group_item_id and gi.group_id = p_group_id;

  select coalesce(sum(pi.unit_price_snapshot * pi.quantity), 0)
    into v_total
  from public.participation_items pi
  where pi.participation_id = v_participation_id;

  v_new := public._participation_selection_snapshot(v_participation_id);

  insert into public.participation_history (
    participation_id, actor_user_id, action, previous_selection, new_selection
  ) values (
    v_participation_id, v_user_id, v_action, v_previous, v_new
  );

  insert into public.payments (participation_id, status, amount)
  values (v_participation_id, 'pending', v_total)
  on conflict (participation_id)
  do update set
    amount = excluded.amount,
    status = case when public.payments.status = 'rejected' then 'pending'
                  else public.payments.status end,
    updated_at = now();

  return v_participation_id;
end;
$$;

-- Cancel the authenticated customer's own participation while the group is open.
create or replace function public.cancel_my_participation(p_participation_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_participation public.participations%rowtype;
  v_group public.collective_groups%rowtype;
  v_previous jsonb;
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  select * into v_participation
  from public.participations
  where id = p_participation_id and user_id = v_user_id
  for update;

  if not found then
    raise exception 'Participation not found' using errcode = 'P0002';
  end if;

  select * into v_group
  from public.collective_groups
  where id = v_participation.group_id
  for update;

  if v_participation.status <> 'active'
     or v_group.status <> 'open'
     or (v_group.ends_at is not null and v_group.ends_at <= now()) then
    raise exception 'This participation can no longer be canceled' using errcode = '55000';
  end if;

  if exists (
    select 1 from public.payments
    where participation_id = p_participation_id
      and status in ('confirmed', 'refunded')
  ) then
    raise exception 'A paid or refunded participation cannot be canceled here' using errcode = '55000';
  end if;

  v_previous := public._participation_selection_snapshot(p_participation_id);

  update public.participations
  set status = 'canceled', updated_at = now()
  where id = p_participation_id;

  insert into public.participation_history (
    participation_id, actor_user_id, action, previous_selection, new_selection
  ) values (
    p_participation_id, v_user_id, 'canceled', v_previous, '[]'::jsonb
  );

  return true;
end;
$$;

-- Admin-only group lifecycle. No reopening or skipping lifecycle stages.
create or replace function public.admin_transition_group(
  p_group_id uuid,
  p_new_status text
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_group public.collective_groups%rowtype;
  v_admin_id uuid := auth.uid();
  v_allowed boolean := false;
begin
  if v_admin_id is null or not public.is_admin() then
    raise exception 'Administrator permission required' using errcode = '42501';
  end if;

  if p_new_status not in ('closed', 'processing', 'completed', 'canceled') then
    raise exception 'Invalid target group status' using errcode = '22023';
  end if;

  select * into v_group
  from public.collective_groups
  where id = p_group_id
  for update;

  if not found then
    raise exception 'Group not found' using errcode = 'P0002';
  end if;

  v_allowed :=
    (v_group.status = 'open' and p_new_status in ('closed', 'canceled'))
    or (v_group.status = 'closed' and p_new_status in ('processing', 'canceled'))
    or (v_group.status = 'processing' and p_new_status = 'completed');

  if not v_allowed then
    raise exception 'Invalid group status transition: % -> %', v_group.status, p_new_status
      using errcode = '55000';
  end if;

  update public.collective_groups
  set status = p_new_status,
      closed_at = case when p_new_status = 'closed' then now() else closed_at end,
      closed_by = case when p_new_status = 'closed' then v_admin_id else closed_by end,
      updated_at = now()
  where id = p_group_id;

  return true;
end;
$$;

-- Admin-only payment status changes with a constrained transition graph.
create or replace function public.admin_set_payment_status(
  p_payment_id uuid,
  p_new_status text,
  p_admin_notes text default null
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_payment public.payments%rowtype;
  v_admin_id uuid := auth.uid();
  v_allowed boolean := false;
begin
  if v_admin_id is null or not public.is_admin() then
    raise exception 'Administrator permission required' using errcode = '42501';
  end if;

  if p_new_status not in ('awaiting_instructions', 'under_review', 'confirmed', 'rejected', 'refunded') then
    raise exception 'Invalid payment status' using errcode = '22023';
  end if;

  select * into v_payment
  from public.payments
  where id = p_payment_id
  for update;

  if not found then
    raise exception 'Payment not found' using errcode = 'P0002';
  end if;

  v_allowed :=
    (v_payment.status = 'pending' and p_new_status in ('awaiting_instructions', 'under_review', 'confirmed', 'rejected'))
    or (v_payment.status = 'awaiting_instructions' and p_new_status in ('under_review', 'confirmed', 'rejected'))
    or (v_payment.status = 'under_review' and p_new_status in ('confirmed', 'rejected'))
    or (v_payment.status = 'rejected' and p_new_status = 'under_review')
    or (v_payment.status = 'confirmed' and p_new_status = 'refunded');

  if not v_allowed then
    raise exception 'Invalid payment status transition: % -> %', v_payment.status, p_new_status
      using errcode = '55000';
  end if;

  update public.payments
  set status = p_new_status,
      paid_at = case when p_new_status in ('under_review', 'confirmed') then coalesce(paid_at, now())
                     when p_new_status = 'refunded' then paid_at
                     else paid_at end,
      confirmed_at = case when p_new_status = 'confirmed' then now()
                          when p_new_status = 'refunded' then confirmed_at
                          else null end,
      confirmed_by = case when p_new_status = 'confirmed' then v_admin_id
                          when p_new_status = 'refunded' then confirmed_by
                          else null end,
      admin_notes = coalesce(p_admin_notes, admin_notes),
      updated_at = now()
  where id = p_payment_id;

  return true;
end;
$$;

-- SECURITY DEFINER functions are not executable by PUBLIC by default in a safe
-- API design: explicitly revoke and grant only the intended roles.
revoke all on function public.save_my_participation(uuid, jsonb) from public, anon;
revoke all on function public.cancel_my_participation(uuid) from public, anon;
revoke all on function public.admin_transition_group(uuid, text) from public, anon;
revoke all on function public.admin_set_payment_status(uuid, text, text) from public, anon;

grant execute on function public.save_my_participation(uuid, jsonb) to authenticated;
grant execute on function public.cancel_my_participation(uuid) to authenticated;
grant execute on function public.admin_transition_group(uuid, text) to authenticated;
grant execute on function public.admin_set_payment_status(uuid, text, text) to authenticated;

comment on function public.save_my_participation(uuid, jsonb) is
  'Creates or updates the caller participation in an open group; validates items, snapshots prices, records history and synchronizes the pending payment.';
comment on function public.cancel_my_participation(uuid) is
  'Cancels only the caller participation while its group is open and no payment is confirmed.';
comment on function public.admin_transition_group(uuid, text) is
  'Admin-only group lifecycle transition with validated state changes.';
comment on function public.admin_set_payment_status(uuid, text, text) is
  'Admin-only payment status transition with audit metadata.';
