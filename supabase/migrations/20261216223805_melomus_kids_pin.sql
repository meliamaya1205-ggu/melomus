-- Base: MELOMUS_KIDS_MIGRACION.sql. Revisar diferencias con las funciones desplegadas antes de aplicar.
begin;
alter table public.kid_devices add column if not exists pin_valid_until timestamptz;
create or replace function verify_kid_pin(
  p_device_id uuid,
  p_device_token_hash text,
  p_pin text
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public, extensions, pg_temp
as $$
declare
  v_device record;
  v_calculated_hash text;
  v_child record;
  v_new_attempts integer;
  v_is_locked boolean;
begin
  select * into v_device
  from kid_devices
  where id = p_device_id and device_token_hash = p_device_token_hash for update;

  if not found then
    return jsonb_build_object('success', false, 'error', 'Dispositivo no reconocido o no autorizado');
  end if;

  if v_device.status <> 'active' then
    return jsonb_build_object('success', false, 'error', 'Este dispositivo no está activo o ha sido revocado');
  end if;

  -- Comprobar si está bloqueado por demasiados intentos
  if v_device.locked_until is not null and v_device.locked_until > now() then
    return jsonb_build_object(
      'success', false,
      'is_locked', true,
      'error', 'Dispositivo bloqueado temporalmente por demasiados intentos fallidos. Intenta más tarde.'
    );
  end if;

  v_calculated_hash := encode(digest(p_pin || ':' || v_device.child_member_id || ':' || v_device.family_id::text, 'sha256'), 'hex');

  if p_pin is null or p_pin !~ '^[0-9]{4}$' or v_device.pin_hash is null or v_calculated_hash is distinct from v_device.pin_hash then
    -- Incrementar contador de intentos fallidos y persistir en la base de datos
    update kid_devices
    set pin_valid_until = null, failed_pin_attempts = failed_pin_attempts + 1,
        locked_until = case when failed_pin_attempts + 1 >= 5 then now() + interval '15 minutes' else null end
    where id = p_device_id
    returning failed_pin_attempts, (locked_until is not null and locked_until > now()) into v_new_attempts, v_is_locked;

    if v_is_locked then
      return jsonb_build_object(
        'success', false,
        'is_locked', true,
        'error', 'Has alcanzado el límite de intentos. Dispositivo bloqueado por 15 minutos.'
      );
    else
      return jsonb_build_object(
        'success', false,
        'is_locked', false,
        'remaining_attempts', greatest(0, 5 - v_new_attempts),
        'error', format('PIN incorrecto. Te quedan %s intentos.', greatest(0, 5 - v_new_attempts))
      );
    end if;
  end if;

  -- Éxito: resetear intentos fallidos y actualizar último acceso
  update kid_devices
  set pin_valid_until = now() + interval '30 minutes', failed_pin_attempts = 0,
      locked_until = null,
      last_active_at = now()
  where id = p_device_id;

  select name, points, avatar_color, avatar_emoji into v_child
  from family_members
  where family_id = v_device.family_id and id = v_device.child_member_id;

  return jsonb_build_object(
    'success', true,
    'child_id', v_device.child_member_id,
    'child_name', v_child.name,
    'points', v_child.points,
    'avatar_color', v_child.avatar_color,
    'avatar_emoji', v_child.avatar_emoji,
    'family_id', v_device.family_id
  );
end;
$$;

-- 4.5 Obtener datos autorizados del panel infantil (Tareas, Hábitos, Puntos, Recompensas, Calendario)
-- Prohibición absoluta de finanzas, registros de pareja o datos privados
create or replace function get_kid_dashboard_data(
  p_device_id uuid,
  p_device_token_hash text
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public, extensions, pg_temp
as $$
declare
  v_device record;
  v_child record;
  v_family_name text;
  v_tasks jsonb;
  v_habits jsonb;
  v_points_history jsonb;
  v_rewards jsonb;
  v_redemptions jsonb;
  v_calendar jsonb;
begin
  -- 1. Validar autenticidad del dispositivo
  select * into v_device
  from kid_devices
  where id = p_device_id and device_token_hash = p_device_token_hash;

  if not found or v_device.status is distinct from 'active' or coalesce(v_device.pin_valid_until, '-infinity') <= now() then
    raise exception 'Dispositivo no autorizado';
  end if;

  -- Actualizar último acceso
  update kid_devices set last_active_at = now() where id = p_device_id;

  -- 2. Perfil infantil
  select id, name, points, avatar_color, avatar_emoji into v_child
  from family_members
  where family_id = v_device.family_id and id = v_device.child_member_id;

  select name into v_family_name
  from families
  where id = v_device.family_id;

  -- 3. Tareas asignadas exclusivamente a este niño o a toda la familia
  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id', t.id,
      'title', t.title,
      'description', t.description,
      'priority', t.priority,
      'status', t.status,
      'points_reward', t.points_reward,
      'due_date', t.due_date,
      'category_key', t.category_key,
      'is_pending_approval', (t.status = 'pending_approval'),
      'is_completed', (t.status = 'completed')
    ) order by 
      case when t.status = 'pending' then 1
           when t.status = 'pending_approval' then 2
           else 3 end,
      t.due_date asc
  ), '[]'::jsonb) into v_tasks
  from tasks t
  where t.family_id = v_device.family_id and coalesce(t.data->>'isPrivate','false') <> 'true'
    and (t.assigned_to = v_device.child_member_id or t.assigned_to in ('both', 'family'));

  -- 4. Hábitos del niño
  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id', h.id,
      'title', h.title,
      'icon', coalesce(h.data->>'icon', '⭐'),
      'color', coalesce(h.data->>'color', '#8b5cf6'),
      'frequency', h.frequency,
      'points', h.points,
      'completed_dates', coalesce(h.completed_dates, '[]'::jsonb),
      'active', h.active
    ) order by h.created_at asc
  ), '[]'::jsonb) into v_habits
  from habits h
  where h.family_id = v_device.family_id and not h.is_private
    and (h.child_id = v_device.child_member_id or h.member_id = v_device.child_member_id);

  -- 5. Historial de puntos (últimos 20)
  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id', ph.id,
      'points', ph.points,
      'reason', ph.reason,
      'date', ph.date
    ) order by ph.created_at desc
  ), '[]'::jsonb) into v_points_history
  from (
    select * from points_history
    where family_id = v_device.family_id
      and child_id = v_device.child_member_id
    order by created_at desc
    limit 20
  ) ph;

  -- 6. Catálogo de recompensas familiares disponibles
  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id', r.id,
      'title', r.title,
      'description', r.description,
      'points_cost', r.points_cost,
      'category', r.category,
      'icon', r.icon
    ) order by r.points_cost asc
  ), '[]'::jsonb) into v_rewards
  from rewards r
  where r.family_id = v_device.family_id
    and r.active = true;

  -- 7. Solicitudes de canje del niño
  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id', rq.id,
      'reward_id', rq.reward_id,
      'reward_title', rq.reward_title,
      'points_cost', rq.points_cost,
      'status', rq.status,
      'requested_at', rq.requested_at
    ) order by rq.requested_at desc
  ), '[]'::jsonb) into v_redemptions
  from (
    select * from kid_redemption_requests
    where family_id = v_device.family_id
      and child_member_id = v_device.child_member_id
    order by requested_at desc
    limit 10
  ) rq;

  -- 8. Calendario infantil (eventos dirigidos al niño o familiares)
  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id', c.id,
      'title', c.title,
      'description', c.description,
      'date', c.date,
      'time', c.time,
      'category', c.category_key,
      'color', coalesce(c.data->>'color', '#3b82f6')
    ) order by c.date asc
  ), '[]'::jsonb) into v_calendar
  from calendar_events c
  where c.family_id = v_device.family_id and coalesce(c.data->>'isPrivate','false') <> 'true'
    and (c.responsible_id = v_device.child_member_id or c.responsible_id in ('family', 'all', 'both'));

  return jsonb_build_object(
    'success', true,
    'child', jsonb_build_object(
      'id', v_child.id,
      'name', v_child.name,
      'points', v_child.points,
      'avatar_color', v_child.avatar_color,
      'avatar_emoji', v_child.avatar_emoji,
      'family_name', coalesce(v_family_name, 'Nuestra Familia')
    ),
    'tasks', v_tasks,
    'habits', v_habits,
    'points_history', v_points_history,
    'rewards', v_rewards,
    'redemptions', v_redemptions,
    'calendar', v_calendar
  );
end;
$$;

-- 4.6 Marcar tarea como «¡Terminé!» (Pasa a estado 'pending_approval')
create or replace function submit_kid_task_completion(
  p_device_id uuid,
  p_device_token_hash text,
  p_task_id text
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public, extensions, pg_temp
as $$
declare
  v_device record;
  v_task record;
begin
  select * into v_device
  from kid_devices
  where id = p_device_id and device_token_hash = p_device_token_hash;

  if not found or v_device.status is distinct from 'active' or coalesce(v_device.pin_valid_until, '-infinity') <= now() then
    raise exception 'Dispositivo no autorizado';
  end if;

  update tasks
  set status = 'pending_approval',
      completed_by = v_device.child_member_id,
      updated_at = now()
  where id = p_task_id
    and family_id = v_device.family_id
    and (assigned_to = v_device.child_member_id or assigned_to in ('both', 'family'))
    and status in ('pending', 'in_progress')
  returning * into v_task;

  if not found then
    raise exception 'Tarea no encontrada o ya se encuentra en revisión';
  end if;

  return jsonb_build_object(
    'success', true,
    'task_id', p_task_id,
    'status', 'pending_approval',
    'message', '¡Misión enviada! Esperando aprobación de mamá o papá.'
  );
end;
$$;

-- 4.7 Marcar o desmarcar hábito del día
create or replace function toggle_kid_habit_day(
  p_device_id uuid,
  p_device_token_hash text,
  p_habit_id text,
  p_date text
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public, extensions, pg_temp
as $$
declare
  v_device record;
  v_habit record;
  v_dates jsonb;
  v_new_dates jsonb;
  v_was_completed boolean;
begin
  select * into v_device
  from kid_devices
  where id = p_device_id and device_token_hash = p_device_token_hash;

  if not found or v_device.status is distinct from 'active' or coalesce(v_device.pin_valid_until, '-infinity') <= now() then
    raise exception 'Dispositivo no autorizado';
  end if;

  select * into v_habit
  from habits
  where id = p_habit_id and not is_private
    and family_id = v_device.family_id
    and (child_id = v_device.child_member_id or member_id = v_device.child_member_id);

  if not found then
    raise exception 'Hábito no encontrado';
  end if;

  v_dates := coalesce(v_habit.completed_dates, '[]'::jsonb);
  v_was_completed := (v_dates ? p_date);

  if v_was_completed then
    select coalesce(jsonb_agg(elem), '[]'::jsonb) into v_new_dates
    from jsonb_array_elements_text(v_dates) elem
    where elem <> p_date;
  else
    v_new_dates := v_dates || jsonb_build_array(p_date);
  end if;

  update habits
  set completed_dates = coalesce(v_new_dates, '[]'::jsonb),
      updated_at = now()
  where id = p_habit_id;

  return jsonb_build_object(
    'success', true,
    'habit_id', p_habit_id,
    'is_completed', not v_was_completed
  );
end;
$$;

-- 4.8 Solicitar canje de recompensa
create or replace function request_kid_reward_redemption(
  p_device_id uuid,
  p_device_token_hash text,
  p_reward_id text
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public, extensions, pg_temp
as $$
declare
  v_device record;
  v_reward record;
  v_current_points integer;
  v_req_id text;
begin
  select * into v_device
  from kid_devices
  where id = p_device_id and device_token_hash = p_device_token_hash;

  if not found or v_device.status is distinct from 'active' or coalesce(v_device.pin_valid_until, '-infinity') <= now() then
    raise exception 'Dispositivo no autorizado';
  end if;

  select * into v_reward
  from rewards
  where id = p_reward_id and family_id = v_device.family_id and active = true;

  if not found then
    raise exception 'Premio no disponible';
  end if;

  select points into v_current_points
  from family_members
  where family_id = v_device.family_id and id = v_device.child_member_id;

  if coalesce(v_current_points, 0) < v_reward.points_cost then
    raise exception 'Aún no tienes suficientes estrellitas para este premio';
  end if;

  v_req_id := 'kr-' || extract(epoch from now())::bigint || '-' || substr(md5(random()::text), 1, 6);

  insert into kid_redemption_requests (
    id,
    family_id,
    child_member_id,
    reward_id,
    reward_title,
    points_cost,
    status
  ) values (
    v_req_id,
    v_device.family_id,
    v_device.child_member_id,
    v_reward.id,
    v_reward.title,
    v_reward.points_cost,
    'pending'
  );

  return jsonb_build_object(
    'success', true,
    'request_id', v_req_id,
    'reward_title', v_reward.title,
    'points_cost', v_reward.points_cost,
    'message', '¡Solicitud enviada! Mamá o papá la revisarán pronto.'
  );
end;
$$;
commit;
