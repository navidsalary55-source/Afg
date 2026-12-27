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
