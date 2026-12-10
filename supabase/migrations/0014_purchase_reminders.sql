-- Recordatorios de compra opcionales, sin seguimiento de volumen ni envases.
create table if not exists public.purchase_reminders(
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 product_name text not null check(length(trim(product_name)) between 1 and 160),
 remind_at timestamptz not null,
 notified_at timestamptz,
 completed_at timestamptz,
 created_at timestamptz not null default now()
);
alter table public.purchase_reminders enable row level security;
create policy purchase_reminders_own_v14 on public.purchase_reminders
 for all to authenticated using(user_id=(select auth.uid()))
 with check(user_id=(select auth.uid()));
create index if not exists purchase_reminders_due_v14
 on public.purchase_reminders(remind_at) where completed_at is null and notified_at is null;
