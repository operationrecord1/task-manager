-- Admin is a selectable operating mode within the existing shared authorized account.
alter table public.orders add column actor_name text not null default 'Admin' check(actor_name in ('Antor','Pranto','Admin'));
alter table public.orders alter column actor_name drop default;
alter table public.work_notes drop constraint work_notes_staff_name_check;
alter table public.work_notes add constraint work_notes_staff_name_check check(staff_name in ('Antor','Pranto','Admin'));
create or replace function public.validate_work() returns trigger language plpgsql set search_path='' as $$
begin
 if TG_TABLE_NAME='attendance' then
  new.work_date:=public.workspace_day();new.checked_in_at:=now();
 elsif TG_TABLE_NAME='work_notes' then
  new.work_date:=public.workspace_day();new.created_at:=now();
  if new.order_day<public.workspace_day()-5 or new.order_day>public.workspace_day() then raise exception 'Choose a date within the last six calendar days'; end if;
  if new.staff_name<>'Admin' and not exists(select 1 from public.attendance where user_id=new.user_id and staff_name=new.staff_name and work_date=public.workspace_day()) then raise exception 'Mark attendance for this person first'; end if;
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
