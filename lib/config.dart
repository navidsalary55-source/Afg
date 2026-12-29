/// اتصال به سرور (Supabase).
///
/// دو راه برای دادن آدرس و کلید:
///  ۱) همین‌جا در urlFallback و keyFallback بنویسید (کلید anon/publishable عمومی است و مشکلی ندارد).
///  ۲) در GitHub: Settings ← Secrets and variables ← Actions، دو secret با نام
///     SUPABASE_URL و SUPABASE_ANON_KEY بسازید.
/// هرگز کلید service_role را داخل برنامه نگذارید.
///
/// اگر هر دو خالی باشند، برنامه بدون سرور (فقط روی گوشی) کار می‌کند.
class Backend {
  static const String _urlDef = String.fromEnvironment('SUPABASE_URL');
  static const String _keyDef = String.fromEnvironment('SUPABASE_ANON_KEY');

  static const String urlFallback = '';
  static const String keyFallback = '';

  static String get url => _urlDef.isNotEmpty ? _urlDef : urlFallback;
  static String get anonKey => _keyDef.isNotEmpty ? _keyDef : keyFallback;
  static bool get enabled => url.isNotEmpty && anonKey.isNotEmpty;
}
