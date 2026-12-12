-- Six calendar dates, inclusive of today, with Bangladesh midnight as the rollover.
create extension if not exists pg_cron;
create or replace function public.workspace_day() returns date language sql stable set search_path='' as $$ select (now() at time zone 'Asia/Dhaka')::date $$;
revoke all on function public.workspace_day() from public,anon;
grant execute on function public.workspace_day() to authenticated;
create function public.workspace_clock() returns jsonb language sql stable set search_path='' as $$ select jsonb_build_object('day',public.workspace_day(),'cutoff',public.workspace_day()-5,'now',now()) $$;
revoke all on function public.workspace_clock() from public,anon;
grant execute on function public.workspace_clock() to authenticated;

alter table public.orders add column ordered_at timestamptz;
alter table public.orders add column order_day date;
alter table public.orders disable trigger validate_order;
alter table public.orders disable trigger log_order;
update public.orders set ordered_at=order_date_text::timestamptz,
 order_day=(regexp_match(order_date_text,'^([A-Za-z]{3}\s+\d{1,2}\s+\d{4})'))[1]::date;
alter table public.orders enable trigger validate_order;
alter table public.orders enable trigger log_order;
alter table public.orders alter column ordered_at set not null;
alter table public.orders alter column order_day set not null;
create index orders_order_day_idx on public.orders(order_day);

alter table public.attendance add column staff_name text not null default 'Antor' check(staff_name in ('Antor','Pranto'));
alter table public.attendance drop constraint attendance_user_id_work_date_key;
alter table public.attendance add constraint attendance_person_day_key unique(user_id,staff_name,work_date);

create table public.work_notes (
 id uuid primary key default gen_random_uuid(),user_id uuid not null default auth.uid() references auth.users(id),
 staff_name text not null check(staff_name in ('Antor','Pranto')),
 section text not null check(section in ('refund','process','customer','automation','sheet')),
 order_day date not null, note text not null check(length(trim(note)) between 1 and 1000),
 work_date date not null default public.workspace_day(),created_at timestamptz not null default now()
);
alter table public.work_notes enable row level security;
grant select,insert on public.work_notes to authenticated;
create policy own_read on public.work_notes for select to authenticated using(user_id=(select auth.uid()) and exists(select 1 from public.workspace_members where user_id=(select auth.uid())) and order_day between public.workspace_day()-5 and public.workspace_day() and work_date>=public.workspace_day()-5);
create policy own_insert on public.work_notes for insert to authenticated with check(user_id=(select auth.uid()) and exists(select 1 from public.workspace_members where user_id=(select auth.uid())));
create index work_notes_user_day_idx on public.work_notes(user_id,order_day);
alter publication supabase_realtime add table public.work_notes;

create or replace function public.validate_work() returns trigger language plpgsql set search_path='' as $$
begin
 if TG_TABLE_NAME='attendance' then
  new.work_date:=public.workspace_day();new.checked_in_at:=now();
 elsif TG_TABLE_NAME='work_notes' then
  new.work_date:=public.workspace_day();new.created_at:=now();
  if new.order_day<public.workspace_day()-5 or new.order_day>public.workspace_day() then raise exception 'Choose a date within the last six calendar days'; end if;
  if not exists(select 1 from public.attendance where user_id=new.user_id and staff_name=new.staff_name and work_date=public.workspace_day()) then raise exception 'Mark attendance for this person first'; end if;
 elsif TG_TABLE_NAME='daily_tasks' then
  raise exception 'Use the current workspace to record a dated work note';
 elsif TG_TABLE_NAME='orders' then
  new.order_number:=trim(new.order_number);new.updated_at:=now();
  if new.order_date_text !~* '^[A-Za-z]{3}\s+\d{1,2}\s+\d{4}\s+\d{1,2}:\d{2}\s*(am|pm)\s+(PST|PDT|UTC|GMT)$' then raise exception 'A complete order timestamp with year and timezone is required'; end if;
  new.ordered_at:=new.order_date_text::timestamptz;
  new.order_day:=(regexp_match(new.order_date_text,'^([A-Za-z]{3}\s+\d{1,2}\s+\d{4})'))[1]::date;
  if new.order_day<public.workspace_day()-5 or new.order_day>public.workspace_day() then raise exception 'Order is outside the six-day window'; end if;
  if not exists(select 1 from public.attendance where user_id=new.user_id and work_date=public.workspace_day()) then raise exception 'Mark attendance first'; end if;
  if TG_OP='UPDATE' then
   if new.user_id<>old.user_id or new.order_number<>old.order_number then raise exception 'Order identity cannot be changed'; end if;
   new.created_at:=old.created_at;new.version:=old.version+1;
  else new.created_at:=now();new.version:=1;end if;
 end if;
 return new;
end $$;
create trigger validate_work_note before insert on public.work_notes for each row execute function public.validate_work();

-- Remove optional data collection and the old screenshot reference.
drop index if exists public.orders_pending_idx;
alter table public.orders drop column buyer,drop column buyer_username,drop column item_id,drop column quantity,drop column item_amount,drop column amount,drop column currency,drop column tracking_number,drop column carrier,drop column refund_status,drop column process_status,drop column customer_status,drop column ship_by_text,drop column notes,drop column upload_id;

drop policy own_read on public.orders;
create policy own_read on public.orders for select to authenticated using(user_id=(select auth.uid()) and exists(select 1 from public.workspace_members where user_id=(select auth.uid())) and order_day between public.workspace_day()-5 and public.workspace_day());
drop policy own_update on public.orders;
create policy own_update on public.orders for update to authenticated using(user_id=(select auth.uid()) and exists(select 1 from public.workspace_members where user_id=(select auth.uid())) and order_day between public.workspace_day()-5 and public.workspace_day()) with check(user_id=(select auth.uid()) and exists(select 1 from public.workspace_members where user_id=(select auth.uid())) and order_day between public.workspace_day()-5 and public.workspace_day());
drop policy own_read on public.attendance;
create policy own_read on public.attendance for select to authenticated using(user_id=(select auth.uid()) and exists(select 1 from public.workspace_members where user_id=(select auth.uid())) and work_date between public.workspace_day()-5 and public.workspace_day());
drop policy own_read on public.daily_tasks;
create policy own_read on public.daily_tasks for select to authenticated using(user_id=(select auth.uid()) and work_date between public.workspace_day()-5 and public.workspace_day());
drop policy own_read on public.activity;
create policy own_read on public.activity for select to authenticated using(user_id=(select auth.uid()) and exists(select 1 from public.workspace_members where user_id=(select auth.uid())) and created_at>=((public.workspace_day()-5)::timestamp at time zone 'Asia/Dhaka'));

create or replace function private.purge_expired_workspace() returns void language plpgsql set search_path='' as $$
begin
 delete from public.orders where order_day<public.workspace_day()-5;
 delete from public.attendance where work_date<public.workspace_day()-5;
 delete from public.work_notes where order_day<public.workspace_day()-5 or work_date<public.workspace_day()-5;
 delete from public.daily_tasks where work_date<public.workspace_day()-5;
 delete from public.activity where created_at<((public.workspace_day()-5)::timestamp at time zone 'Asia/Dhaka');
 delete from cron.job_run_details where jobid in(select jobid from cron.job where jobname='task-manager-six-day-cleanup') and start_time<now()-interval '6 days';
end $$;
revoke all on function private.purge_expired_workspace() from public,anon,authenticated;
select cron.schedule('task-manager-six-day-cleanup','* * * * *','select private.purge_expired_workspace()');
select private.purge_expired_workspace();

-- Screenshots are now transient browser inputs, never stored. Temporarily allow
-- the owner to remove legacy objects through the Storage API, not metadata SQL.
drop policy screenshot_insert on storage.objects;
create policy legacy_screenshot_cleanup on storage.objects for delete to authenticated using(bucket_id='order-screenshots' and (storage.foldername(name))[1]=(select auth.uid())::text and exists(select 1 from public.workspace_members where user_id=(select auth.uid())));
revoke insert on public.uploads from authenticated;
revoke all on function public.validate_work() from public,anon,authenticated;
