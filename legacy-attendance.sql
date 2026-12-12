-- Earlier check-ins had no selected person. Keep their time without inventing a name.
alter table public.attendance drop constraint attendance_staff_name_check;
alter table public.attendance add constraint attendance_staff_name_check check(staff_name in ('Antor','Pranto','Unassigned'));
alter table public.attendance alter column staff_name drop default;
create function private.validate_attendance_name() returns trigger language plpgsql set search_path='' as $$
begin
 if new.staff_name not in ('Antor','Pranto') or new.staff_name is null then raise exception 'Choose Antor or Pranto';end if;
 return new;
end $$;
revoke all on function private.validate_attendance_name() from public,anon,authenticated;
create trigger validate_attendance_name before insert on public.attendance for each row execute function private.validate_attendance_name();
