-- Cultivo Control · Migración 0001 · Esquema central
-- Requiere PostgreSQL 15+ (Supabase). Todas las marcas de tiempo son timestamptz (UTC).

-- ───────────── Tipos enumerados ─────────────
create type member_role      as enum ('admin', 'editor', 'viewer');
create type plant_environment as enum ('indoor', 'outdoor');
create type event_kind       as enum ('water', 'product', 'photo', 'observation', 'custom');
create type event_status     as enum ('pending', 'done', 'rescheduled', 'overdue');
create type health_state     as enum ('green', 'yellow', 'orange', 'red', 'gray');
create type finding_kind     as enum ('observation', 'hypothesis');
create type alert_severity   as enum ('info', 'low', 'medium', 'high', 'critical');
create type alert_type       as enum (
  'daily_activities', 'pending_followup', 'weekly_photo', 'ai_anomaly', 'overdue',
  'weather', 'member_change', 'new_analysis', 'custom');
create type guide_status     as enum ('uploaded', 'processing', 'needs_review', 'confirmed', 'failed');
create type photo_task_status as enum ('pending', 'postponed', 'done');
create type message_role     as enum ('user', 'assistant');

-- ───────────── Utilidades ─────────────
create function set_updated_at() returns trigger language plpgsql as $$
begin new.updated_at = now(); return new; end $$;

-- ───────────── Perfiles y configuración ─────────────
create table profiles (
  id           uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default '',
  email        text,
  avatar_path  text,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);

create table user_settings (
  user_id          uuid primary key references profiles(id) on delete cascade,
  language         text not null default 'es' check (language in ('es','en')),
  theme            text not null default 'dark' check (theme in ('dark','light','system')),
  timezone         text not null default 'America/Argentina/Buenos_Aires',
  units            text not null default 'metric' check (units in ('metric','imperial')),
  location_mode    text not null default 'manual' check (location_mode in ('manual','gps')),
  default_weather_location_id uuid,
  privacy          jsonb not null default '{}'::jsonb,
  updated_at       timestamptz not null default now()
);

create table notification_preferences (
  user_id            uuid primary key references profiles(id) on delete cascade,
  daily_time         time not null default '08:00',
  followup_enabled   boolean not null default true,
  followup_time      time not null default '20:00',
  weekly_photo       boolean not null default true,
  ai_alerts          boolean not null default true,
  weather_alerts     boolean not null default true,
  overdue_alerts     boolean not null default true,
  member_changes     boolean not null default true,
  updated_at         timestamptz not null default now()
);

create table device_tokens (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references profiles(id) on delete cascade,
  token      text not null,
  platform   text not null check (platform in ('android','ios')),
  device_name text,
  last_seen_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  unique (token)
);
create index device_tokens_user_idx on device_tokens(user_id);

-- ───────────── Espacios de trabajo (compartir) ─────────────
create table workspaces (
  id         uuid primary key default gen_random_uuid(),
  name       text not null check (length(trim(name)) > 0),
  owner_id   uuid not null references profiles(id),
  timezone   text not null default 'America/Argentina/Buenos_Aires',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table workspace_members (
  workspace_id uuid not null references workspaces(id) on delete cascade,
  user_id      uuid not null references profiles(id) on delete cascade,
  role         member_role not null default 'viewer',
  invited_by   uuid references profiles(id) on delete set null,
  created_at   timestamptz not null default now(),
  primary key (workspace_id, user_id)
);
create index workspace_members_user_idx on workspace_members(user_id);

create table workspace_invites (
  id           uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references workspaces(id) on delete cascade,
  email        text,
  role         member_role not null default 'viewer',
  token_hash   text not null unique,
  created_by   uuid not null references profiles(id) on delete cascade,
  expires_at   timestamptz not null default now() + interval '7 days',
  accepted_by  uuid references profiles(id) on delete set null,
  accepted_at  timestamptz,
  created_at   timestamptz not null default now()
);

-- ───────────── Clima ─────────────
create table weather_locations (
  id           uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references workspaces(id) on delete cascade,
  name         text not null,
  city         text,
  region       text,
  country      text,
  latitude     double precision not null check (latitude between -90 and 90),
  longitude    double precision not null check (longitude between -180 and 180),
  timezone     text not null default 'UTC',
  is_default   boolean not null default false,
  created_at   timestamptz not null default now(),
  deleted_at   timestamptz
);
create index weather_locations_ws_idx on weather_locations(workspace_id);
create unique index weather_locations_one_default
  on weather_locations(workspace_id) where is_default and deleted_at is null;

create table weather_records (
  id            uuid primary key default gen_random_uuid(),
  location_id   uuid not null references weather_locations(id) on delete cascade,
  observed_at   timestamptz not null,
  source        text not null default 'open-meteo',
  fetched_at    timestamptz not null default now(),
  temperature_c numeric(5,2), temp_min_c numeric(5,2), temp_max_c numeric(5,2),
  feels_like_c  numeric(5,2),
  humidity_pct  numeric(5,2) check (humidity_pct between 0 and 100),
  precip_prob_pct numeric(5,2) check (precip_prob_pct between 0 and 100),
  precip_mm     numeric(7,2) check (precip_mm >= 0),
  wind_kmh      numeric(6,2), wind_dir_deg numeric(5,1), gust_kmh numeric(6,2),
  uv_index      numeric(4,1), cloud_pct numeric(5,2),
  sunrise       timestamptz, sunset timestamptz,
  forecast      jsonb,
  unique (location_id, observed_at, source)
);
create index weather_records_loc_time_idx on weather_records(location_id, observed_at desc);

create table weather_alerts (
  id           uuid primary key default gen_random_uuid(),
  location_id  uuid not null references weather_locations(id) on delete cascade,
  kind         text not null check (kind in
    ('frost','extreme_temp','heat_wave','storm','hail','strong_wind','temp_swing','official')),
  severity     alert_severity not null default 'medium',
  message      text not null,
  starts_at    timestamptz,
  ends_at      timestamptz,
  source       text not null default 'derived',
  created_at   timestamptz not null default now()
);
create index weather_alerts_loc_idx on weather_alerts(location_id, created_at desc);

-- ───────────── Plantas ─────────────
create table plants (
  id               uuid primary key default gen_random_uuid(),
  workspace_id     uuid not null references workspaces(id) on delete cascade,
  name             text not null check (length(trim(name)) > 0),
  species          text,
  variety          text,
  description      text,
  germination_date date,
  sprout_date      date not null,
  environment      plant_environment not null default 'indoor',
  place_label      text,
  weather_location_id uuid references weather_locations(id) on delete set null,
  main_photo_id    uuid,
  notes            text,
  created_by       uuid references profiles(id) on delete set null,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  archived_at      timestamptz,
  deleted_at       timestamptz,
  check (germination_date is null or germination_date <= sprout_date)
);
create index plants_ws_idx on plants(workspace_id) where deleted_at is null;

-- Historial de ubicaciones de cada planta
create table plant_locations (
  id          uuid primary key default gen_random_uuid(),
  plant_id    uuid not null references plants(id) on delete cascade,
  weather_location_id uuid references weather_locations(id) on delete set null,
  environment plant_environment not null,
  place_label text,
  valid_from  timestamptz not null default now(),
  valid_to    timestamptz,
  check (valid_to is null or valid_to > valid_from)
);
create index plant_locations_plant_idx on plant_locations(plant_id, valid_from desc);

create table plant_photos (
  id            uuid primary key default gen_random_uuid(),
  plant_id      uuid not null references plants(id) on delete cascade,
  storage_path  text not null,
  taken_at      timestamptz not null default now(),
  original_due_date date,
  age_days      integer,
  week_number   integer,
  weather_snapshot jsonb,
  notes         text,
  uploaded_by   uuid references profiles(id) on delete set null,
  created_at    timestamptz not null default now(),
  deleted_at    timestamptz
);
create index plant_photos_plant_time_idx on plant_photos(plant_id, taken_at desc) where deleted_at is null;
alter table plants add constraint plants_main_photo_fk
  foreign key (main_photo_id) references plant_photos(id) on delete set null;

create table weekly_photo_records (
  id            uuid primary key default gen_random_uuid(),
  plant_id      uuid not null references plants(id) on delete cascade,
  week_number   integer not null check (week_number >= 0),
  original_due_date date not null,
  current_due_date  date not null,
  status        photo_task_status not null default 'pending',
  photo_id      uuid references plant_photos(id) on delete set null,
  postponed_count integer not null default 0,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  unique (plant_id, week_number)
);

-- ───────────── Productos y guías ─────────────
create table fertilizer_products (
  id           uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references workspaces(id) on delete cascade,
  name         text not null check (length(trim(name)) > 0),
  brand        text,
  photo_path   text,
  description  text,
  unit         text not null default 'ml/L',
  instructions text,
  docs         jsonb not null default '[]'::jsonb,
  created_by   uuid references profiles(id) on delete set null,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  deleted_at   timestamptz
);
create index fertilizer_products_ws_idx on fertilizer_products(workspace_id) where deleted_at is null;

create table plant_products (
  plant_id   uuid not null references plants(id) on delete cascade,
  product_id uuid not null references fertilizer_products(id) on delete cascade,
  primary key (plant_id, product_id)
);

create table uploaded_guides (
  id           uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references workspaces(id) on delete cascade,
  plant_id     uuid references plants(id) on delete set null,
  storage_path text not null,
  status       guide_status not null default 'uploaded',
  legend       jsonb not null default '{}'::jsonb,  -- significado de símbolos/colores indicado por el usuario
  uploaded_by  uuid references profiles(id) on delete set null,
  created_at   timestamptz not null default now(),
  deleted_at   timestamptz
);

create table extracted_guide_data (
  id            uuid primary key default gen_random_uuid(),
  guide_id      uuid not null references uploaded_guides(id) on delete cascade,
  rows          jsonb not null,          -- filas extraídas; campos ilegibles = null (nunca inventados)
  unreadable    jsonb not null default '[]'::jsonb,
  model         text,
  confirmed_rows jsonb,                  -- versión editada y confirmada por el usuario
  confirmed_by  uuid references profiles(id) on delete set null,
  confirmed_at  timestamptz,
  created_at    timestamptz not null default now(),
  check (confirmed_by is null or confirmed_at is not null)
);
create index extracted_guide_data_guide_idx on extracted_guide_data(guide_id);

-- ───────────── Calendario y actividades ─────────────
create table schedule_events (
  id             uuid primary key default gen_random_uuid(),
  workspace_id   uuid not null references workspaces(id) on delete cascade,
  plant_id       uuid not null references plants(id) on delete cascade,
  kind           event_kind not null,
  title          text not null,
  product_id     uuid references fertilizer_products(id) on delete set null,
  guide_id       uuid references uploaded_guides(id) on delete set null,
  quantity       numeric(10,3) check (quantity is null or quantity >= 0),
  unit           text,
  week_number    integer,
  original_date  date not null,
  scheduled_date date not null,
  status         event_status not null default 'pending',
  min_interval_days integer check (min_interval_days is null or min_interval_days >= 0),
  not_before     date,
  not_after      date,
  completed_by   uuid references profiles(id) on delete set null,
  completed_at   timestamptz,
  notes          text,
  created_by     uuid references profiles(id) on delete set null,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  deleted_at     timestamptz,
  -- Una actividad solo está "realizada" si alguien la confirmó explícitamente.
  check ((status = 'done') = (completed_at is not null)),
  check (not_before is null or not_after is null or not_before <= not_after)
);
create index schedule_events_day_idx on schedule_events(workspace_id, scheduled_date) where deleted_at is null;
create index schedule_events_plant_idx on schedule_events(plant_id, scheduled_date) where deleted_at is null;
create index schedule_events_status_idx on schedule_events(status, scheduled_date) where deleted_at is null;

create table schedule_conflicts (
  id          uuid primary key default gen_random_uuid(),
  event_id    uuid not null references schedule_events(id) on delete cascade,
  conflict    text not null check (conflict in ('min_interval','not_before','not_after','overlap')),
  detail      text,
  attempted_date date,
  detected_by uuid references profiles(id) on delete set null,
  detected_at timestamptz not null default now(),
  overridden  boolean not null default false
);
create index schedule_conflicts_event_idx on schedule_conflicts(event_id);

create table activity_records (
  id             uuid primary key default gen_random_uuid(),
  workspace_id   uuid not null references workspaces(id) on delete cascade,
  event_id       uuid references schedule_events(id) on delete set null,
  plant_id       uuid not null references plants(id) on delete cascade,
  kind           event_kind not null,
  product_id     uuid references fertilizer_products(id) on delete set null,
  quantity       numeric(10,3) check (quantity is null or quantity >= 0),
  unit           text,
  original_date  date,
  effective_date date not null,
  effective_at   timestamptz not null default now(),
  week_number    integer,
  performed_by   uuid references profiles(id) on delete set null,
  notes          text,
  weather_snapshot jsonb,
  voided_at      timestamptz,
  voided_by      uuid references profiles(id) on delete set null,
  created_at     timestamptz not null default now()
);
create index activity_records_plant_idx on activity_records(plant_id, effective_at desc);
create index activity_records_product_idx on activity_records(product_id, effective_at desc);
create unique index activity_records_one_per_event on activity_records(event_id)
  where event_id is not null and voided_at is null;

-- Registro de cada modificación (quién, cuándo, antes y después)
create table activity_history (
  id          bigint generated always as identity primary key,
  workspace_id uuid not null,
  entity      text not null,
  entity_id   uuid not null,
  action      text not null check (action in ('insert','update','delete')),
  old_data    jsonb,
  new_data    jsonb,
  changed_by  uuid,
  changed_at  timestamptz not null default now()
);
create index activity_history_entity_idx on activity_history(entity, entity_id, changed_at desc);
create index activity_history_ws_idx on activity_history(workspace_id, changed_at desc);

-- ───────────── Inteligencia artificial ─────────────
create table ai_analysis (
  id            uuid primary key default gen_random_uuid(),
  plant_id      uuid not null references plants(id) on delete cascade,
  photo_id      uuid references plant_photos(id) on delete set null,
  state         health_state not null,
  summary       text not null,
  importance    alert_severity not null default 'info',
  uncertainty   text not null check (uncertainty in ('low','medium','high')),
  historical_comparison text,
  info_requested text,
  weather_context jsonb,
  model         text not null,
  trigger       text not null default 'auto' check (trigger in ('auto','manual')),
  requested_by  uuid references profiles(id) on delete set null,
  created_at    timestamptz not null default now()
);
create index ai_analysis_plant_idx on ai_analysis(plant_id, created_at desc);

create table ai_findings (
  id          uuid primary key default gen_random_uuid(),
  analysis_id uuid not null references ai_analysis(id) on delete cascade,
  kind        finding_kind not null,          -- observación visual vs. hipótesis
  category    text not null,
  description text not null,
  confidence  text check (confidence in ('low','medium','high'))
);
create index ai_findings_analysis_idx on ai_findings(analysis_id);

create table ai_conversations (
  id           uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references workspaces(id) on delete cascade,
  user_id      uuid not null references profiles(id) on delete cascade,
  plant_id     uuid references plants(id) on delete set null,
  title        text,
  created_at   timestamptz not null default now()
);
create index ai_conversations_user_idx on ai_conversations(user_id, created_at desc);

create table ai_messages (
  id              uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references ai_conversations(id) on delete cascade,
  role            message_role not null,
  content         text not null,
  model           text,
  created_at      timestamptz not null default now()
);
create index ai_messages_conv_idx on ai_messages(conversation_id, created_at);

-- ───────────── Alertas y notificaciones ─────────────
create table alerts (
  id           uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references workspaces(id) on delete cascade,
  plant_id     uuid references plants(id) on delete cascade,
  type         alert_type not null,
  severity     alert_severity not null default 'info',
  title        text not null,
  body         text,
  ref_table    text,
  ref_id       uuid,
  dedupe_key   text,
  created_at   timestamptz not null default now(),
  resolved_at  timestamptz
);
create index alerts_ws_idx on alerts(workspace_id, created_at desc);
create unique index alerts_dedupe_idx on alerts(workspace_id, dedupe_key) where dedupe_key is not null;

create table notifications (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references profiles(id) on delete cascade,
  alert_id    uuid references alerts(id) on delete cascade,
  title       text not null,
  body        text,
  deep_link   text,
  sent_at     timestamptz,
  read_at     timestamptz,
  archived_at timestamptz,
  created_at  timestamptz not null default now()
);
create index notifications_user_idx on notifications(user_id, created_at desc);

-- ───────────── Auditoría ─────────────
create table audit_logs (
  id           bigint generated always as identity primary key,
  workspace_id uuid,
  user_id      uuid,
  action       text not null,
  entity       text,
  entity_id    uuid,
  detail       jsonb,
  created_at   timestamptz not null default now()
);
create index audit_logs_ws_idx on audit_logs(workspace_id, created_at desc);

-- updated_at automático
do $$
declare t text;
begin
  foreach t in array array['profiles','user_settings','notification_preferences','workspaces',
    'plants','fertilizer_products','schedule_events','weekly_photo_records'] loop
    execute format('create trigger %I_updated before update on %I
                    for each row execute function set_updated_at()', t, t);
  end loop;
end $$;
