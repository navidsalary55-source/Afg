import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show Supabase, SupabaseClient, FileOptions;
import 'config.dart';
import 'models.dart';

/// نگهداری آگهی‌ها.
/// اگر در config.dart آدرس و کلید Supabase باشد، آگهی‌ها روی سرور ذخیره می‌شوند
/// و برای همه دیده می‌شوند. در غیر این صورت فقط روی همین گوشی ذخیره می‌شوند.
/// پروفایل، نشان‌ها و بازدیدهای اخیر همیشه فقط روی گوشی هستند.
class AdStore extends ChangeNotifier {
  late SharedPreferences _p;
  List<Ad> ads = [];
  Set<String> favorites = {};
  Set<String> reported = {};
  String profileName = '';
  String profilePhone = '';
  List<String> recent = [];

  bool remote = false;
  String? uid;
  bool refreshFailed = false;
  String? initError;
  int unread = 0;
  Map<String, int> unreadBy = {};
  int newMessageTick = 0;
  Timer? _unreadTimer;
  String? refreshError;
  bool verified = false;

  SupabaseClient get _sb => Supabase.instance.client;

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    favorites = (_p.getStringList('favs') ?? []).toSet();
    reported = (_p.getStringList('reported') ?? []).toSet();
    profileName = _p.getString('p_name') ?? '';
    profilePhone = _p.getString('p_phone') ?? '';
    recent = _p.getStringList('recent') ?? [];

    if (Backend.enabled) await _initRemote();
    if (remote) await refreshProfile();

    if (remote) {
      final cached = _p.getString('ads_cache');
      if (cached != null) {
        try {
          ads = _decode(cached);
        } catch (_) {}
      }
      await refresh();
    } else {
      final raw = _p.getString('ads');
      if (raw == null) {
        ads = _demoAds();
        await _saveLocal();
      } else {
        ads = _decode(raw);
      }
    }
  }

  List<Ad> _decode(String raw) => (jsonDecode(raw) as List)
      .map((e) => Ad.fromJson(e as Map<String, dynamic>))
      .toList();

  Future<void> _initRemote() async {
    try {
      await Supabase.initialize(url: Backend.url, anonKey: Backend.anonKey);
      remote = true;
    } catch (e) {
      initError = 'راه‌اندازی: $e';
      return;
    }
    try {
      if (_sb.auth.currentSession == null) {
        await _sb.auth.signInAnonymously();
      }
    } catch (e) {
      initError = 'ورود بی‌نام: $e';
    }
    uid = _sb.auth.currentUser?.id;
  }

  /// دریافت تازه‌ترین آگهی‌ها از سرور
  Future<void> refresh() async {
    if (!remote) return;
    try {
      final rows = await _sb
          .from('ads')
          .select()
          .order('created_at', ascending: false)
          .limit(300);
      ads = (rows as List)
          .map((r) => Ad.fromRow(Map<String, dynamic>.from(r as Map), uid))
          .toList();
      refreshFailed = false;
      await _p.setString('ads_cache', jsonEncode(ads.map((a) => a.toJson()).toList()));
    } catch (e) {
      refreshFailed = true;
      refreshError = e.toString();
    }
    notifyListeners();
  }

  Future<void> _saveMeta() async {
    await _p.setStringList('favs', favorites.toList());
    await _p.setStringList('reported', reported.toList());
  }

  Future<void> _saveLocal() async {
    await _p.setString('ads', jsonEncode(ads.map((a) => a.toJson()).toList()));
    await _saveMeta();
  }

  // ───── چت
  bool get chatReady => remote && uid != null;

  /// گفتگوی این آگهی را برمی‌گرداند؛ اگر نبود می‌سازد.
  Future<String> openConversation(String adId) async {
    final me = uid;
    if (me == null) throw Exception('ورود به سرور انجام نشده است');
    final ex = await _sb
        .from('conversations')
        .select('id')
        .eq('ad_id', adId)
        .eq('buyer', me)
        .maybeSingle();
    if (ex != null) return ex['id'].toString();
    final row = await _sb
        .from('conversations')
        .insert({'ad_id': adId, 'buyer_name': profileName.length > 80 ? profileName.substring(0, 80) : profileName})
        .select('id')
        .single();
    return row['id'].toString();
  }

  Future<List<Conversation>> loadConversations() async {
    final rows = await _sb
        .from('conversations')
        .select('*, ads(title, images, price, currency, seller_name)')
        .order('last_at', ascending: false)
        .limit(100);
    return (rows as List)
        .map((r) => Conversation.fromRow(Map<String, dynamic>.from(r as Map)))
        .toList();
  }

  /// سقف آگهی فعال این کاربر (پیش‌فرض ۱؛ مدیر می‌تواند بیشتر کند)
  Future<int> myAdLimit() async {
    if (!remote) return 1;
    try {
      final r = await _sb.rpc('my_ad_limit');
      final n = (r as num).toInt();
      return n < 1 ? 1 : n;
    } catch (_) {
      return 1;
    }
  }

  /// آگهی را با شناسه برمی‌گرداند (اول از فهرست، بعد از سرور)
  Future<Ad?> adById(String id) async {
    for (final a in ads) {
      if (a.id == id) return a;
    }
    if (!remote) return null;
    try {
      final r = await _sb.from('ads').select().eq('id', id).maybeSingle();
      if (r == null) return null;
      return Ad.fromRow(Map<String, dynamic>.from(r as Map), uid);
    } catch (_) {
      return null;
    }
  }

  Future<List<ChatMsg>> loadMessages(String convId) async {
    final rows = await _sb
        .from('messages')
        .select()
        .eq('conversation_id', convId)
        .order('created_at', ascending: true)
        .limit(500);
    return (rows as List)
        .map((r) => ChatMsg.fromRow(Map<String, dynamic>.from(r as Map)))
        .toList();
  }

  Future<void> sendMessage(String convId, String body) async {
    await _sb.from('messages').insert({'conversation_id': convId, 'body': body});
    // خبر دادن به طرف مقابل از طریق ربات تلگرام (در صورت خطا نادیده گرفته می‌شود)
    _sb.functions
        .invoke('notify-chat', body: {'conversation_id': convId}).then((_) {}, onError: (_) {});
  }

  Future<void> markRead(String convId) async {
    final me = uid;
    if (me == null) return;
    try {
      await _sb
          .from('messages')
          .update({'read_at': DateTime.now().toUtc().toIso8601String()})
          .eq('conversation_id', convId)
          .neq('sender', me)
          .isFilter('read_at', null);
    } catch (_) {}
    await refreshUnread();
  }

  /// تعداد پیام‌های نخوانده را از سرور می‌گیرد.
  Future<void> refreshUnread() async {
    final me = uid;
    if (!remote || me == null) return;
    try {
      final rows = await _sb
          .from('messages')
          .select('conversation_id')
          .neq('sender', me)
          .isFilter('read_at', null)
          .limit(200);
      final by = <String, int>{};
      for (final r in rows as List) {
        final id = (r as Map)['conversation_id'].toString();
        by[id] = (by[id] ?? 0) + 1;
      }
      final n = by.values.fold<int>(0, (a, b) => a + b);
      final grew = n > unread;
      unread = n;
      unreadBy = by;
      if (grew) newMessageTick++;
      notifyListeners();
    } catch (_) {}
  }

  void startPolling() {
    _unreadTimer?.cancel();
    _unreadTimer = Timer.periodic(const Duration(seconds: 15), (_) => refreshUnread());
    refreshUnread();
  }

  void stopPolling() {
    _unreadTimer?.cancel();
    _unreadTimer = null;
  }

  // ───── تأیید شماره با تلگرام
  /// ثبت آگهی: در حالت سرور شماره باید تأیید شده باشد؛ در حالت محلی پروفایل کافی است.
  bool get canPost => remote ? verified : hasProfile;

  /// یک درخواست تأیید می‌سازد و لینک ربات تلگرام را برمی‌گرداند.
  Future<Uri> startTelegramVerify(String phone) async {
    final res = await _sb.functions
        .invoke('tg-auth', body: {'action': 'start', 'phone': phone});
    final data = res.data;
    if (data is! Map || data['token'] == null || data['bot'] == null) {
      throw Exception('پاسخ نامعتبر از سرور');
    }
    return Uri.parse('https://t.me/${data['bot']}?start=${data['token']}');
  }

  Future<bool> checkVerified() async {
    await refreshProfile();
    return verified;
  }

  /// وضعیت تأیید را از سرور می‌خواند.
  Future<void> refreshProfile() async {
    if (!remote) return;
    final id = uid ?? _sb.auth.currentUser?.id;
    if (id == null) return;
    try {
      final r = await _sb.from('profiles').select().eq('id', id).maybeSingle();
      if (r != null && r['verified'] == true) {
        verified = true;
        final serverName = ((r['name'] ?? '') as String).trim();
        if (profileName.isEmpty && serverName.isNotEmpty) profileName = serverName;
        profilePhone = (r['phone'] ?? '') as String;
        await _p.setString('p_name', profileName);
        await _p.setString('p_phone', profilePhone);
        notifyListeners();
      }
    } catch (_) {}
  }

  // ───── پروفایل و بازدیدها (فقط روی گوشی)
  bool get hasProfile => profileName.isNotEmpty && profilePhone.isNotEmpty;

  /// فقط نام (برای چت بدون تأیید شماره)
  Future<void> saveName(String name) async {
    profileName = name.trim();
    await _p.setString('p_name', profileName);
    notifyListeners();
  }

  /// درخواست تأیید دستی شماره (برای کسی که تلگرام ندارد): کد ۶ رقمی را برمی‌گرداند
  Future<String> requestManualVerification(String phone, String name) async {
    final r = await _sb.rpc('request_manual_verification', params: {'p_phone': phone, 'p_name': name});
    return r.toString();
  }

  /// آخرین درخواست تأیید دستیِ خود کاربر (یا null)
  Future<Map<String, dynamic>?> myManualVerification() async {
    final r = await _sb.rpc('my_manual_verification');
    if (r is Map) return Map<String, dynamic>.from(r);
    return null;
  }

  Future<void> saveProfile(String name, String phone) async {
    profileName = name.trim();
    profilePhone = en(phone).trim();
    await _p.setString('p_name', profileName);
    await _p.setString('p_phone', profilePhone);
    notifyListeners();
  }

  Future<void> logout() async {
    profileName = '';
    profilePhone = '';
    await _p.remove('p_name');
    await _p.remove('p_phone');
    notifyListeners();
  }

  void addRecent(String id) {
    recent.remove(id);
    recent.insert(0, id);
    if (recent.length > 30) recent = recent.sublist(0, 30);
    _p.setStringList('recent', recent);
  }

  Future<void> clearRecent() async {
    recent = [];
    await _p.remove('recent');
    notifyListeners();
  }

  Future<void> unhideReported() async {
    reported.clear();
    await _saveMeta();
    notifyListeners();
  }

  List<Ad> get visible => ads.where((a) => !reported.contains(a.id)).toList();
  List<Ad> get mine => ads.where((a) => a.mine).toList();
  List<Ad> get favoriteAds =>
      visible.where((a) => favorites.contains(a.id)).toList();
  bool isFav(String id) => favorites.contains(id);

  List<Ad> get recentAds {
    final byId = {for (final a in visible) a.id: a};
    return [
      for (final id in recent)
        if (byId.containsKey(id)) byId[id]!,
    ];
  }

  // ───── عکس
  /// در حالت سرور عکس را آپلود می‌کند و آدرسش را برمی‌گرداند؛
  /// در حالت محلی، آن را داخل پوشه‌ی برنامه کپی می‌کند.
  Future<String> saveImage(String srcPath) async {
    if (remote) {
      final id = uid ?? _sb.auth.currentUser?.id;
      if (id == null) throw Exception('ورود به سرور انجام نشده است');
      final bytes = await File(srcPath).readAsBytes();
      final path = '$id/${DateTime.now().microsecondsSinceEpoch}.jpg';
      await _sb.storage.from('ad-images').uploadBinary(path, bytes,
          fileOptions: const FileOptions(contentType: 'image/jpeg'));
      return _sb.storage.from('ad-images').getPublicUrl(path);
    }
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory('${dir.path}/ads');
    if (!await folder.exists()) await folder.create(recursive: true);
    final name = '${DateTime.now().microsecondsSinceEpoch}.jpg';
    final dest = await File(srcPath).copy('${folder.path}/$name');
    return dest.path;
  }

  Future<void> _deleteFiles(Iterable<String> paths) async {
    for (final p in paths) {
      try {
        if (p.startsWith('http')) {
          final i = p.indexOf('/ad-images/');
          if (remote && i >= 0) {
            await _sb.storage.from('ad-images').remove([p.substring(i + '/ad-images/'.length)]);
          }
        } else {
          await File(p).delete();
        }
      } catch (_) {}
    }
  }

  // ───── آگهی‌ها
  /// آگهی جدید را ثبت یا آگهی موجود را ویرایش می‌کند (در صورت خطا، استثنا می‌دهد).
  Future<void> upsert(Ad ad) async {
    final i = ads.indexWhere((a) => a.id == ad.id);
    if (remote) {
      if (i >= 0) {
        final removed = ads[i].images.where((p) => !ad.images.contains(p));
        await _sb.from('ads').update(ad.toRow()).eq('id', ad.id);
        await _deleteFiles(removed);
      } else {
        await _sb.from('ads').insert(ad.toRow());
      }
      await refresh();
      return;
    }
    if (i >= 0) {
      final removed = ads[i].images.where((p) => !ad.images.contains(p));
      await _deleteFiles(removed);
      ads[i] = ad;
    } else {
      ads.insert(0, ad);
    }
    await _saveLocal();
    notifyListeners();
  }

  Future<void> toggleSold(Ad ad) async {
    if (remote) {
      await _sb.from('ads').update({'sold': !ad.sold}).eq('id', ad.id);
      await refresh();
      return;
    }
    final i = ads.indexWhere((a) => a.id == ad.id);
    if (i < 0) return;
    ads[i] = ads[i].copyWith(sold: !ads[i].sold);
    await _saveLocal();
    notifyListeners();
  }

  Future<void> remove(Ad ad) async {
    favorites.remove(ad.id);
    if (remote) {
      try {
        await _sb.from('ads').delete().eq('id', ad.id);
        await _deleteFiles(ad.images);
      } catch (_) {}
      await _saveMeta();
      await refresh();
      return;
    }
    ads.removeWhere((a) => a.id == ad.id);
    await _deleteFiles(ad.images);
    await _saveLocal();
    notifyListeners();
  }

  Future<void> toggleFav(String id) async {
    if (!favorites.add(id)) favorites.remove(id);
    await _saveMeta();
    notifyListeners();
  }

  Future<void> report(String id) async {
    reported.add(id);
    await _saveMeta();
    notifyListeners();
    if (remote) {
      try {
        await _sb.from('reports').insert({'ad_id': id});
      } catch (_) {}
    }
  }

  Future<void> resetAll() async {
    if (remote) {
      try {
        if (uid != null) {
          final mineAds = ads.where((a) => a.mine).toList();
          for (final a in mineAds) {
            await _deleteFiles(a.images);
          }
          await _sb.from('ads').delete().eq('owner', uid!);
        }
      } catch (_) {}
      for (final k in ['favs', 'reported', 'p_name', 'p_phone', 'recent', 'ads_cache']) {
        await _p.remove(k);
      }
      favorites = {};
      reported = {};
      recent = [];
      profileName = '';
      profilePhone = '';
      await refresh();
      return;
    }
    for (final a in ads) {
      await _deleteFiles(a.images);
    }
    await _p.clear();
    favorites = {};
    reported = {};
    recent = [];
    profileName = '';
    profilePhone = '';
    ads = _demoAds();
    await _saveLocal();
    notifyListeners();
  }

  List<Ad> _demoAds() {
    final now = DateTime.now();
    Ad d(String id, String t, String desc, String cat, String prov, String area,
            double price, String cur, int hoursAgo,
            {Map<String, String> feat = const {}, double deposit = 0}) =>
        Ad(
          id: 'demo_$id',
          title: t,
          description: desc,
          category: cat,
          province: prov,
          area: area,
          price: price,
          currency: cur,
          phone: '',
          images: [],
          createdAt: now.subtract(Duration(hours: hoursAgo)),
          demo: true,
          features: feat,
          deposit: deposit,
        );
    return [
      d('1', 'تویوتا کرولا مدل ۲۰۱۲', 'موتر در حالت خوب، رنگ سفید، مصرف کم.',
          'موتر', 'هرات', 'جاده مزار', 9500, 'USD', 3, feat: const {
        'نوع وسیله': 'موتر سواری', 'حالت': 'استفاده‌شده', 'مدل': '2012',
        'کارکرد': '120000', 'گیربکس': 'اتومات', 'نوع سوخت': 'پطرول',
      }),
      d('2', 'سامسونگ گلکسی A54', 'یک ماه کار شده، با کارتن و چارجر.',
          'موبایل و الکترونیک', 'کابل', 'کارته چهار', 18000, 'AFN', 7,
          feat: const {'نوع': 'موبایل', 'برند': 'سامسونگ', 'حالت': 'استفاده‌شده'}),
      d('3', 'خانه دو منزله برای کرایه', 'چهار اتاق، حویلی دارد، نزدیک مرکز شهر.',
          'خانه و زمین', 'هرات', 'شهرنو', 12000, 'AFN', 26,
          deposit: 100000,
          feat: const {
            'نوع معامله': 'کرایه', 'نوع ملک': 'خانه / حویلی', 'متراژ زمین': '200',
            'متراژ بنا': '120', 'تعداد اتاق': '۴', 'سال ساخت': '1395',
            'پارکینگ': 'دارد', 'انبار': 'ندارد',
          }),
      d('4', 'سوفه شش نفره', 'کاملاً نو، چوب خوب.', 'لوازم خانه', 'قندهار',
          'شهر کهنه', 0, 'AFN', 50, feat: const {'حالت': 'نو'}),
      d('5', 'نیاز به مدیر فروش', 'برای فروشگاه موبایل در مزار شریف.',
          'کار و استخدام', 'بلخ', 'مزار شریف', 0, 'AFN', 70,
          feat: const {'نوع آگهی': 'نیازمند کارمند', 'نوع کار': 'تمام‌وقت'}),
      d('6', 'موتورسیکلت هوندا ۱۲۵', 'کم‌کارکرد، اسناد کامل.', 'موتر',
          'ننگرهار', 'جلال‌آباد', 65000, 'AFN', 90, feat: const {
        'نوع وسیله': 'موتورسایکل', 'حالت': 'استفاده‌شده', 'مدل': '2020',
        'کارکرد': '15000', 'گیربکس': 'دستی', 'نوع سوخت': 'پطرول',
      }),
    ];
  }
}

final AdStore store = AdStore();
