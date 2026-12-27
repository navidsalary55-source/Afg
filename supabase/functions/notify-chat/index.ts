// تابع «notify-chat»: بعد از فرستادن پیام، برنامه این تابع را صدا می‌زند.
// تابع از طریق ربات تلگرام به طرف مقابل خبر می‌دهد که پیام تازه دارد (بدون متن پیام).
// تنظیمات: Verify JWT روشن بماند (پیش‌فرض).
// Secrets لازم: BOT_TOKEN (همان که قبلاً گذاشتی)
import { createClient } from "npm:@supabase/supabase-js@2";

const BOT_TOKEN = Deno.env.get("BOT_TOKEN")!;

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });

  const admin = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false } },
  );

  const jwt = (req.headers.get("Authorization") ?? "").replace("Bearer ", "");
  const { data, error } = await admin.auth.getUser(jwt);
  if (error || !data?.user) return json({ error: "unauthorized" }, 401);
  const uid = data.user.id;

  let convId = "";
  try {
    const b = await req.json();
    convId = String(b.conversation_id ?? "");
  } catch (_) { /* بدون بدنه */ }
  if (!/^[0-9a-f-]{36}$/.test(convId)) return json({ error: "bad request" }, 400);

  // فقط یکی از دو طرف گفتگو می‌تواند اعلان بفرستد
  const { data: conv } = await admin
    .from("conversations")
    .select("id, ad_id, buyer, seller")
    .eq("id", convId)
    .maybeSingle();
  if (!conv || (conv.buyer !== uid && conv.seller !== uid)) {
    return json({ error: "forbidden" }, 403);
  }
  const other: string = conv.buyer === uid ? conv.seller : conv.buyer;

  // پیام تازه‌ای از این فرستنده که هنوز اعلان نشده؟
  const { data: fresh } = await admin
    .from("messages")
    .select("id")
    .eq("conversation_id", convId)
    .eq("sender", uid)
    .is("notified_at", null)
    .limit(1);
  if (!fresh || fresh.length === 0) return json({ ok: true, skipped: "nothing new" });

  // اگر در ۲ دقیقه‌ی اخیر اعلان رفته، دوباره نفرست (جلوگیری از مزاحمت)
  const since = new Date(Date.now() - 2 * 60 * 1000).toISOString();
  const { data: recent } = await admin
    .from("messages")
    .select("id")
    .eq("conversation_id", convId)
    .eq("sender", uid)
    .gt("notified_at", since)
    .limit(1);

  await admin
    .from("messages")
    .update({ notified_at: new Date().toISOString() })
    .eq("conversation_id", convId)
    .eq("sender", uid)
    .is("notified_at", null);

  if (recent && recent.length > 0) return json({ ok: true, skipped: "throttled" });

  const { data: prof } = await admin
    .from("profiles")
    .select("telegram_id")
    .eq("id", other)
    .maybeSingle();
  if (!prof?.telegram_id) return json({ ok: true, skipped: "no telegram" });

  const { data: ad } = await admin.from("ads").select("title").eq("id", conv.ad_id).maybeSingle();
  const title = ad?.title ? `«${String(ad.title).slice(0, 60)}»` : "یکی از آگهی‌هایتان";

  const res = await fetch(`https://api.telegram.org/bot${BOT_TOKEN}/sendMessage`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      chat_id: prof.telegram_id,
      text: `💬 یک پیام تازه درباره‌ی آگهی ${title} دارید.\nبرای خواندن و جواب دادن، برنامه‌ی افغان دیوار را باز کنید.`,
    }),
  });
  return json({ ok: res.ok });
});
