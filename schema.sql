-- City of Trader. Apply to the dedicated Supabase project.
create table public.workspace_members (user_id uuid primary key references auth.users(id));
insert into public.workspace_members select id from auth.users where email='cityoftrader@gmail.com';
alter table public.workspace_members enable row level security;
grant select on public.workspace_members to authenticated;
create policy member_self on public.workspace_members for select to authenticated using(user_id=(select auth.uid()));

create table public.attendance (
 id uuid primary key default gen_random_uuid(), user_id uuid not null default auth.uid() references auth.users(id),
 work_date date not null default (now() at time zone 'Asia/Dhaka')::date,
 checked_in_at timestamptz not null default now(), unique(user_id,work_date)
);
create table public.daily_tasks (
 id uuid primary key default gen_random_uuid(),user_id uuid not null default auth.uid() references auth.users(id),
 work_date date not null default (now() at time zone 'Asia/Dhaka')::date,
 task_number smallint not null check(task_number between 1 and 6),completed_at timestamptz not null default now(),
 unique(user_id,work_date,task_number)
);
create table public.uploads (
 id uuid primary key default gen_random_uuid(),user_id uuid not null default auth.uid() references auth.users(id),
 storage_path text not null,filename text not null,sha256 text not null,
 created_at timestamptz not null default now(),unique(user_id,sha256)
);
create table public.orders (
 id uuid primary key default gen_random_uuid(),user_id uuid not null default auth.uid() references auth.users(id),
 order_number text not null check(order_number ~ '^\d{2}-\d{5}-\d{5}$'),
 buyer text not null default '',product text not null check(length(trim(product))>0),
 quantity integer not null default 1 check(quantity>0 and quantity<=100000),
 amount numeric(12,2) check(amount>=0),currency text not null default 'USD' check(currency ~ '^[A-Z]{3}$'),
 tracking_number text not null default '',carrier text not null default '',
 tracking_status text not null default 'pending' check(tracking_status in ('pending','done')),
 refund_status text not null default 'not_required' check(refund_status in ('not_required','pending','done')),
 process_status text not null default 'pending' check(process_status in ('pending','done')),
 customer_status text not null default 'not_required' check(customer_status in ('not_required','pending','done')),
 notes text not null default '',upload_id uuid references public.uploads(id),
 version integer not null default 1,created_at timestamptz not null default now(),updated_at timestamptz not null default now(),
 unique(user_id,order_number),check(tracking_status<>'done' or (length(trim(tracking_number))>0 and length(trim(carrier))>0))
);
create index orders_upload_idx on public.orders(upload_id);
create index orders_pending_idx on public.orders(user_id,tracking_status,refund_status);
create table public.activity (
 id bigint generated always as identity primary key,user_id uuid not null references auth.users(id),
 action text not null,details text not null,created_at timestamptz not null default now()
);
create index activity_user_idx on public.activity(user_id,created_at desc);
do $$ declare t text; begin
 foreach t in array array['attendance','daily_tasks','uploads','orders','activity'] loop
 execute format('alter table public.%I enable row level security',t);
 execute format('grant select on public.%I to authenticated',t);
 execute format('create policy own_read on public.%I for select to authenticated using (user_id=(select auth.uid()) and exists(select 1 from public.workspace_members where user_id=(select auth.uid())))',t);
 if t<>'activity' then
 execute format('grant insert on public.%I to authenticated',t);
 execute format('create policy own_insert on public.%I for insert to authenticated with check(user_id=(select auth.uid()) and exists(select 1 from public.workspace_members where user_id=(select auth.uid())))',t);
 end if;
 end loop;
end $$;
grant update on public.orders to authenticated;
create policy own_update on public.orders for update to authenticated
 using(user_id=(select auth.uid()) and exists(select 1 from public.workspace_members where user_id=(select auth.uid())))
 with check(user_id=(select auth.uid()) and exists(select 1 from public.workspace_members where user_id=(select auth.uid())));

create function public.validate_work() returns trigger language plpgsql set search_path='' as $$
begin
 if TG_TABLE_NAME in ('attendance','daily_tasks') then
 new.work_date:=(now() at time zone 'Asia/Dhaka')::date;
 if TG_TABLE_NAME='attendance' then new.checked_in_at:=now();
 else
 perform pg_advisory_xact_lock(hashtext(new.user_id::text));
 if not exists(select 1 from public.attendance where user_id=new.user_id and work_date=new.work_date) then raise exception 'Mark attendance first'; end if;
 if (select count(*) from public.daily_tasks where user_id=new.user_id and work_date=new.work_date and task_number<new.task_number)<>new.task_number-1 then raise exception 'Complete the earlier tasks first'; end if;
 if new.task_number=1 and exists(select 1 from public.orders where user_id=new.user_id and tracking_status='pending') then raise exception 'Tracking is still pending for some orders'; end if;
 if new.task_number=2 and exists(select 1 from public.orders where user_id=new.user_id and refund_status='pending') then raise exception 'Refunds are still pending'; end if;
 if new.task_number=3 and exists(select 1 from public.orders where user_id=new.user_id and process_status='pending') then raise exception 'Order processing is still pending'; end if;
 if new.task_number=4 and exists(select 1 from public.orders where user_id=new.user_id and customer_status='pending') then raise exception 'Customer follow-up is still pending'; end if;
 new.completed_at:=now(); end if;
 elsif TG_TABLE_NAME='orders' then
 new.order_number:=trim(new.order_number); new.updated_at:=now();
 if TG_OP='UPDATE' then
 if new.user_id<>old.user_id or new.order_number<>old.order_number then raise exception 'Order identity cannot be changed'; end if;
 new.created_at:=old.created_at; new.version:=old.version+1;
 else new.created_at:=now(); new.version:=1; end if;
 if new.upload_id is not null and not exists(select 1 from public.uploads where id=new.upload_id and user_id=new.user_id) then raise exception 'Invalid screenshot reference'; end if;
 end if;
 return new;
end $$;
create trigger validate_attendance before insert on public.attendance for each row execute function public.validate_work();
create trigger validate_task before insert on public.daily_tasks for each row execute function public.validate_work();
create trigger validate_order before insert or update on public.orders for each row execute function public.validate_work();

create schema if not exists private;
create function private.record_activity() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null or auth.uid()<>new.user_id then raise exception 'Authenticated owner required'; end if;
 insert into public.activity(user_id,action,details) values(new.user_id,
 case when TG_TABLE_NAME='orders' then case when TG_OP='INSERT' then 'Order added' else 'Order updated' end when TG_TABLE_NAME='attendance' then 'Checked in' else 'Task completed' end,
 case when TG_TABLE_NAME='orders' then to_jsonb(new)->>'order_number' when TG_TABLE_NAME='daily_tasks' then 'Task '||(to_jsonb(new)->>'task_number') else 'Office attendance recorded' end);
 return new;
end $$;
revoke all on function private.record_activity() from public,anon,authenticated;
create trigger log_order after insert or update on public.orders for each row execute function private.record_activity();
create trigger log_attendance after insert on public.attendance for each row execute function private.record_activity();
create trigger log_task after insert on public.daily_tasks for each row execute function private.record_activity();
alter publication supabase_realtime add table public.orders,public.attendance,public.daily_tasks,public.activity;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
 values('order-screenshots','order-screenshots',false,10485760,array['image/png','image/jpeg','image/webp']);
create policy screenshot_read on storage.objects for select to authenticated using(bucket_id='order-screenshots' and (storage.foldername(name))[1]=(select auth.uid())::text and exists(select 1 from public.workspace_members where user_id=(select auth.uid())));
create policy screenshot_insert on storage.objects for insert to authenticated with check(bucket_id='order-screenshots' and (storage.foldername(name))[1]=(select auth.uid())::text and exists(select 1 from public.workspace_members where user_id=(select auth.uid())));
