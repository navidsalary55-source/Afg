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
