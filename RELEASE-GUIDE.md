# امضای نسخه‌ی نهایی (برای انتشار در بازار، مایکت و سایت)

APK که تا حالا ساخته می‌شد با «کلید آزمایشی» امضا می‌شد و برای انتشار مناسب نبود.
برای انتشار باید با کلید خودت امضا شود. این کار فقط یک بار انجام می‌شود.

## ۱) ساختن کلید (فقط یک بار)
1. در GitHub ریپازیتوری اپ را باز کن: **Actions ← Create signing key (run ONCE) ← Run workflow**.
2. بعد از تیک سبز، صفحه‌ی همان اجرا را باز کن. پایین صفحه در بخش **Artifacts** فایل `signing-key` را دانلود کن (فقط یک روز می‌ماند).
3. زیپ را روی کامپیوتر باز کن. سه فایل دارد: `release.jks`، `ANDROID_KEYSTORE_BASE64.txt` و `credentials.txt`.
4. **همین الان از هر سه فایل پشتیبان بگیر** (فلش و یک جای امن دیگر). اگر کلید یا رمزش گم شود، دیگر نمی‌توانی اپ را با همان امضا آپدیت کنی.

## ۲) ساختن چهار Secret
**Settings ← Secrets and variables ← Actions ← New repository secret**:

| نام | مقدار |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | کل متن فایل `ANDROID_KEYSTORE_BASE64.txt` (یک خط بلند، بدون فاصله و Enter اضافه) |
| `ANDROID_KEYSTORE_PASSWORD` | مقدار بعد از `=` در `credentials.txt` |
| `ANDROID_KEY_PASSWORD` | مقدار بعد از `=` در `credentials.txt` (همان رمز) |
| `ANDROID_KEY_ALIAS` | `afghandivar` |

بعد از ساختن Secretها، artifact را از صفحه‌ی Actions حذف کن (سه‌نقطه ← Delete artifact).
**workflow ساختن کلید را دوباره اجرا نکن.** هر بار یک کلید تازه می‌سازد که با قبلی فرق دارد.

## ۳) ساختن APK امضاشده
**Actions ← Build Android APK ← Run workflow.**
- در لاگ، مرحله‌ی «Show APK signature» باید `CN=Afghan Divar` را نشان بدهد. اگر `Android Debug` دیدی، یعنی Secretها درست خوانده نشده‌اند.
- فایل در Artifacts با نام `afghan-divar-<نسخه>-build<شماره>.apk` است.
- شماره‌ی ساخت (versionCode) خودکار با هر اجرا بیشتر می‌شود؛ بازار و مایکت برای آپدیت همین را می‌خواهند.
- برای فایل `.aab` (گوگل‌پلی) موقع Run workflow گزینه‌ی `build_aab` را بزن.

## نکته‌ها
- نسخه‌ی امضاشده روی نسخه‌ی قبلی (امضا با کلید آزمایشی) نصب نمی‌شود. اول اپ قبلی را پاک کن.
- همیشه باید با همین کلید امضا کنی. اگر گم شود، باید اپ را با نام بسته‌ی دیگری منتشر کنی.
- فایل `credentials.txt` و `release.jks` را به کسی نده و جایی منتشر نکن.
