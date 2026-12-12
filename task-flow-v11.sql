create function public.pacific_day() returns date language sql stable set search_path='' as $$select (now() at time zone 'America/Los_Angeles')::date$$;
revoke all on function public.pacific_day() from public,anon;
grant execute on function public.pacific_day() to authenticated;
alter table public.work_notes add column completed_order_ids uuid[] not null default '{}';
create or replace function public.validate_work() returns trigger language plpgsql set search_path='' as $$
begin
 if TG_TABLE_NAME='attendance' then
  new.work_date:=public.workspace_day();new.checked_in_at:=now();
 elsif TG_TABLE_NAME='work_notes' then
  new.work_date:=public.workspace_day();new.created_at:=now();
  if new.section='process' then if new.order_day<public.pacific_day()-6 or new.order_day>public.pacific_day() then raise exception 'Choose one of the last seven Pacific dates'; end if; elsif new.order_day<public.workspace_day()-5 or new.order_day>public.workspace_day() then raise exception 'Choose a date within the last six calendar days'; end if;
  if new.staff_name<>'Admin' and not exists(select 1 from public.attendance where user_id=new.user_id and staff_name=new.staff_name and work_date=public.workspace_day()) then raise exception 'Mark attendance for this person first'; end if;
 if new.section<>'process' then new.completed_order_ids:='{}';else
   if exists(select 1 from unnest(new.completed_order_ids) x where not exists(select 1 from public.orders o where o.id=x and o.user_id=new.user_id and o.store_id=new.store_id and o.order_day=new.order_day)) then raise exception 'An order does not match this store and date. Refresh before confirming.';end if;
  end if;
 elsif TG_TABLE_NAME='daily_tasks' then
  raise exception 'Use the current workspace to record a dated work note';
 elsif TG_TABLE_NAME='orders' then
  new.order_number:=trim(new.order_number);new.updated_at:=now();
  if new.order_date_text !~* '^[A-Za-z]{3}\s+\d{1,2}\s+\d{4}\s+\d{1,2}:\d{2}\s*(am|pm)\s+(PST|PDT|UTC|GMT)$' then raise exception 'A complete order timestamp with year and timezone is required'; end if;
  new.ordered_at:=new.order_date_text::timestamptz;
  new.order_day:=(regexp_match(new.order_date_text,'^([A-Za-z]{3}\s+\d{1,2}\s+\d{4})'))[1]::date;
  if new.order_day<public.workspace_day()-5 or new.order_day>public.workspace_day() then raise exception 'Order is outside the six-day window'; end if;
  if new.actor_name<>'Admin' and not exists(select 1 from public.attendance where user_id=new.user_id and staff_name=new.actor_name and work_date=public.workspace_day()) then raise exception 'Mark attendance first'; end if;
  if TG_OP='UPDATE' then
   if new.user_id<>old.user_id or new.order_number<>old.order_number then raise exception 'Order identity cannot be changed'; end if;
   new.created_at:=old.created_at;new.version:=old.version+1;
  else new.created_at:=now();new.version:=1;end if;
 end if;
 return new;
end $$;

drop policy own_read on public.work_notes;
create policy own_read on public.work_notes for select to authenticated using(user_id=(select auth.uid()) and exists(select 1 from public.workspace_members where user_id=(select auth.uid())) and case when section='process' then order_day between public.pacific_day()-6 and public.pacific_day() else order_day between public.workspace_day()-5 and public.workspace_day() end);
create or replace function private.purge_expired_workspace() returns void language plpgsql set search_path='' as $$
begin
 delete from public.orders where order_day<public.workspace_day()-5;
 delete from public.attendance where work_date<public.workspace_day()-5;
 delete from public.work_notes where case when section='process' then order_day<public.pacific_day()-6 else order_day<public.workspace_day()-5 end;
 delete from public.daily_tasks where work_date<public.workspace_day()-5;
 delete from public.activity where created_at<((public.workspace_day()-5)::timestamp at time zone 'Asia/Dhaka');
 delete from cron.job_run_details where jobid in(select jobid from cron.job where jobname='task-manager-six-day-cleanup') and start_time<now()-interval '6 days';
end $$;
