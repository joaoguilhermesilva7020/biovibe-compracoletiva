-- Administrative participation editing with validation and audit history.
create or replace function public.admin_update_participation(
  p_participation_id uuid,
  p_items jsonb,
  p_notes text default null
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_admin_id uuid := auth.uid();
  v_participation public.participations%rowtype;
  v_previous jsonb;
  v_new jsonb;
  v_total numeric(12,2);
  v_count integer;
  v_distinct integer;
begin
  if v_admin_id is null or not public.is_admin() then
    raise exception 'Administrator permission required' using errcode = '42501';
  end if;

  if p_items is null or jsonb_typeof(p_items) <> 'array'
     or jsonb_array_length(p_items) = 0
     or jsonb_array_length(p_items) > 100 then
    raise exception 'Selection must contain between 1 and 100 items' using errcode = '22023';
  end if;

  select * into v_participation
  from public.participations
  where id = p_participation_id
  for update;

  if not found then
    raise exception 'Participation not found' using errcode = 'P0002';
  end if;

  if v_participation.status = 'canceled' then
    raise exception 'Canceled participation cannot be edited' using errcode = '55000';
  end if;

  if exists (
    select 1 from public.payments
    where participation_id = p_participation_id
      and status in ('confirmed', 'refunded')
  ) then
    raise exception 'Confirmed or refunded participation cannot be edited' using errcode = '55000';
  end if;

  select count(*), count(distinct x.group_item_id)
    into v_count, v_distinct
  from jsonb_to_recordset(p_items) as x(group_item_id uuid, quantity integer);

  if v_count = 0 or v_count <> v_distinct or exists (
    select 1 from jsonb_to_recordset(p_items) as x(group_item_id uuid, quantity integer)
    where x.group_item_id is null or x.quantity is null or x.quantity < 1 or x.quantity > 1000
  ) then
    raise exception 'Invalid or duplicate items; quantities must be between 1 and 1000' using errcode = '22023';
  end if;

  if exists (
    select 1
    from jsonb_to_recordset(p_items) as x(group_item_id uuid, quantity integer)
    left join public.group_items gi
      on gi.id = x.group_item_id and gi.group_id = v_participation.group_id
    where gi.id is null
  ) then
    raise exception 'Every selected item must belong to this participation group' using errcode = '22023';
  end if;

  v_previous := public._participation_selection_snapshot(p_participation_id);

  delete from public.participation_items
  where participation_id = p_participation_id;

  insert into public.participation_items (
    participation_id, group_item_id, product_name_snapshot,
    variant_name_snapshot, unit_price_snapshot, quantity
  )
  select p_participation_id, gi.id, gi.product_name_snapshot,
         gi.variant_name_snapshot, gi.unit_price, x.quantity
  from jsonb_to_recordset(p_items) as x(group_item_id uuid, quantity integer)
  join public.group_items gi on gi.id = x.group_item_id;

  v_new := public._participation_selection_snapshot(p_participation_id);

  select coalesce(sum(pi.unit_price_snapshot * pi.quantity),0)
    into v_total
  from public.participation_items pi
  where pi.participation_id = p_participation_id;

  insert into public.participation_history (
    participation_id, actor_user_id, action, previous_selection, new_selection, notes
  ) values (
    p_participation_id, v_admin_id, 'admin_selection_updated',
    v_previous, v_new, nullif(trim(coalesce(p_notes,'')),'')
  );

  update public.payments
  set amount = v_total,
      status = case when status = 'rejected' then 'pending' else status end,
      updated_at = now()
  where participation_id = p_participation_id;

  return true;
end;
$$;

revoke all on function public.admin_update_participation(uuid, jsonb, text) from public, anon;
grant execute on function public.admin_update_participation(uuid, jsonb, text) to authenticated;

-- Record payment status transitions in the participation audit trail.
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

  insert into public.participation_history (
    participation_id, actor_user_id, action, previous_selection, new_selection, notes
  ) values (
    v_payment.participation_id, v_admin_id, 'payment_status_changed',
    jsonb_build_object('status', v_payment.status, 'amount', v_payment.amount),
    jsonb_build_object('status', p_new_status, 'amount', v_payment.amount),
    nullif(trim(coalesce(p_admin_notes,'')),'')
  );

  return true;
end;
$$;

revoke all on function public.admin_set_payment_status(uuid, text, text) from public, anon;
grant execute on function public.admin_set_payment_status(uuid, text, text) to authenticated;
