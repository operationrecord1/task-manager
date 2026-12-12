-- Follow-up migration: status-only tracking and exact screenshot dates.
alter table public.orders drop constraint orders_check;
alter table public.orders add column order_date_text text not null default '';
alter table public.orders add column ship_by_text text not null default '';
alter table public.orders add column buyer_username text not null default '';
alter table public.orders add column item_id text not null default '';
alter table public.orders add column item_amount numeric(12,2) check(item_amount>=0);
comment on column public.orders.order_date_text is 'Exact visible eBay order date/time including timezone, without inventing a missing year.';
