-- ───────── سقف آگهی برای هر شماره (مدیر تعیین می‌کند) و نام خریدار در چت
-- این فایل را در SQL Editor (Database، نه Logs) اجرا کن. اجرای دوباره‌اش مشکلی ندارد.

-- ۱) سقف آگهی فعال برای هر شماره. شماره‌ای که اینجا نباشد، سقفش ۱ است.
create table if not exists public.ad_limits (
  phone      text primary key,
  max_ads    int not null default 1 check (max_ads between 1 and 50),
  updated_at timestamptz not null default now()
);
alter table public.ad_limits enable row level security;
revoke all on public.ad_limits from anon, authenticated;
grant all on public.ad_limits to service_role;

-- جای قانون «یک آگهی فعال»: اگر تعداد آگهی‌های فروخته‌نشده به سقف رسیده باشد، ثبت نمی‌شود
create or replace function public.ads_one_active()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_limit int; v_active int;
begin
  if auth.uid() is null then return new; end if;  -- کارهای خود سرور (مثل انتقال آگهی‌ها)
  if new.sold = false
     and (tg_op = 'INSERT' or (tg_op = 'UPDATE' and old.sold = true)) then
    select coalesce(
             (select l.max_ads from public.ad_limits l
                join public.profiles p on p.phone = l.phone
               where p.id = new.owner), 1)
      into v_limit;
    select count(*) into v_active
      from public.ads a
     where a.owner = new.owner and a.sold = false and a.id <> new.id;
    if v_active >= v_limit then
      raise exception 'ad_limit_reached' using hint = 'سقف آگهی فعال این شماره پر شده است';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists ads_one_active_t on public.ads;
create trigger ads_one_active_t before insert or update on public.ads
  for each row execute function public.ads_one_active();

-- سقف خود کاربر (اپ برای نشان دادن پیام درست می‌پرسد)
create or replace function public.my_ad_limit()
returns int language sql stable security definer set search_path = public as $$
  select coalesce(
           (select l.max_ads from public.ad_limits l
              join public.profiles p on p.phone = l.phone
             where p.id = auth.uid()), 1);
$$;
revoke all on function public.my_ad_limit() from public;
grant execute on function public.my_ad_limit() to authenticated;

-- توابع پنل مدیر
create or replace function public.admin_set_limit(p_phone text, p_max int)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  if p_max < 1 or p_max > 50 then raise exception 'bad_limit'; end if;
  insert into public.ad_limits (phone, max_ads, updated_at)
  values (p_phone, p_max, now())
  on conflict (phone) do update set max_ads = excluded.max_ads, updated_at = now();
end;
$$;

create or replace function public.admin_remove_limit(p_phone text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  delete from public.ad_limits where phone = p_phone;
end;
$$;

create or replace function public.admin_limits()
returns table (phone text, max_ads int, active_ads bigint, updated_at timestamptz)
language sql stable security definer set search_path = public as $$
  select l.phone, l.max_ads,
         (select count(*) from public.ads a
            join public.profiles p on p.id = a.owner
           where p.phone = l.phone and a.sold = false) as active_ads,
         l.updated_at
  from public.ad_limits l
  where public.is_admin()
  order by l.updated_at desc;
$$;

revoke all on function public.admin_set_limit(text, int) from public;
revoke all on function public.admin_remove_limit(text) from public;
revoke all on function public.admin_limits() from public;
grant execute on function public.admin_set_limit(text, int) to authenticated;
grant execute on function public.admin_remove_limit(text) to authenticated;
grant execute on function public.admin_limits() to authenticated;

-- ۲) نام خریدار در گفتگو (خود اپ موقع شروع چت می‌فرستد)
alter table public.conversations
  add column if not exists buyer_name text not null default '' check (char_length(buyer_name) <= 80);
grant insert (buyer_name) on public.conversations to authenticated;
