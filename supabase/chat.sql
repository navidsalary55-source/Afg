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
