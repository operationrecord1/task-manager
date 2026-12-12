-- Run only after deleting legacy screenshot bytes with the Storage API.
do $$ begin
 if exists(select 1 from storage.objects where bucket_id='order-screenshots') then
  raise exception 'Legacy screenshot bytes still exist';
 end if;
end $$;
drop policy legacy_screenshot_cleanup on storage.objects;
drop policy screenshot_read on storage.objects;
drop table public.uploads;
