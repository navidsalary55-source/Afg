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
