-- افغان دیوار: ساختار دیتابیس Supabase (نسخه با تأیید شماره از تلگرام)
-- این فایل را در Supabase → SQL Editor کپی کن و Run بزن.
-- اجرای دوباره‌ی آن مشکلی ندارد (اگر نسخه‌ی قبلی را اجرا کرده‌ای، دوباره اجرا کن).

-- ───────── پروفایل‌ها (فقط سرور می‌نویسد؛ کاربر فقط پروفایل خودش را می‌خواند)
create table if not exists public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  phone       text unique,
  name        text not null default '',
  telegram_id bigint,
  verified    boolean not null default false,
  verified_at timestamptz
);
alter table public.profiles enable row level security;
drop policy if exists profiles_read_own on public.profiles;
create policy profiles_read_own on public.profiles for select to authenticated
  using (id = auth.uid());
revoke all on public.profiles from anon, authenticated;
grant select on public.profiles to authenticated;

-- ───────── درخواست‌های تأیید (فقط توابع سرور به آن دسترسی دارند)
create table if not exists public.login_requests (
  token       text primary key,
  user_id     uuid not null references auth.users(id) on delete cascade,
  telegram_id bigint,
  done        boolean not null default false,
  created_at  timestamptz not null default now()
);
alter table public.login_requests enable row level security;
alter table public.login_requests add column if not exists phone text;
revoke all on public.login_requests from anon, authenticated;

-- ───────── جدول آگهی‌ها
create table if not exists public.ads (
  id           uuid primary key default gen_random_uuid(),
  owner        uuid not null default auth.uid() references auth.users(id) on delete cascade,
  title        text not null check (char_length(title) between 3 and 150),
  description  text not null default '' check (char_length(description) <= 5000),
  category     text not null,
  province     text not null,
  area         text not null default '',
  price        numeric not null default 0 check (price >= 0),
  deposit      numeric not null default 0 check (deposit >= 0),
  currency     text not null default 'AFN' check (currency in ('AFN','USD')),
  phone        text not null default '',
  seller_name  text not null default '',
  images       text[] not null default '{}' check (cardinality(images) <= 5),
  lat          double precision,
  lng          double precision,
  features     jsonb not null default '{}'::jsonb,
  sold         boolean not null default false,
  report_count int not null default 0,
  created_at   timestamptz not null default now()
);

create index if not exists ads_created_idx  on public.ads (created_at desc);
create index if not exists ads_province_idx on public.ads (province);
create index if not exists ads_category_idx on public.ads (category);

alter table public.ads enable row level security;

drop policy if exists ads_read   on public.ads;
drop policy if exists ads_insert on public.ads;
drop policy if exists ads_update on public.ads;
drop policy if exists ads_delete on public.ads;

-- همه آگهی‌ها را می‌بینند، به‌جز آگهی‌هایی که ۵ بار یا بیشتر گزارش شده‌اند (صاحب آگهی همیشه آگهی خودش را می‌بیند)
create policy ads_read on public.ads for select to anon, authenticated
  using (report_count < 5 or owner = auth.uid());

-- ثبت آگهی فقط برای کسی که شماره‌اش با تلگرام تأیید شده
create policy ads_insert on public.ads for insert to authenticated
  with check (
    owner = auth.uid()
    and exists (select 1 from public.profiles p where p.id = auth.uid() and p.verified)
  );
create policy ads_update on public.ads for update to authenticated
  using (owner = auth.uid()) with check (owner = auth.uid());
create policy ads_delete on public.ads for delete to authenticated
  using (owner = auth.uid());

-- کاربر نباید بتواند report_count یا owner را دستکاری کند
revoke insert, update, delete on public.ads from anon, authenticated;
grant delete on public.ads to authenticated;
grant insert (title, description, category, province, area, price, deposit, currency,
              phone, seller_name, images, lat, lng, features, sold)
  on public.ads to authenticated;
grant update (title, description, category, province, area, price, deposit, currency,
              phone, seller_name, images, lat, lng, features, sold)
  on public.ads to authenticated;

-- شماره‌ی تماس آگهی همیشه همان شماره‌ی تأییدشده‌ی صاحب آگهی است
create or replace function public.ads_force_phone()
returns trigger language plpgsql security definer set search_path = public as $$
declare p text;
begin
  if auth.uid() is not null then
    select phone into p from public.profiles where id = auth.uid() and verified;
    if p is not null then new.phone := p; end if;
  end if;
  return new;
end;
$$;

drop trigger if exists ads_force_phone_t on public.ads;
create trigger ads_force_phone_t before insert or update on public.ads
  for each row execute function public.ads_force_phone();

-- هر شماره فقط یک آگهی فعال (فروخته‌نشده) می‌تواند داشته باشد
create or replace function public.ads_one_active()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return new; end if;  -- کارهای خود سرور (مثل انتقال آگهی‌ها)
  if (tg_op = 'INSERT' or (tg_op = 'UPDATE' and old.sold = true and new.sold = false))
     and new.sold = false
     and exists (select 1 from public.ads a
                 where a.owner = new.owner and a.sold = false and a.id <> new.id) then
    raise exception 'one_active_ad' using hint = 'هر شماره فقط یک آگهی فعال می‌تواند داشته باشد';
  end if;
  return new;
end;
$$;

drop trigger if exists ads_one_active_t on public.ads;
create trigger ads_one_active_t before insert or update on public.ads
  for each row execute function public.ads_one_active();

-- ───────── گزارش آگهی
create table if not exists public.reports (
  id         bigint generated always as identity primary key,
  ad_id      uuid not null references public.ads(id) on delete cascade,
  reporter   uuid not null default auth.uid() references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (ad_id, reporter)
);

alter table public.reports enable row level security;
drop policy if exists reports_insert on public.reports;
create policy reports_insert on public.reports for insert to authenticated
  with check (reporter = auth.uid());

revoke all on public.reports from anon, authenticated;
grant insert (ad_id) on public.reports to authenticated;

create or replace function public.bump_report_count()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  update public.ads set report_count = report_count + 1 where id = new.ad_id;
  return new;
end;
$$;

drop trigger if exists reports_bump on public.reports;
create trigger reports_bump after insert on public.reports
  for each row execute function public.bump_report_count();

-- ───────── عکس‌ها (Storage)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('ad-images', 'ad-images', true, 3145728, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;

drop policy if exists ad_images_insert on storage.objects;
drop policy if exists ad_images_delete on storage.objects;

-- هر کاربر فقط داخل پوشه‌ی خودش (به نام شناسه‌اش) عکس می‌گذارد یا پاک می‌کند
create policy ad_images_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'ad-images' and (storage.foldername(name))[1] = auth.uid()::text);
create policy ad_images_delete on storage.objects for delete to authenticated
  using (bucket_id = 'ad-images' and (storage.foldername(name))[1] = auth.uid()::text);

-- ───────── چت بین خریدار و فروشنده
create table if not exists public.conversations (
  id           uuid primary key default gen_random_uuid(),
  ad_id        uuid not null references public.ads(id) on delete cascade,
  buyer        uuid not null default auth.uid() references auth.users(id) on delete cascade,
  seller       uuid not null references auth.users(id) on delete cascade,
  last_message text not null default '',
  last_at      timestamptz not null default now(),
  created_at   timestamptz not null default now(),
  unique (ad_id, buyer)
);
create index if not exists conv_buyer_idx  on public.conversations (buyer);
create index if not exists conv_seller_idx on public.conversations (seller);

create table if not exists public.messages (
  id              bigint generated always as identity primary key,
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  sender          uuid not null default auth.uid() references auth.users(id) on delete cascade,
  body            text not null check (char_length(body) between 1 and 2000),
  created_at      timestamptz not null default now(),
  read_at         timestamptz,
  notified_at     timestamptz
);
alter table public.messages add column if not exists notified_at timestamptz;
create index if not exists msg_conv_idx on public.messages (conversation_id, created_at);

alter table public.conversations enable row level security;
alter table public.messages enable row level security;

drop policy if exists conv_read   on public.conversations;
drop policy if exists conv_insert on public.conversations;
drop policy if exists msg_read    on public.messages;
drop policy if exists msg_insert  on public.messages;
drop policy if exists msg_update  on public.messages;

create policy conv_read on public.conversations for select to authenticated
  using (buyer = auth.uid() or seller = auth.uid());

-- شروع چت فقط برای کسی که شماره‌اش تأیید شده و آگهی خودش نیست
create policy conv_insert on public.conversations for insert to authenticated
  with check (
    buyer = auth.uid() and seller <> auth.uid()
    and exists (select 1 from public.profiles p where p.id = auth.uid() and p.verified)
  );

create policy msg_read on public.messages for select to authenticated
  using (exists (select 1 from public.conversations c
                 where c.id = conversation_id and (c.buyer = auth.uid() or c.seller = auth.uid())));

create policy msg_insert on public.messages for insert to authenticated
  with check (sender = auth.uid()
              and exists (select 1 from public.conversations c
                          where c.id = conversation_id and (c.buyer = auth.uid() or c.seller = auth.uid())));

-- هر نفر فقط می‌تواند پیام‌های طرف مقابل را «خوانده‌شده» کند
create policy msg_update on public.messages for update to authenticated
  using (sender <> auth.uid()
         and exists (select 1 from public.conversations c
                     where c.id = conversation_id and (c.buyer = auth.uid() or c.seller = auth.uid())))
  with check (sender <> auth.uid());

revoke all on public.conversations from anon, authenticated;
revoke all on public.messages from anon, authenticated;
grant select on public.conversations to authenticated;
grant insert (ad_id) on public.conversations to authenticated;
grant select on public.messages to authenticated;
grant insert (conversation_id, body) on public.messages to authenticated;
grant update (read_at) on public.messages to authenticated;

-- فروشنده را خود سرور از روی آگهی پر می‌کند
create or replace function public.conv_set_seller()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  select owner into new.seller from public.ads where id = new.ad_id;
  if new.seller is null then raise exception 'ad not found'; end if;
  return new;
end;
$$;
drop trigger if exists conv_set_seller_t on public.conversations;
create trigger conv_set_seller_t before insert on public.conversations
  for each row execute function public.conv_set_seller();

-- آخرین پیام روی گفتگو ثبت می‌شود
create or replace function public.msg_touch_conv()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  update public.conversations
     set last_message = left(new.body, 120), last_at = new.created_at
   where id = new.conversation_id;
  return new;
end;
$$;
drop trigger if exists msg_touch_conv_t on public.messages;
create trigger msg_touch_conv_t after insert on public.messages
  for each row execute function public.msg_touch_conv();

grant all on public.conversations to service_role;
grant all on public.messages to service_role;
grant all on all sequences in schema public to service_role;

-- ───────── پنل مدیریت: مدیر، مسدود کردن شماره، پنهان یا حذف آگهی
-- این فایل را بعد از schema.sql (و chat.sql) در SQL Editor اجرا کن. اجرای دوباره‌اش مشکلی ندارد.

alter table public.ads add column if not exists hidden boolean not null default false;
alter table public.ads add column if not exists hidden_reason text not null default '';

-- فهرست مدیرها (فقط خود سرور می‌نویسد؛ با SQL Editor اضافه می‌کنی)
create table if not exists public.admins (
  user_id uuid primary key references auth.users(id) on delete cascade
);
alter table public.admins enable row level security;
revoke all on public.admins from anon, authenticated;

-- شماره‌های مسدودشده
create table if not exists public.blocked_phones (
  phone      text primary key,
  reason     text not null default '',
  blocked_at timestamptz not null default now()
);
alter table public.blocked_phones enable row level security;
revoke all on public.blocked_phones from anon, authenticated;

grant all on public.admins to service_role;
grant all on public.blocked_phones to service_role;

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admins where user_id = auth.uid());
$$;

create or replace function public.is_owner_blocked(u uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles p
                 join public.blocked_phones b on b.phone = p.phone
                 where p.id = u);
$$;

revoke all on function public.is_admin() from public;
revoke all on function public.is_owner_blocked(uuid) from public;
grant execute on function public.is_admin() to anon, authenticated;
grant execute on function public.is_owner_blocked(uuid) to anon, authenticated;

-- آگهی‌های پنهان‌شده یا مال شماره‌ی مسدود را فقط خود صاحبش و مدیر می‌بیند
drop policy if exists ads_read on public.ads;
create policy ads_read on public.ads for select to anon, authenticated
  using (
    owner = auth.uid()
    or public.is_admin()
    or (report_count < 5 and not hidden and not public.is_owner_blocked(owner))
  );

-- شماره‌ی مسدودشده نمی‌تواند آگهی بگذارد یا ویرایش کند
create or replace function public.ads_block_check()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and public.is_owner_blocked(auth.uid()) then
    raise exception 'user_blocked';
  end if;
  return new;
end;
$$;
drop trigger if exists ads_block_check_t on public.ads;
create trigger ads_block_check_t before insert or update on public.ads
  for each row execute function public.ads_block_check();

-- شماره‌ی تماس فقط وقتی جایگزین می‌شود که خود صاحب آگهی آن را ثبت یا ویرایش کند (نه مدیر)
create or replace function public.ads_force_phone()
returns trigger language plpgsql security definer set search_path = public as $$
declare p text;
begin
  if auth.uid() is not null and new.owner = auth.uid() then
    select phone into p from public.profiles where id = auth.uid() and verified;
    if p is not null then new.phone := p; end if;
  end if;
  return new;
end;
$$;

-- مسدودها در چت هم نمی‌توانند شروع کنند یا پیام بدهند
do $do$
begin
  if to_regclass('public.conversations') is not null then
    execute 'drop policy if exists conv_insert on public.conversations';
    execute $p$create policy conv_insert on public.conversations for insert to authenticated
      with check (buyer = auth.uid() and seller <> auth.uid()
                  and not public.is_owner_blocked(auth.uid())
                  and exists (select 1 from public.profiles p where p.id = auth.uid() and p.verified))$p$;
  end if;
  if to_regclass('public.messages') is not null then
    execute 'drop policy if exists msg_insert on public.messages';
    execute $p$create policy msg_insert on public.messages for insert to authenticated
      with check (sender = auth.uid()
                  and not public.is_owner_blocked(auth.uid())
                  and exists (select 1 from public.conversations c
                              where c.id = conversation_id and (c.buyer = auth.uid() or c.seller = auth.uid())))$p$;
  end if;
end
$do$;

-- مدیر می‌تواند عکس هر آگهی را پاک کند
drop policy if exists ad_images_admin_delete on storage.objects;
create policy ad_images_admin_delete on storage.objects for delete to authenticated
  using (bucket_id = 'ad-images' and public.is_admin());

-- ───────── توابع پنل (همه خودشان مدیر بودن را چک می‌کنند)
create or replace function public.admin_list_ads(
  p_filter text default 'all', p_search text default '', p_limit int default 30, p_offset int default 0)
returns table (
  id uuid, title text, description text, category text, province text, area text,
  price numeric, deposit numeric, currency text, phone text, seller_name text,
  images text[], features jsonb, sold boolean, hidden boolean, hidden_reason text,
  report_count int, created_at timestamptz, owner_blocked boolean)
language sql stable security definer set search_path = public as $$
  select a.id, a.title, a.description, a.category, a.province, a.area,
         a.price, a.deposit, a.currency, a.phone, a.seller_name,
         a.images, a.features, a.sold, a.hidden, a.hidden_reason,
         a.report_count, a.created_at, public.is_owner_blocked(a.owner)
  from public.ads a
  where public.is_admin()
    and (p_filter = 'all'
         or (p_filter = 'reported' and a.report_count > 0)
         or (p_filter = 'hidden' and a.hidden)
         or (p_filter = 'blocked' and public.is_owner_blocked(a.owner)))
    and (p_search = ''
         or a.title ilike '%' || p_search || '%'
         or a.phone ilike '%' || p_search || '%'
         or a.seller_name ilike '%' || p_search || '%')
  order by (case when p_filter = 'reported' then a.report_count else 0 end) desc, a.created_at desc
  limit least(p_limit, 200) offset greatest(p_offset, 0);
$$;

create or replace function public.admin_stats()
returns json language sql stable security definer set search_path = public as $$
  select case when public.is_admin() then json_build_object(
    'ads',      (select count(*) from public.ads),
    'active',   (select count(*) from public.ads where not sold and not hidden),
    'reported', (select count(*) from public.ads where report_count > 0),
    'hidden',   (select count(*) from public.ads where hidden),
    'users',    (select count(*) from public.profiles where verified),
    'blocked',  (select count(*) from public.blocked_phones)
  ) else null end;
$$;

create or replace function public.admin_set_hidden(p_ad uuid, p_hidden boolean, p_reason text default '')
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  update public.ads
     set hidden = p_hidden,
         hidden_reason = case when p_hidden then coalesce(p_reason, '') else '' end
   where id = p_ad;
end;
$$;

create or replace function public.admin_delete_ad(p_ad uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  delete from public.ads where id = p_ad;
end;
$$;

create or replace function public.admin_clear_reports(p_ad uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  delete from public.reports where ad_id = p_ad;
  update public.ads set report_count = 0 where id = p_ad;
end;
$$;

create or replace function public.admin_block_owner(p_ad uuid, p_reason text default '')
returns void language plpgsql security definer set search_path = public as $$
declare v_phone text;
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  select p.phone into v_phone
    from public.ads a join public.profiles p on p.id = a.owner
   where a.id = p_ad;
  if v_phone is null then raise exception 'owner_has_no_verified_phone'; end if;
  insert into public.blocked_phones (phone, reason)
  values (v_phone, coalesce(p_reason, ''))
  on conflict (phone) do update set reason = excluded.reason, blocked_at = now();
end;
$$;

create or replace function public.admin_unblock_phone(p_phone text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  delete from public.blocked_phones where phone = p_phone;
end;
$$;

create or replace function public.admin_blocked_phones()
returns table (phone text, reason text, blocked_at timestamptz)
language sql stable security definer set search_path = public as $$
  select b.phone, b.reason, b.blocked_at
  from public.blocked_phones b
  where public.is_admin()
  order by b.blocked_at desc;
$$;

revoke all on function public.admin_list_ads(text, text, int, int) from public;
revoke all on function public.admin_stats() from public;
revoke all on function public.admin_set_hidden(uuid, boolean, text) from public;
revoke all on function public.admin_delete_ad(uuid) from public;
revoke all on function public.admin_clear_reports(uuid) from public;
revoke all on function public.admin_block_owner(uuid, text) from public;
revoke all on function public.admin_unblock_phone(text) from public;
revoke all on function public.admin_blocked_phones() from public;

grant execute on function public.admin_list_ads(text, text, int, int) to authenticated;
grant execute on function public.admin_stats() to authenticated;
grant execute on function public.admin_set_hidden(uuid, boolean, text) to authenticated;
grant execute on function public.admin_delete_ad(uuid) to authenticated;
grant execute on function public.admin_clear_reports(uuid) to authenticated;
grant execute on function public.admin_block_owner(uuid, text) to authenticated;
grant execute on function public.admin_unblock_phone(text) to authenticated;
grant execute on function public.admin_blocked_phones() to authenticated;

-- ───────── ساخت مدیر (بعد از ساختن کاربر در Authentication ← Users، ایمیلش را اینجا بنویس)
-- insert into public.admins (user_id)
-- select id from auth.users where email = 'navidsalary55@gmail.com'
-- on conflict do nothing;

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

-- پنل مدیریت (نسخه‌ی جدید): سقف آگهی تا هر تعداد + داده‌ی نمودارهای داشبورد
-- در SQL Editor (بخش Database، نه Logs) اجرا کن. اجرای دوباره‌اش مشکلی ندارد.

-- ۱) سقف آگهی: از ۱ تا ۱۰۰٬۰۰۰ (عدد ۱۰۰۰۰۰ در پنل یعنی «نامحدود»)
do $do$
declare c record;
begin
  for c in
    select conname from pg_constraint
    where conrelid = 'public.ad_limits'::regclass and contype = 'c'
  loop
    execute format('alter table public.ad_limits drop constraint %I', c.conname);
  end loop;
end
$do$;
alter table public.ad_limits
  add constraint ad_limits_max_ads_check check (max_ads between 1 and 100000);

create or replace function public.admin_set_limit(p_phone text, p_max int)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  if p_phone !~ '^\+[1-9][0-9]{9,14}$' then raise exception 'bad_phone'; end if;
  if p_max < 1 or p_max > 100000 then raise exception 'bad_limit'; end if;
  insert into public.ad_limits (phone, max_ads, updated_at)
  values (p_phone, p_max, now())
  on conflict (phone) do update set max_ads = excluded.max_ads, updated_at = now();
end;
$$;
revoke all on function public.admin_set_limit(text, int) from public;
grant execute on function public.admin_set_limit(text, int) to authenticated;

-- ۲) داده‌ی نمودارهای داشبورد (آگهی‌های ۱۴ روز اخیر، ولایت‌ها و دسته‌ها)
create or replace function public.admin_charts()
returns json language sql stable security definer set search_path = public as $$
  select case when public.is_admin() then json_build_object(
    'daily', (
      select coalesce(json_agg(json_build_object('d', to_char(g.day, 'YYYY-MM-DD'), 'n', coalesce(c.n, 0)) order by g.day), '[]'::json)
      from generate_series((now()::date - 13)::timestamp, now()::date::timestamp, interval '1 day') as g(day)
      left join (
        select created_at::date as day, count(*) as n
        from public.ads
        where created_at >= (now()::date - 13)
        group by 1
      ) c on c.day = g.day::date
    ),
    'provinces', (
      select coalesce(json_agg(x), '[]'::json)
      from (select province as name, count(*) as n from public.ads group by province order by n desc limit 8) x
    ),
    'categories', (
      select coalesce(json_agg(x), '[]'::json)
      from (select category as name, count(*) as n from public.ads group by category order by n desc limit 8) x
    )
  ) else null end;
$$;
revoke all on function public.admin_charts() from public;
grant execute on function public.admin_charts() to authenticated;

-- ───────── اجازه‌های لازم برای نقش‌های Supabase
-- (در بعضی پروژه‌ها جدول‌های تازه خودکار به API داده نمی‌شوند، پس صریح می‌دهیم)
grant usage on schema public to anon, authenticated, service_role;
grant select on public.ads to anon, authenticated;
grant all on all tables in schema public to service_role;
grant all on all sequences in schema public to service_role;
