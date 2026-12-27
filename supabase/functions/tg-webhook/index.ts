// تابع «tg-webhook»: تلگرام پیام‌های ربات را به این تابع می‌فرستد.
// تنظیمات: حتماً گزینه‌ی Verify JWT را خاموش کن (تلگرام JWT نمی‌فرستد).
// Secrets لازم: BOT_TOKEN, WEBHOOK_SECRET
import { createClient } from "npm:@supabase/supabase-js@2";

const BOT_TOKEN = Deno.env.get("BOT_TOKEN")!;
const WEBHOOK_SECRET = Deno.env.get("WEBHOOK_SECRET")!;

const admin = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  { auth: { persistSession: false } },
);

async function send(chatId: number, text: string, extra: Record<string, unknown> = {}) {
  await fetch(`https://api.telegram.org/bot${BOT_TOKEN}/sendMessage`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ chat_id: chatId, text, ...extra }),
  });
}

const ok = () => new Response("ok");

// شماره‌ی تلگرام همیشه کد کشور دارد؛ فقط رقم‌ها را نگه می‌داریم
function normalizePhone(raw: string): string {
  let d = String(raw ?? "").replace(/\D/g, "");
  if (d.startsWith("00")) d = d.slice(2);
  return d;
}
const since = () => new Date(Date.now() - 15 * 60 * 1000).toISOString();

Deno.serve(async (req) => {
  // فقط درخواست‌هایی که رمز وب‌هوک را دارند (یعنی از طرف تلگرام‌اند)
  if (req.headers.get("x-telegram-bot-api-secret-token") !== WEBHOOK_SECRET) {
    return new Response("forbidden", { status: 403 });
  }

  try {
    const update = await req.json();
    const msg = update.message;
    if (!msg || msg.chat?.type !== "private") return ok();

    const chatId: number = msg.chat.id;
    const from = msg.from;
    const text: string = msg.text ?? "";

    // ───── مرحله ۱: /start TOKEN
    if (text.startsWith("/start")) {
      const token = text.split(/\s+/)[1] ?? "";
      if (!/^[a-f0-9]{32}$/.test(token)) {
        await send(chatId, "برای تأیید شماره، از داخل برنامه‌ی افغان دیوار روی «تأیید با تلگرام» بزنید.");
        return ok();
      }
      const { data: row } = await admin
        .from("login_requests")
        .select("token, phone")
        .eq("token", token)
        .eq("done", false)
        .gt("created_at", since())
        .maybeSingle();
      if (!row) {
        await send(chatId, "این لینک منقضی شده است. دوباره از برنامه شروع کنید.");
        return ok();
      }
      await admin.from("login_requests").update({ telegram_id: from.id }).eq("token", token);
      const typed = row.phone ? `\u200e+${row.phone}` : "";
      await send(chatId, `برای تأیید شماره‌ی ${typed} دکمه‌ی زیر را بزنید 👇`, {
        reply_markup: {
          keyboard: [[{ text: "📱 ارسال شماره‌ی من", request_contact: true }]],
          resize_keyboard: true,
          one_time_keyboard: true,
        },
      });
      return ok();
    }

    // ───── مرحله ۲: کاربر شماره‌اش را با دکمه فرستاده
    if (msg.contact) {
      // باید شماره‌ی خود فرستنده باشد، نه مخاطب دیگری
      if (msg.contact.user_id !== from.id) {
        await send(chatId, "لطفاً فقط با دکمه‌ی «ارسال شماره‌ی من» شماره‌ی خودتان را بفرستید.");
        return ok();
      }

      const { data: reqRow } = await admin
        .from("login_requests")
        .select("token, user_id, phone")
        .eq("telegram_id", from.id)
        .eq("done", false)
        .gt("created_at", since())
        .order("created_at", { ascending: false })
        .limit(1)
        .maybeSingle();
      if (!reqRow) {
        await send(chatId, "ابتدا از داخل برنامه روی «تأیید با تلگرام» بزنید.");
        return ok();
      }

      // شماره‌ی تلگرام باید با شماره‌ای که در برنامه نوشته شده یکی باشد
      const tgPhone = normalizePhone(msg.contact.phone_number ?? "");
      if (reqRow.phone && reqRow.phone !== tgPhone) {
        await send(
          chatId,
          `شماره‌ی تلگرام شما (\u200e+${tgPhone}) با شماره‌ای که در برنامه نوشتید (\u200e+${reqRow.phone}) یکی نیست.\n` +
            "در برنامه شماره‌ی تلگرام خودتان را بنویسید و دوباره شروع کنید.",
        );
        return ok();
      }

      const digits = String(msg.contact.phone_number ?? "").replace(/\D/g, "");
      if (digits.length < 9 || digits.length > 15) {
        await send(chatId, "شماره‌ی معتبر دریافت نشد.");
        return ok();
      }
      const phone = "+" + digits;
      const name = [from.first_name, from.last_name].filter(Boolean).join(" ");
      const uid: string = reqRow.user_id;

      // اگر این شماره قبلاً به حساب دیگری (مثلاً گوشی قبلی) وصل بوده، آگهی‌ها به حساب جدید منتقل می‌شود
      const { data: existing } = await admin
        .from("profiles")
        .select("id")
        .eq("phone", phone)
        .maybeSingle();
      if (existing && existing.id !== uid) {
        await admin.from("ads").update({ owner: uid }).eq("owner", existing.id);
        await admin.from("profiles").delete().eq("id", existing.id);
      }

      const { error: upErr } = await admin.from("profiles").upsert({
        id: uid,
        phone,
        name,
        telegram_id: from.id,
        verified: true,
        verified_at: new Date().toISOString(),
      });
      if (upErr) {
        console.error(upErr.message);
        await send(chatId, "مشکلی پیش آمد. کمی بعد دوباره امتحان کنید.");
        return ok();
      }

      await admin.from("login_requests").update({ done: true }).eq("token", reqRow.token);
      await send(chatId, "✅ شماره‌ی شما تأیید شد. به برنامه‌ی افغان دیوار برگردید.", {
        reply_markup: { remove_keyboard: true },
      });
      return ok();
    }

    return ok();
  } catch (e) {
    console.error(String(e));
    return ok(); // همیشه ۲۰۰ برگردان تا تلگرام درخواست را بی‌پایان تکرار نکند
  }
});
