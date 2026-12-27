// تابع «tg-auth»: برنامه شماره‌ی کاربر را می‌فرستد و یک لینک تأیید می‌گیرد.
// تنظیمات: Verify JWT روشن بماند (پیش‌فرض).
// Secrets لازم: BOT_USERNAME  (نام ربات بدون @)
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });

// ارقام فارسی و عربی را انگلیسی می‌کند. شماره باید کد کشور داشته باشد، وگرنه رشته‌ی خالی برمی‌گردد.
function normalizePhone(raw: string): string {
  const fa = "۰۱۲۳۴۵۶۷۸۹";
  const ar = "٠١٢٣٤٥٦٧٨٩";
  let s = String(raw ?? "");
  for (let i = 0; i < 10; i++) {
    s = s.replaceAll(fa[i], String(i)).replaceAll(ar[i], String(i));
  }
  const hasPlus = s.trim().startsWith("+");
  let d = s.replace(/\D/g, "");
  if (d.startsWith("00")) d = d.slice(2);
  else if (!hasPlus && d.startsWith("0")) return ""; // شماره‌ی محلی بدون کد کشور
  if (d.length < 10 || d.length > 15) return "";
  return d;
}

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

  let body: { phone?: string } = {};
  try {
    body = await req.json();
  } catch (_) { /* بدون بدنه */ }

  const phone = normalizePhone(body.phone ?? "");
  if (!phone) {
    return json({ error: "شماره باید با کد کشور باشد، مثلاً +93700123456" }, 400);
  }

  // درخواست‌های قدیمی را پاک کن
  await admin
    .from("login_requests")
    .delete()
    .lt("created_at", new Date(Date.now() - 60 * 60 * 1000).toISOString());

  const token = crypto.randomUUID().replaceAll("-", "");
  const { error: insErr } = await admin
    .from("login_requests")
    .insert({ token, user_id: data.user.id, phone });
  if (insErr) return json({ error: insErr.message }, 500);

  return json({ token, bot: Deno.env.get("BOT_USERNAME") });
});
