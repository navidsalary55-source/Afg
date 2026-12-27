import 'package:flutter/material.dart';
import 'i18n.dart' show tr, trf, digits, L, AppLang;

class LatLng {
  final double lat;
  final double lng;
  const LatLng(this.lat, this.lng);
}

/// ۳۴ ولایت افغانستان با مختصات تقریبی مرکز هر ولایت
const Map<String, List<double>> provinceCoords = {
  'کابل': [34.5553, 69.2075],
  'پروان': [35.0140, 69.1720],
  'کاپیسا': [35.0200, 69.3300],
  'پنجشیر': [35.3120, 69.5170],
  'بغلان': [35.9440, 68.7160],
  'بامیان': [34.8210, 67.8270],
  'دایکندی': [33.7230, 66.1270],
  'غور': [34.5150, 65.2480],
  'هرات': [34.3529, 62.2040],
  'بادغیس': [35.0000, 63.1280],
  'فراه': [32.3745, 62.1164],
  'نیمروز': [31.1130, 61.8860],
  'هلمند': [31.5930, 64.3600],
  'قندهار': [31.6289, 65.7372],
  'ارزگان': [32.6280, 65.8780],
  'زابل': [32.1050, 66.9080],
  'پکتیکا': [33.1431, 68.7075],
  'غزنی': [33.5500, 68.4170],
  'میدان وردک': [34.3950, 68.8670],
  'لوگر': [33.9920, 69.0190],
  'ننگرهار': [34.4265, 70.4515],
  'لغمان': [34.6710, 70.2090],
  'کنر': [34.8660, 71.1500],
  'نورستان': [35.4210, 70.9170],
  'خوست': [33.3380, 69.9200],
  'پکتیا': [33.5970, 69.2250],
  'بلخ': [36.7069, 67.1100],
  'جوزجان': [36.6680, 65.7530],
  'سرپل': [36.2170, 65.9330],
  'سمنگان': [36.2630, 68.0150],
  'فاریاب': [35.9220, 64.7830],
  'کندز': [36.7280, 68.8680],
  'تخار': [36.7360, 69.5340],
  'بدخشان': [37.1160, 70.5790],
};

final List<String> provinces = provinceCoords.keys.toList();

class Cat {
  final String name;
  final IconData icon;
  final Color color;
  const Cat(this.name, this.icon, this.color);
}

const List<Cat> categories = [
  Cat('موتر', Icons.directions_car, Color(0xFF1E88E5)),
  Cat('خانه و زمین', Icons.home_work, Color(0xFF43A047)),
  Cat('موبایل و الکترونیک', Icons.smartphone, Color(0xFF8E24AA)),
  Cat('لوازم خانه', Icons.chair, Color(0xFFF4511E)),
  Cat('لباس و وسایل شخصی', Icons.checkroom, Color(0xFFD81B60)),
  Cat('ورزش و سرگرمی', Icons.sports_soccer, Color(0xFF3949AB)),
  Cat('تجهیزات و صنعتی', Icons.construction, Color(0xFFFFB300)),
  Cat('خدمات', Icons.handyman, Color(0xFF00897B)),
  Cat('کار و استخدام', Icons.work, Color(0xFF6D4C41)),
  Cat('حیوانات', Icons.pets, Color(0xFFFB8C00)),
  Cat('سایر', Icons.category, Color(0xFF546E7A)),
];

Cat catOf(String name) {
  for (final c in categories) {
    if (c.name == name) return c;
  }
  return categories.last;
}

IconData catIcon(String name) => catOf(name).icon;

class Ad {
  final String id;
  final String title;
  final String description;
  final String category;
  final String province;
  final String area; // محله / ناحیه
  final double price; // 0 = توافقی
  final String currency; // AFN | USD
  final String phone;
  final String sellerName;
  final List<String> images;
  final DateTime createdAt;
  final double? lat;
  final double? lng;
  final bool mine;
  final bool demo;
  final bool sold;
  final double deposit; // پیش‌پرداخت (برای کرایه)
  final Map<String, String> features;

  Ad({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.province,
    this.area = '',
    required this.price,
    required this.currency,
    required this.phone,
    this.sellerName = '',
    required this.images,
    required this.createdAt,
    this.lat,
    this.lng,
    this.mine = false,
    this.demo = false,
    this.sold = false,
    this.deposit = 0,
    this.features = const {},
  });

  LatLng? get exactPos => (lat != null && lng != null) ? LatLng(lat!, lng!) : null;

  LatLng get approxPos {
    final e = exactPos;
    if (e != null) return e;
    final c = provinceCoords[province] ?? const [34.5553, 69.2075];
    return LatLng(c[0], c[1]);
  }

  Ad copyWith({bool? sold}) => Ad(
        id: id,
        title: title,
        description: description,
        category: category,
        province: province,
        area: area,
        price: price,
        currency: currency,
        phone: phone,
        sellerName: sellerName,
        images: images,
        createdAt: createdAt,
        lat: lat,
        lng: lng,
        mine: mine,
        demo: demo,
        sold: sold ?? this.sold,
        deposit: deposit,
        features: features,
      );

  /// ساخت آگهی از یک ردیف دیتابیس سرور
  factory Ad.fromRow(Map<String, dynamic> r, String? uid) => Ad(
        id: r['id'].toString(),
        title: (r['title'] ?? '') as String,
        description: (r['description'] ?? '') as String,
        category: (r['category'] ?? 'سایر') as String,
        province: (r['province'] ?? 'کابل') as String,
        area: (r['area'] ?? '') as String,
        price: ((r['price'] ?? 0) as num).toDouble(),
        deposit: ((r['deposit'] ?? 0) as num).toDouble(),
        currency: (r['currency'] ?? 'AFN') as String,
        phone: (r['phone'] ?? '') as String,
        sellerName: (r['seller_name'] ?? '') as String,
        images: ((r['images'] ?? []) as List).map((e) => e.toString()).toList(),
        createdAt: DateTime.parse(r['created_at'] as String).toLocal(),
        lat: (r['lat'] as num?)?.toDouble(),
        lng: (r['lng'] as num?)?.toDouble(),
        mine: uid != null && r['owner'] == uid,
        sold: (r['sold'] ?? false) as bool,
        features: ((r['features'] ?? {}) as Map)
            .map((k, v) => MapEntry(k.toString(), v.toString())),
      );

  /// ردیفی که برای ثبت یا ویرایش به سرور فرستاده می‌شود
  Map<String, dynamic> toRow() => {
        'title': title,
        'description': description,
        'category': category,
        'province': province,
        'area': area,
        'price': price,
        'deposit': deposit,
        'currency': currency,
        'phone': phone,
        'seller_name': sellerName,
        'images': images,
        'lat': lat,
        'lng': lng,
        'sold': sold,
        'features': features,
      };

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'description': description,
        'category': category,
        'province': province,
        'area': area,
        'price': price,
        'currency': currency,
        'phone': phone,
        'sellerName': sellerName,
        'images': images,
        'createdAt': createdAt.toIso8601String(),
        'lat': lat,
        'lng': lng,
        'mine': mine,
        'demo': demo,
        'sold': sold,
        'deposit': deposit,
        'features': features,
      };

  factory Ad.fromJson(Map<String, dynamic> j) => Ad(
        id: j['id'] as String,
        title: j['title'] as String,
        description: (j['description'] ?? '') as String,
        category: (j['category'] ?? 'سایر') as String,
        province: (j['province'] ?? j['city'] ?? 'کابل') as String,
        area: (j['area'] ?? '') as String,
        price: ((j['price'] ?? 0) as num).toDouble(),
        currency: (j['currency'] ?? 'AFN') as String,
        phone: (j['phone'] ?? '') as String,
        sellerName: (j['sellerName'] ?? '') as String,
        images: ((j['images'] ?? []) as List).map((e) => e.toString()).toList(),
        createdAt: DateTime.parse(j['createdAt'] as String),
        lat: (j['lat'] as num?)?.toDouble(),
        lng: (j['lng'] as num?)?.toDouble(),
        mine: (j['mine'] ?? false) as bool,
        demo: (j['demo'] ?? false) as bool,
        sold: (j['sold'] ?? false) as bool,
        deposit: ((j['deposit'] ?? 0) as num).toDouble(),
        features: ((j['features'] ?? {}) as Map)
            .map((k, v) => MapEntry(k.toString(), v.toString())),
      );
}

/// ارقام را به سبک ارقام زبان فعلی درمی‌آورد (برای نمایش)
String fa(Object v) => digits(v.toString());

/// ارقام فارسی و عربی ← انگلیسی (برای ورودی کاربر)
String en(String s) {
  const fr = '۰۱۲۳۴۵۶۷۸۹';
  const ar = '٠١٢٣٤٥٦٧٨٩';
  for (var i = 0; i < 10; i++) {
    s = s.replaceAll(fr[i], '$i').replaceAll(ar[i], '$i');
  }
  return s;
}

String money(double p, String cur) {
  if (p <= 0) return tr('توافقی');
  final s = p.round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(L.i.thousands);
    b.write(s[i]);
  }
  return '${fa(b.toString())} ${tr(cur == 'USD' ? 'دالر' : 'افغانی')}';
}

String ago(DateTime d) {
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 60) return tr('چند دقیقه پیش');
  if (diff.inHours < 24) return trf('{0} ساعت پیش', [fa(diff.inHours)]);
  if (diff.inDays == 1) return tr('دیروز');
  return trf('{0} روز پیش', [fa(diff.inDays)]);
}

String waNumber(String p) {
  final d = en(p).replaceAll(RegExp(r'[^0-9+]'), '');
  if (d.startsWith('+')) return d.substring(1);
  if (d.startsWith('00')) return d.substring(2);
  if (d.startsWith('0')) return '93${d.substring(1)}';
  return d;
}

String placeText(Ad a) => a.area.trim().isEmpty
    ? tr(a.province)
    : '${tr(a.province)}${L.i.comma}${a.area.trim()}';


// ───────────────────────── ویژگی‌های هر دسته

class Feat {
  final String key;
  final String label;
  final List<String>? choices; // null = ورودی آزاد
  final bool numeric;
  final String? unit;
  final bool required;
  final Map<String, List<String>>? hideWhen;
  const Feat(
    this.key,
    this.label, {
    this.choices,
    this.numeric = false,
    this.unit,
    this.required = true,
    this.hideWhen,
  });
}

const List<String> _yesNo = ['دارد', 'ندارد'];
const List<String> _cond = ['نو', 'استفاده‌شده'];

const Map<String, List<Feat>> categoryFeatures = {
  'خانه و زمین': [
    Feat('نوع معامله', 'نوع معامله', choices: ['فروش', 'کرایه', 'گروی']),
    Feat('نوع ملک', 'نوع ملک',
        choices: ['خانه / حویلی', 'آپارتمان', 'دوکان', 'زمین']),
    Feat('متراژ زمین', 'متراژ زمین (متر مربع)', numeric: true, unit: 'متر مربع'),
    Feat('متراژ بنا', 'متراژ بنا (متر مربع)',
        numeric: true, unit: 'متر مربع', hideWhen: {'نوع ملک': ['زمین']}),
    Feat('تعداد اتاق', 'تعداد اتاق',
        choices: ['بدون اتاق', '۱', '۲', '۳', '۴', '۵', '۶ و بیشتر'],
        hideWhen: {'نوع ملک': ['زمین']}),
    Feat('سال ساخت', 'سال ساخت', numeric: true, hideWhen: {'نوع ملک': ['زمین']}),
    Feat('پارکینگ', 'پارکینگ', choices: _yesNo, hideWhen: {'نوع ملک': ['زمین']}),
    Feat('انبار', 'انبار', choices: _yesNo, hideWhen: {'نوع ملک': ['زمین']}),
  ],
  'موتر': [
    Feat('نوع وسیله', 'نوع وسیله',
        choices: ['موتر سواری', 'موتر سنگین', 'موتورسایکل', 'بایسکل']),
    Feat('حالت', 'حالت', choices: _cond),
    Feat('مدل', 'مدل (سال ساخت)', numeric: true, hideWhen: {'نوع وسیله': ['بایسکل']}),
    Feat('کارکرد', 'کارکرد (کیلومتر)',
        numeric: true, unit: 'کیلومتر', hideWhen: {'نوع وسیله': ['بایسکل']}),
    Feat('گیربکس', 'گیربکس',
        choices: ['دستی', 'اتومات'], hideWhen: {'نوع وسیله': ['بایسکل']}),
    Feat('نوع سوخت', 'نوع سوخت',
        choices: ['پطرول', 'دیزل', 'گاز', 'برقی / هایبرید'],
        hideWhen: {'نوع وسیله': ['بایسکل']}),
  ],
  'موبایل و الکترونیک': [
    Feat('نوع', 'نوع', choices: ['موبایل', 'لپ‌تاپ / کمپیوتر', 'تلویزیون', 'سایر']),
    Feat('برند', 'برند'),
    Feat('حالت', 'حالت', choices: _cond),
  ],
  'لوازم خانه': [Feat('حالت', 'حالت', choices: _cond)],
  'لباس و وسایل شخصی': [Feat('حالت', 'حالت', choices: _cond)],
  'ورزش و سرگرمی': [Feat('حالت', 'حالت', choices: _cond)],
  'تجهیزات و صنعتی': [Feat('حالت', 'حالت', choices: _cond)],
  'کار و استخدام': [
    Feat('نوع آگهی', 'نوع آگهی', choices: ['نیازمند کارمند', 'کارجو']),
    Feat('نوع کار', 'نوع کار', choices: ['تمام‌وقت', 'پاره‌وقت', 'قراردادی']),
  ],
  'حیوانات': [
    Feat('نوع حیوان', 'نوع حیوان',
        choices: ['گوسفند و بز', 'گاو', 'اسپ', 'مرغ و پرنده', 'سگ و گربه', 'سایر']),
  ],
};

/// ویژگی‌هایی که با مقدارهای فعلی باید نشان داده شوند
List<Feat> visibleFeats(String? cat, Map<String, String> vals) {
  final all = categoryFeatures[cat] ?? const <Feat>[];
  return all.where((f) {
    final h = f.hideWhen;
    if (h == null) return true;
    for (final e in h.entries) {
      if (e.value.contains(vals[e.key])) return false;
    }
    return true;
  }).toList();
}

String featText(Feat f, String v) {
  if (f.choices == null && f.numeric) {
    return '${fa(v)}${f.unit != null ? ' ${tr(f.unit!)}' : ''}';
  }
  return v;
}

bool isRentType(String? cat, Map<String, String> f) =>
    cat == 'خانه و زمین' && f['نوع معامله'] == 'کرایه';

bool isRent(Ad a) => isRentType(a.category, a.features);

/// قیمت کوتاه برای کارت آگهی
String priceLabel(Ad a) {
  if (isRent(a)) {
    return a.price > 0 ? trf('کرایه {0}', [money(a.price, a.currency)]) : tr('کرایه توافقی');
  }
  if (a.category == 'کار و استخدام') {
    return a.price > 0 ? trf('معاش {0}', [money(a.price, a.currency)]) : tr('معاش توافقی');
  }
  return money(a.price, a.currency);
}


// ───────────────────────── چت

class Conversation {
  final String id;
  final String adId;
  final String buyer;
  final String seller;
  final String lastMessage;
  final DateTime lastAt;
  final String adTitle;
  final String? adImage;
  final double adPrice;
  final String adCurrency;
  final String sellerName;
  final String buyerName;
  Conversation({
    required this.id,
    required this.adId,
    required this.buyer,
    required this.seller,
    required this.lastMessage,
    required this.lastAt,
    required this.adTitle,
    this.adImage,
    this.adPrice = 0,
    this.adCurrency = 'AFN',
    this.sellerName = '',
    this.buyerName = '',
  });

  factory Conversation.fromRow(Map<String, dynamic> r) {
    final ad = r['ads'];
    var title = 'آگهی حذف‌شده';
    String? img;
    var price = 0.0;
    var cur = 'AFN';
    var seller = '';
    if (ad is Map) {
      title = (ad['title'] ?? title).toString();
      price = ((ad['price'] ?? 0) as num).toDouble();
      cur = (ad['currency'] ?? 'AFN').toString();
      seller = (ad['seller_name'] ?? '').toString();
      final imgs = ad['images'];
      if (imgs is List && imgs.isNotEmpty) img = imgs.first.toString();
    }
    return Conversation(
      id: r['id'].toString(),
      adId: r['ad_id'].toString(),
      buyer: r['buyer'].toString(),
      seller: r['seller'].toString(),
      lastMessage: (r['last_message'] ?? '').toString(),
      lastAt: DateTime.parse(r['last_at'] as String).toLocal(),
      adTitle: title,
      adImage: img,
      adPrice: price,
      adCurrency: cur,
      sellerName: seller,
      buyerName: (r['buyer_name'] ?? '').toString(),
    );
  }
}

class ChatMsg {
  final int id;
  final String sender;
  final String body;
  final DateTime at;
  final bool read;
  ChatMsg(this.id, this.sender, this.body, this.at, this.read);

  factory ChatMsg.fromRow(Map<String, dynamic> r) => ChatMsg(
        (r['id'] as num).toInt(),
        r['sender'].toString(),
        (r['body'] ?? '').toString(),
        DateTime.parse(r['created_at'] as String).toLocal(),
        r['read_at'] != null,
      );
}

String clock(DateTime d) =>
    '${fa(d.hour.toString().padLeft(2, '0'))}:${fa(d.minute.toString().padLeft(2, '0'))}';


/// شماره باید کد کشور داشته باشد (مثل +93700123456 یا 93700123456).
/// اگر شماره‌ی محلی (مثل 0700123456) یا ناقص باشد، رشته‌ی خالی برمی‌گرداند.
String normPhone(String raw) {
  final s = en(raw).trim();
  final hasPlus = s.startsWith('+');
  var d = s.replaceAll(RegExp(r'[^0-9]'), '');
  if (d.startsWith('00')) {
    d = d.substring(2);
  } else if (!hasPlus && d.startsWith('0')) {
    return '';
  }
  if (d.length < 10 || d.length > 15) return '';
  return d;
}


// ───────────────────────── کشورها و کد شماره

class Country {
  final String name;
  final String dial;
  final String flag;
  const Country(this.name, this.dial, this.flag);
}

const List<Country> countries = [
  Country('افغانستان', '93', '🇦🇫'),
  Country('ایران', '98', '🇮🇷'),
  Country('پاکستان', '92', '🇵🇰'),
  Country('تاجیکستان', '992', '🇹🇯'),
  Country('ازبکستان', '998', '🇺🇿'),
  Country('ترکمنستان', '993', '🇹🇲'),
  Country('قرقیزستان', '996', '🇰🇬'),
  Country('قزاقستان', '7', '🇰🇿'),
  Country('روسیه', '7', '🇷🇺'),
  Country('هند', '91', '🇮🇳'),
  Country('ترکیه', '90', '🇹🇷'),
  Country('امارات', '971', '🇦🇪'),
  Country('عربستان سعودی', '966', '🇸🇦'),
  Country('قطر', '974', '🇶🇦'),
  Country('کویت', '965', '🇰🇼'),
  Country('عمان', '968', '🇴🇲'),
  Country('بحرین', '973', '🇧🇭'),
  Country('آذربایجان', '994', '🇦🇿'),
  Country('آلمان', '49', '🇩🇪'),
  Country('بریتانیا', '44', '🇬🇧'),
  Country('آمریکا و کانادا', '1', '🇺🇸'),
  Country('فرانسه', '33', '🇫🇷'),
  Country('هلند', '31', '🇳🇱'),
  Country('بلژیک', '32', '🇧🇪'),
  Country('سوئد', '46', '🇸🇪'),
  Country('نروژ', '47', '🇳🇴'),
  Country('دانمارک', '45', '🇩🇰'),
  Country('فنلاند', '358', '🇫🇮'),
  Country('اتریش', '43', '🇦🇹'),
  Country('سوئیس', '41', '🇨🇭'),
  Country('ایتالیا', '39', '🇮🇹'),
  Country('اسپانیا', '34', '🇪🇸'),
  Country('یونان', '30', '🇬🇷'),
  Country('ایرلند', '353', '🇮🇪'),
  Country('استرالیا', '61', '🇦🇺'),
  Country('چین', '86', '🇨🇳'),
  Country('ژاپن', '81', '🇯🇵'),
  Country('کوریای جنوبی', '82', '🇰🇷'),
];

/// کد کشور و شماره‌ی محلی را به شماره‌ی کامل (فقط رقم، با کد کشور) تبدیل می‌کند.
/// اگر کاربر خودش + یا 00 بنویسد، همان را شماره‌ی کامل می‌گیرد. اگر نامعتبر بود، رشته‌ی خالی.
String composePhone(String dial, String local) {
  final s = en(local).trim();
  if (s.startsWith('+') || s.startsWith('00')) return normPhone(s);
  var d = s.replaceAll(RegExp(r'[^0-9]'), '');
  if (d.startsWith('0')) d = d.substring(1);
  return normPhone('+$dial$d');
}


// ───────────────────────── تاریخ شمسی (ماه‌های افغانی)

const List<String> _afMonths = [
  'حمل', 'ثور', 'جوزا', 'سرطان', 'اسد', 'سنبله',
  'میزان', 'عقرب', 'قوس', 'جدی', 'دلو', 'حوت',
];

/// تبدیل تاریخ میلادی به شمسی: [سال، ماه، روز]
List<int> toJalali(DateTime d) {
  const gdm = [0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334];
  final gy = d.year, gm = d.month, gd = d.day;
  final gy2 = gm > 2 ? gy + 1 : gy;
  var days = 355666 +
      (365 * gy) +
      ((gy2 + 3) ~/ 4) -
      ((gy2 + 99) ~/ 100) +
      ((gy2 + 399) ~/ 400) +
      gd +
      gdm[gm - 1];
  var jy = -1595 + (33 * (days ~/ 12053));
  days %= 12053;
  jy += 4 * (days ~/ 1461);
  days %= 1461;
  if (days > 365) {
    jy += (days - 1) ~/ 365;
    days = (days - 1) % 365;
  }
  final jm = days < 186 ? 1 + days ~/ 31 : 7 + (days - 186) ~/ 30;
  final jd = 1 + (days < 186 ? days % 31 : (days - 186) % 30);
  return [jy, jm, jd];
}

const List<String> _psMonths = [
  'وری', 'غویی', 'غبرګولی', 'چنګاښ', 'زمری', 'وږی',
  'تله', 'لړم', 'لیندۍ', 'مرغومی', 'سلواغه', 'کب',
];

String jalaliText(DateTime d) {
  final lang = L.i.lang;
  if (lang == AppLang.en || lang == AppLang.ar) {
    return digits('${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}');
  }
  final j = toJalali(d);
  final months = lang == AppLang.ps ? _psMonths : _afMonths;
  return '${fa(j[2])} ${months[j[1] - 1]} ${fa(j[0])}';
}

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String dayLabel(DateTime d) {
  final now = DateTime.now();
  if (sameDay(d, now)) return tr('امروز');
  if (sameDay(d, now.subtract(const Duration(days: 1)))) return tr('دیروز');
  return jalaliText(d);
}
