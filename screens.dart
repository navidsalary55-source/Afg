import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as mat show Text;
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'config.dart';
import 'i18n.dart';
import 'legal.dart';
import 'location.dart';
import 'models.dart';
import 'store.dart';

const Color kBrand = Color(0xFF0B6E7F);

/// صفحه‌ی حریم خصوصی یا شرایط استفاده را داخل خود برنامه باز می‌کند.
void openLegal(BuildContext context, bool privacy) {
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => privacy
          ? const LegalPage(title: 'حریم خصوصی', sections: privacySections)
          : const LegalPage(title: 'شرایط استفاده', sections: termsSections),
    ),
  );
}

void snack(BuildContext c, String m) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

Future<void> openUri(BuildContext context, Uri uri) async {
  try {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) snack(context, 'باز کردن ممکن نشد');
  } catch (_) {
    if (context.mounted) snack(context, 'باز کردن ممکن نشد');
  }
}

OutlineInputBorder _border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: c, width: w),
    );

InputDecoration dec(String? label,
        {String? hint, Widget? suffix, bool required = false}) =>
    InputDecoration(
      labelText: (required || label == null) ? null : tr(label),
      label: (required && label != null)
          ? Text.rich(TextSpan(text: label, children: const [
              TextSpan(text: ' *', style: TextStyle(color: Colors.red)),
            ]))
          : null,
      hintText: hint == null ? null : tr(hint),
      suffixIcon: suffix,
      filled: true,
      fillColor: Colors.white,
      border: _border(const Color(0xFFD9E0E4)),
      enabledBorder: _border(const Color(0xFFD9E0E4)),
      focusedBorder: _border(kBrand, 1.6),
      errorBorder: _border(Colors.redAccent),
      focusedErrorBorder: _border(Colors.redAccent, 1.6),
    );

/// لینک ربات تلگرام را اول مستقیم در خود برنامه‌ی تلگرام باز می‌کند (بدون مرورگر)؛
/// اگر نشد، همان لینک t.me را در مرورگر باز می‌کند.
Future<bool> openTelegramLink(Uri web) async {
  try {
    final bot = web.pathSegments.isNotEmpty ? web.pathSegments.first : '';
    final start = web.queryParameters['start'];
    if (bot.isNotEmpty) {
      final tg = Uri.parse('tg://resolve?domain=$bot${start != null ? '&start=$start' : ''}');
      if (await launchUrl(tg, mode: LaunchMode.externalApplication)) return true;
    }
  } catch (_) {}
  return launchUrl(web, mode: LaunchMode.externalApplication);
}

// ───────────────────────── انتخاب ولایت

Future<String?> pickProvince(BuildContext context,
    {String? current, bool withAll = false}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => _ProvinceSheet(current: current, withAll: withAll),
  );
}

class _ProvinceSheet extends StatefulWidget {
  final String? current;
  final bool withAll;
  const _ProvinceSheet({this.current, required this.withAll});
  @override
  State<_ProvinceSheet> createState() => _ProvinceSheetState();
}

class _ProvinceSheetState extends State<_ProvinceSheet> {
  String q = '';

  @override
  Widget build(BuildContext context) {
    final items = <String>[
      if (widget.withAll) 'همه',
      ...provinces.where((p) => q.isEmpty || p.contains(q.trim())),
    ];
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.72,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              onChanged: (v) => setState(() => q = v),
              decoration: dec('جستجوی ولایت').copyWith(prefixIcon: const Icon(Icons.search)),
            ),
          ),
          Expanded(
            child: ListView(children: [
              for (final p in items)
                ListTile(
                  leading: Icon(p == 'همه' ? Icons.public : Icons.place_outlined),
                  title: Text(p == 'همه' ? 'همه ولایت‌ها' : p),
                  trailing: p == widget.current ? const Icon(Icons.check, color: kBrand) : null,
                  onTap: () => Navigator.pop(context, p),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

// ───────────────────────── تصویر و کارت آگهی

class AdImage extends StatelessWidget {
  final Ad ad;
  final String? path;
  const AdImage({super.key, required this.ad, this.path});

  @override
  Widget build(BuildContext context) {
    final c = catOf(ad.category);
    final placeholder = Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [c.color.withAlpha(40), c.color.withAlpha(90)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
      ),
      child: Center(child: Icon(c.icon, size: 44, color: c.color)),
    );
    final p = path ?? (ad.images.isNotEmpty ? ad.images.first : null);
    if (p == null) return placeholder;
    if (p.startsWith('http')) {
      return Image.network(p,
          fit: BoxFit.cover,
          loadingBuilder: (c, child, prog) => prog == null ? child : placeholder,
          errorBuilder: (_, __, ___) => placeholder);
    }
    return Image.file(File(p),
        fit: BoxFit.cover, errorBuilder: (_, __, ___) => placeholder);
  }
}

class AdTile extends StatelessWidget {
  final Ad ad;
  final double? km;
  final Widget? trailing;
  const AdTile({super.key, required this.ad, this.km, this.trailing});

  @override
  Widget build(BuildContext context) {
    final info = '${placeText(ad)}  •  ${ago(ad.createdAt)}'
        '${km != null ? '  •  ${kmText(km!)}' : ''}';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          store.addRecent(ad.id);
          Navigator.push(
              context, MaterialPageRoute(builder: (_) => AdDetailPage(ad: ad)));
        },
        child: SizedBox(
          height: 124,
          child: Row(
            children: [
              SizedBox(
                width: 124,
                child: Stack(fit: StackFit.expand, children: [
                  AdImage(ad: ad),
                  if (ad.sold)
                    Container(
                      color: Colors.black54,
                      alignment: Alignment.center,
                      child: const Text('فروخته شد',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    ),
                ]),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      mat.Text(ad.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                      Row(children: [
                        Flexible(
                          child: Text(priceLabel(ad),
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: kBrand, fontWeight: FontWeight.w700)),
                        ),
                        if (ad.demo)
                          Container(
                            margin: const EdgeInsets.only(right: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                                color: Colors.orange.shade100,
                                borderRadius: BorderRadius.circular(6)),
                            child: Text('نمونه',
                                style: TextStyle(fontSize: 10, color: Colors.orange.shade900)),
                          ),
                      ]),
                      Text(info,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600)),
                    ],
                  ),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String text;
  const EmptyState({super.key, required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 60, color: Colors.grey.shade400),
            const SizedBox(height: 12),
            Text(text,
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade600, height: 1.7)),
          ]),
        ),
      );
}

class CatBubble extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final bool selected;
  final VoidCallback onTap;
  const CatBubble({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: SizedBox(
          width: 74,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: selected ? color : color.withAlpha(34),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(icon, color: selected ? Colors.white : color),
            ),
            const SizedBox(height: 6),
            Text(label,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 11, fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
          ]),
        ),
      );
}

// ───────────────────────── صفحه اصلی

enum Sort { newest, cheapest, expensive, nearest }

const Map<Sort, String> sortLabels = {
  Sort.newest: 'جدیدترین',
  Sort.cheapest: 'ارزان‌ترین',
  Sort.expensive: 'گران‌ترین',
  Sort.nearest: 'نزدیک من',
};

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String q = '';
  String province = 'همه';
  String? cat;
  Sort sort = Sort.newest;
  LatLng? me;

  Future<void> _setSort(Sort s) async {
    if (s == Sort.nearest) {
      final p = await getMyLocation();
      if (!mounted) return;
      if (p == null) {
        snack(context, 'موقعیت گرفته نشد. GPS را روشن کنید و اجازه بدهید.');
        return;
      }
      setState(() {
        me = p;
        sort = s;
      });
    } else {
      setState(() => sort = s);
    }
  }

  Widget _circle(double size) => Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(color: Color(0x14FFFFFF), shape: BoxShape.circle),
      );

  Widget _header(BuildContext context) {
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [kBrand, Color(0xFF1B9AAA)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Stack(children: [
        Positioned(top: -40, left: -30, child: _circle(150)),
        Positioned(bottom: -60, right: -30, child: _circle(130)),
        Padding(
          padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 14, 16, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('افغان دیوار',
                        style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
                    SizedBox(height: 2),
                    Text('بخر، بفروش، پیدا کن', style: TextStyle(color: Colors.white70)),
                  ]),
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () async {
                    final r = await pickProvince(context, current: province, withAll: true);
                    if (r != null) setState(() => province = r);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                        color: const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(20)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.place, color: Colors.white, size: 18),
                      const SizedBox(width: 4),
                      Text(province == 'همه' ? 'همه ولایت‌ها' : province,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                      const Icon(Icons.arrow_drop_down, color: Colors.white),
                    ]),
                  ),
                ),
              ]),
              const SizedBox(height: 14),
              TextField(
                onChanged: (v) => setState(() => q = v),
                decoration: InputDecoration(
                  hintText: tr('جستجو در آگهی‌ها...'),
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(vertical: 0),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                  focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                ),
              ),
            ],
          ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final list = store.visible.where((a) {
          if (a.sold) return false;
          if (province != 'همه' && a.province != province) return false;
          if (cat != null && a.category != cat) return false;
          final t = q.trim();
          if (t.isNotEmpty &&
              !('${a.title} ${a.description} ${a.area}'.contains(t))) {
            return false;
          }
          return true;
        }).toList();
        double p(Ad a) => a.price <= 0 ? double.infinity : a.price;
        list.sort((a, b) {
          switch (sort) {
            case Sort.newest:
              return b.createdAt.compareTo(a.createdAt);
            case Sort.cheapest:
              return p(a).compareTo(p(b));
            case Sort.expensive:
              return b.price.compareTo(a.price);
            case Sort.nearest:
              return (distanceKm(me, a) ?? 0).compareTo(distanceKm(me, b) ?? 0);
          }
        });

        return Column(children: [
          _header(context),
          if (store.remote && store.refreshFailed)
            Container(
              width: double.infinity,
              color: Colors.orange.shade100,
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
              child: Text('اتصال به سرور برقرار نشد؛ آگهی‌های ذخیره‌شده نمایش داده می‌شود.',
                  style: TextStyle(fontSize: 12, color: Colors.orange.shade900)),
            ),
          SizedBox(
            height: 110,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              children: [
                CatBubble(
                  label: 'همه',
                  icon: Icons.apps,
                  color: kBrand,
                  selected: cat == null,
                  onTap: () => setState(() => cat = null),
                ),
                for (final c in categories)
                  CatBubble(
                    label: c.name,
                    icon: c.icon,
                    color: c.color,
                    selected: cat == c.name,
                    onTap: () => setState(() => cat = cat == c.name ? null : c.name),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 14, 0),
            child: Row(children: [
              Text(trf('{0} آگهی', [fa(list.length)]),
                  style: TextStyle(color: Colors.grey.shade700, fontWeight: FontWeight.w600)),
              const Spacer(),
              PopupMenuButton<Sort>(
                onSelected: _setSort,
                itemBuilder: (_) => <PopupMenuEntry<Sort>>[
                  for (final s in Sort.values)
                    PopupMenuItem(value: s, child: Text(sortLabels[s]!)),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.sort, size: 18, color: kBrand),
                    const SizedBox(width: 4),
                    Text(sortLabels[sort]!,
                        style: const TextStyle(color: kBrand, fontWeight: FontWeight.w600)),
                  ]),
                ),
              ),
            ]),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: store.refresh,
              child: list.isEmpty
                  ? ListView(children: const [
                      SizedBox(
                        height: 320,
                        child: EmptyState(
                            icon: Icons.search_off,
                            text: 'آگهی‌ای پیدا نشد.\nاولین آگهی را شما ثبت کنید!'),
                      ),
                    ])
                  : ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.only(bottom: 90),
                      itemCount: list.length,
                      itemBuilder: (_, i) => AdTile(ad: list[i], km: distanceKm(me, list[i])),
                    ),
            ),
          ),
        ]);
      },
    );
  }
}

// ───────────────────────── نشان‌شده‌ها و آگهی‌های من

class FavoritesPage extends StatelessWidget {
  const FavoritesPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('نشان‌شده‌ها')),
        body: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final l = store.favoriteAds;
            if (l.isEmpty) {
              return const EmptyState(
                  icon: Icons.bookmark_border,
                  text: 'هنوز آگهی‌ای نشان نکرده‌اید.\nروی نشان بالای هر آگهی بزنید.');
            }
            return ListView(children: [for (final a in l) AdTile(ad: a)]);
          },
        ),
      );
}

class MyAdsPage extends StatelessWidget {
  const MyAdsPage({super.key});

  Future<void> _delete(BuildContext context, Ad a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('حذف آگهی'),
        content: const Text('این آگهی حذف شود؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('نه')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('بلی، حذف')),
        ],
      ),
    );
    if (ok == true) await store.remove(a);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('آگهی‌های من')),
        body: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final l = store.mine;
            if (l.isEmpty) {
              return const EmptyState(
                  icon: Icons.list_alt, text: 'هنوز آگهی‌ای ثبت نکرده‌اید.');
            }
            return ListView(padding: const EdgeInsets.only(bottom: 90), children: [
              for (final a in l)
                AdTile(
                  ad: a,
                  trailing: PopupMenuButton<String>(
                    onSelected: (v) async {
                      if (v == 'edit') {
                        Navigator.push(context,
                            MaterialPageRoute(builder: (_) => AddAdPage(ad: a)));
                      } else if (v == 'sold') {
                        try {
                          await store.toggleSold(a);
                        } catch (e) {
                          if (context.mounted) {
                            snack(
                                context,
                                (e.toString().contains('ad_limit_reached') ||
                                        e.toString().contains('one_active_ad'))
                                    ? 'به سقف آگهی فعال رسیده‌اید. اول آگهی فعال دیگری را «فروخته شد» کنید یا با مدیر ارتباط بگیرید.'
                                    : 'انجام نشد. اینترنت را بررسی کنید.');
                          }
                        }
                      } else {
                        await _delete(context, a);
                      }
                    },
                    itemBuilder: (_) => <PopupMenuEntry<String>>[
                      const PopupMenuItem(value: 'edit', child: Text('ویرایش')),
                      PopupMenuItem(
                          value: 'sold', child: Text(a.sold ? 'فعال کردن دوباره' : 'فروخته شد')),
                      const PopupMenuItem(value: 'delete', child: Text('حذف')),
                    ],
                  ),
                ),
            ]);
          },
        ),
      );
}

// ───────────────────────── جزئیات آگهی

class Gallery extends StatefulWidget {
  final Ad ad;
  const Gallery({super.key, required this.ad});
  @override
  State<Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<Gallery> {
  final PageController _c = PageController();
  int _i = 0;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = widget.ad;
    final n = ad.images.length;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
      child: SizedBox(
        height: 280,
        child: n == 0
            ? AdImage(ad: ad)
            : Stack(children: [
                PageView(
                  controller: _c,
                  onPageChanged: (i) => setState(() => _i = i),
                  children: [for (final p in ad.images) AdImage(ad: ad, path: p)],
                ),
                if (n > 1)
                  Positioned(
                    bottom: 12,
                    left: 0,
                    right: 0,
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      for (var i = 0; i < n; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          width: i == _i ? 18 : 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: i == _i ? Colors.white : Colors.white60,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                    ]),
                  ),
              ]),
      ),
    );
  }
}

class AdDetailPage extends StatelessWidget {
  final Ad ad;
  const AdDetailPage({super.key, required this.ad});

  String _shareText() {
    final b = StringBuffer()
      ..writeln(ad.title)
      ..writeln(priceLabel(ad))
      ..writeln('📍 ${placeText(ad)}');
    if (ad.phone.isNotEmpty) b.writeln('📞 ${ad.phone}');
    b.write('— ${tr('افغان دیوار')}');
    return b.toString();
  }

  Uri _mapUri() {
    final e = ad.exactPos;
    final q = e != null
        ? '${e.lat},${e.lng}'
        : Uri.encodeComponent('${placeText(ad)}, Afghanistan');
    return Uri.parse('https://www.google.com/maps/search/?api=1&query=$q');
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;
    final sellerLabel = ad.sellerName.trim().isEmpty ? 'فروشنده' : ad.sellerName.trim();
    return Scaffold(
      appBar: AppBar(
        title: const Text('جزئیات آگهی'),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_outlined),
            onPressed: () => Share.share(_shareText()),
          ),
          ListenableBuilder(
            listenable: store,
            builder: (c, _) => IconButton(
              icon: Icon(store.isFav(ad.id) ? Icons.bookmark : Icons.bookmark_border),
              onPressed: () => store.toggleFav(ad.id),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.only(bottom: bottom + 24),
        children: [
          Gallery(ad: ad),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (ad.sold)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                        color: Colors.red.shade50, borderRadius: BorderRadius.circular(12)),
                    child: Text('این آگهی فروخته شده است',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.red.shade800, fontWeight: FontWeight.bold)),
                  ),
                mat.Text(ad.title,
                    style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, height: 1.5)),
                const SizedBox(height: 6),
                if (isRent(ad)) ...[
                  Text(
                      ad.price > 0
                          ? trf('کرایه: {0} در ماه', [money(ad.price, ad.currency)])
                          : tr('کرایه: توافقی'),
                      style: const TextStyle(fontSize: 20, color: kBrand, fontWeight: FontWeight.w800)),
                  if (ad.deposit > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(trf('پیش‌پرداخت: {0}', [money(ad.deposit, ad.currency)]),
                          style: const TextStyle(fontSize: 16, color: kBrand, fontWeight: FontWeight.w700)),
                    ),
                ] else
                  Text(priceLabel(ad),
                      style: const TextStyle(fontSize: 20, color: kBrand, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 6, children: [
                  Chip(
                      avatar: Icon(catIcon(ad.category), size: 16),
                      label: Text(ad.category)),
                  Chip(
                      avatar: const Icon(Icons.schedule, size: 16),
                      label: Text(ago(ad.createdAt))),
                ]),
                if (ad.description.trim().isNotEmpty) ...[
                  const SizedBox(height: 14),
                  const Text('توضیحات', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  const SizedBox(height: 6),
                  mat.Text(ad.description, style: const TextStyle(fontSize: 15, height: 1.9)),
                ],
                if (ad.features.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  const Text('ویژگی‌ها',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE4E9EC)),
                    ),
                    child: Column(children: [
                      for (final f in visibleFeats(ad.category, ad.features))
                        if ((ad.features[f.key] ?? '').isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(children: [
                              Expanded(
                                  child: Text(f.key,
                                      style: TextStyle(color: Colors.grey.shade700))),
                              Text(featText(f, ad.features[f.key]!),
                                  style: const TextStyle(fontWeight: FontWeight.w700)),
                            ]),
                          ),
                    ]),
                  ),
                ],
                const SizedBox(height: 16),
                // موقعیت
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE4E9EC)),
                  ),
                  child: Row(children: [
                    const CircleAvatar(
                        backgroundColor: Color(0x1A0B6E7F),
                        child: Icon(Icons.location_on, color: kBrand)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(placeText(ad), style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(
                          ad.exactPos != null
                              ? 'موقعیت دقیق را فروشنده ثبت کرده'
                              : 'موقعیت تقریبی (مرکز ولایت)',
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                        ),
                      ]),
                    ),
                    FilledButton.tonal(
                      onPressed: () => openUri(context, _mapUri()),
                      child: const Text('نقشه'),
                    ),
                  ]),
                ),
                const SizedBox(height: 12),
                // فروشنده
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE4E9EC)),
                  ),
                  child: Column(children: [
                    Row(children: [
                      const CircleAvatar(
                          backgroundColor: Color(0x1A0B6E7F),
                          child: Icon(Icons.person, color: kBrand)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ad.sellerName.trim().isEmpty
                            ? const Text('فروشنده',
                                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15))
                            : mat.Text(sellerLabel,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                      ),
                      if (ad.phone.isNotEmpty)
                        IconButton(
                          tooltip: tr('کپی شماره'),
                          onPressed: () async {
                            await Clipboard.setData(ClipboardData(text: ad.phone));
                            if (context.mounted) snack(context, 'شماره کپی شد');
                          },
                          icon: const Icon(Icons.copy, size: 18),
                        ),
                    ]),
                    const SizedBox(height: 12),
                    if (ad.phone.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                            color: Colors.orange.shade50, borderRadius: BorderRadius.circular(12)),
                        child: const Text('این یک آگهی نمونه است و شماره تماس ندارد.'),
                      )
                    else
                      Row(children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () => openUri(context, Uri.parse('tel:${en(ad.phone)}')),
                            icon: const Icon(Icons.call),
                            label: const Text('تماس'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: () => openUri(
                                context, Uri.parse('https://wa.me/${waNumber(ad.phone)}')),
                            icon: const Icon(Icons.chat),
                            label: const Text('واتساپ'),
                          ),
                        ),
                      ]),
                    if (store.remote && !ad.mine && !ad.demo)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () => startChat(context, ad),
                            icon: const Icon(Icons.chat_bubble_outline),
                            label: const Text('چت با فروشنده'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(48),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                          ),
                        ),
                      ),
                  ]),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                      color: const Color(0xFFFFF8E1), borderRadius: BorderRadius.circular(14)),
                  child: const Text(
                    'نکات امنیتی: پیش از پرداخت، جنس را از نزدیک ببینید. '
                    'پول پیش‌پرداخت نکنید و برای معامله جای عمومی انتخاب کنید.',
                    style: TextStyle(height: 1.8, fontSize: 13),
                  ),
                ),
                if (!ad.mine)
                  Center(
                    child: TextButton.icon(
                      onPressed: () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (c) => AlertDialog(
                            title: const Text('گزارش آگهی'),
                            content: const Text(
                                'این آگهی مشکوک یا نادرست است؟ از لیست شما پنهان می‌شود.'),
                            actions: [
                              TextButton(
                                  onPressed: () => Navigator.pop(c, false),
                                  child: const Text('لغو')),
                              TextButton(
                                  onPressed: () => Navigator.pop(c, true),
                                  child: const Text('گزارش')),
                            ],
                          ),
                        );
                        if (ok == true) {
                          await store.report(ad.id);
                          if (context.mounted) Navigator.pop(context);
                        }
                      },
                      icon: const Icon(Icons.flag_outlined, color: Colors.redAccent),
                      label: const Text('گزارش آگهی', style: TextStyle(color: Colors.redAccent)),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── ثبت / ویرایش آگهی (۳ مرحله)

Future<String?> pickOne(BuildContext context, String title, List<String> items,
    {String? current}) {
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.7),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(title,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
            ),
          ),
          Flexible(
            child: ListView(shrinkWrap: true, children: [
              for (final i in items)
                ListTile(
                  title: Text(i),
                  trailing: i == current ? const Icon(Icons.check, color: kBrand) : null,
                  onTap: () => Navigator.pop(c, i),
                ),
            ]),
          ),
        ]),
      ),
    ),
  );
}

Future<String?> pickCategory(BuildContext context, String? current) {
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.75),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text('دسته‌بندی آگهی',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
            ),
          ),
          Flexible(
            child: ListView(shrinkWrap: true, children: [
              for (final cat in categories)
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: cat.color.withAlpha(34),
                    child: Icon(cat.icon, color: cat.color),
                  ),
                  title: Text(cat.name),
                  trailing: cat.name == current ? const Icon(Icons.check, color: kBrand) : null,
                  onTap: () => Navigator.pop(c, cat.name),
                ),
            ]),
          ),
        ]),
      ),
    ),
  );
}

class AddAdPage extends StatefulWidget {
  final Ad? ad; // اگر داده شود، حالت ویرایش است
  const AddAdPage({super.key, this.ad});
  @override
  State<AddAdPage> createState() => _AddAdPageState();
}

class _AddAdPageState extends State<AddAdPage> {
  static const _stepTitles = ['تصاویر و توضیحات', 'دسته و ویژگی‌ها', 'قیمت، موقعیت و تماس'];

  int _step = 0;
  final _f1 = GlobalKey<FormState>();
  final _f2 = GlobalKey<FormState>();
  final _f3 = GlobalKey<FormState>();
  final ScrollController _sc = ScrollController();

  late final TextEditingController _title;
  late final TextEditingController _desc;
  late final TextEditingController _price;
  late final TextEditingController _deposit;
  late final TextEditingController _phone;
  late final TextEditingController _seller;
  late final TextEditingController _area;
  String? _cat;
  String? _province;
  late String _cur;
  late List<String> _picked;
  late Map<String, String> _feat;
  double? _lat;
  double? _lng;

  bool _photoErr = false;
  bool _catErr = false;
  bool _provErr = false;
  bool _locError = false;
  Set<String> _missing = {};
  bool _locating = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final a = widget.ad;
    _title = TextEditingController(text: a?.title ?? '');
    _desc = TextEditingController(text: a?.description ?? '');
    _price = TextEditingController(
        text: (a != null && a.price > 0) ? a.price.round().toString() : '');
    _deposit = TextEditingController(
        text: (a != null && a.deposit > 0) ? a.deposit.round().toString() : '');
    _phone = TextEditingController(text: a?.phone ?? store.profilePhone);
    _seller = TextEditingController(text: a?.sellerName ?? store.profileName);
    _area = TextEditingController(text: a?.area ?? '');
    _cat = a?.category;
    _province = a?.province;
    _cur = a?.currency ?? 'AFN';
    _picked = List<String>.from(a?.images ?? []);
    _feat = Map<String, String>.from(a?.features ?? {});
    _lat = a?.lat;
    _lng = a?.lng;
  }

  @override
  void dispose() {
    for (final c in [_title, _desc, _price, _deposit, _phone, _seller, _area]) {
      c.dispose();
    }
    _sc.dispose();
    super.dispose();
  }

  // ───── قیمت بر اساس نوع آگهی
  bool get _rent => isRentType(_cat, _feat);
  bool get _isHouse => _cat == 'خانه و زمین';
  String get _priceTitle {
    if (_rent) return 'کرایه ماهانه';
    if (_cat == 'کار و استخدام') return 'معاش ماهانه';
    if (_isHouse && _feat['نوع معامله'] == 'گروی') return 'مبلغ گروی';
    if (_isHouse) return 'قیمت کل';
    return 'قیمت';
  }

  double _num(String t) =>
      double.tryParse(en(t).replaceAll(RegExp(r'[^0-9.]'), '')) ?? 0;

  // ───── عکس و موقعیت
  Future<void> _pick() async {
    final room = 5 - _picked.length;
    if (room <= 0) {
      snack(context, 'حداکثر ۵ عکس');
      return;
    }
    try {
      final files = await ImagePicker().pickMultiImage(imageQuality: 70, maxWidth: 1280);
      setState(() {
        _picked.addAll(files.take(room).map((f) => f.path));
        if (_picked.isNotEmpty) _photoErr = false;
      });
    } catch (_) {
      if (mounted) snack(context, 'انتخاب عکس ممکن نشد');
    }
  }

  Future<void> _locate() async {
    setState(() => _locating = true);
    final p = await getMyLocation();
    if (!mounted) return;
    setState(() {
      _locating = false;
      if (p != null) {
        _lat = p.lat;
        _lng = p.lng;
        _locError = false;
      }
    });
    if (p == null) snack(context, 'موقعیت گرفته نشد. GPS را روشن کنید و اجازه بدهید.');
  }

  // ───── اعتبارسنجی هر مرحله
  bool _validateStep() {
    if (_step == 0) {
      final ok = _f1.currentState!.validate();
      final photo = _picked.isNotEmpty;
      setState(() => _photoErr = !photo);
      if (!photo) snack(context, 'حداقل یک عکس اضافه کنید');
      return ok && photo;
    }
    if (_step == 1) {
      final ok = _f2.currentState?.validate() ?? true;
      final catOk = _cat != null;
      final miss = <String>{
        for (final f in visibleFeats(_cat, _feat))
          if (f.choices != null && f.required && (_feat[f.key] ?? '').isEmpty) f.key,
      };
      setState(() {
        _catErr = !catOk;
        _missing = miss;
      });
      if (!catOk) {
        snack(context, 'دسته‌بندی را انتخاب کنید');
      } else if (miss.isNotEmpty || !ok) {
        snack(context, 'همه موارد ستاره‌دار را پر کنید');
      }
      return ok && catOk && miss.isEmpty;
    }
    final ok = _f3.currentState!.validate();
    setState(() {
      _provErr = _province == null;
      _locError = _lat == null;
    });
    if (_province == null) {
      snack(context, 'ولایت را انتخاب کنید');
    } else if (_lat == null) {
      snack(context, 'موقعیت دقیق آگهی را ثبت کنید');
    }
    return ok && _province != null && _lat != null;
  }

  void _toTop() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_sc.hasClients) _sc.jumpTo(0);
      });

  Future<void> _next() async {
    FocusScope.of(context).unfocus();
    if (!_validateStep()) return;
    if (_step < 2) {
      setState(() => _step++);
      _toTop();
    } else {
      await _submit();
    }
  }

  void _back() {
    if (_step == 0) {
      Navigator.pop(context);
    } else {
      setState(() => _step--);
      _toTop();
    }
  }

  Future<void> _submit() async {
    try {
      await _submitInner();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      final m = e.toString();
      if (m.contains('user_blocked')) {
        snack(context, 'حساب شما مسدود شده است. برای پیگیری با پشتیبانی تماس بگیرید.');
        return;
      }
      if (m.contains('ad_limit_reached') || m.contains('one_active_ad')) {
        snack(context,
            'به سقف آگهی رسیده‌اید. برای ثبت آگهی بیشتر، لطفاً با مدیر ارتباط بگیرید؛ یا آگهی قبلی را «فروخته شد» کنید یا حذف کنید.');
      } else {
        snack(context,
            '${tr('ثبت آگهی ناموفق بود. اینترنت و تنظیمات سرور را بررسی کنید.')}\n${m.length > 140 ? m.substring(0, 140) : m}');
      }
    }
  }

  Future<void> _submitInner() async {
    setState(() => _saving = true);
    final old = widget.ad?.images ?? const <String>[];
    final finalImages = <String>[];
    for (final p in _picked) {
      finalImages.add(old.contains(p) ? p : await store.saveImage(p));
    }
    final feats = <String, String>{};
    for (final f in visibleFeats(_cat, _feat)) {
      final v = (_feat[f.key] ?? '').trim();
      if (v.isNotEmpty) feats[f.key] = (f.choices == null && f.numeric) ? en(v) : v;
    }
    final a = widget.ad;
    final ad = Ad(
      id: a?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
      title: _title.text.trim(),
      description: _desc.text.trim(),
      category: _cat!,
      province: _province!,
      area: _area.text.trim(),
      price: _num(_price.text),
      deposit: _rent ? _num(_deposit.text) : 0,
      currency: _cur,
      phone: en(_phone.text).trim(),
      sellerName: _seller.text.trim(),
      images: finalImages,
      createdAt: a?.createdAt ?? DateTime.now(),
      lat: _lat,
      lng: _lng,
      mine: true,
      sold: a?.sold ?? false,
      features: feats,
    );
    await store.upsert(ad);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(a == null ? 'آگهی ثبت شد' : 'آگهی ویرایش شد')));
    Navigator.pop(context);
  }

  // ───── اجزای ظاهر
  Widget _sec(String t, {bool req = false, String? sub}) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text.rich(TextSpan(
            text: t,
            style: const TextStyle(
                fontSize: 17, fontWeight: FontWeight.w800, color: Colors.black87),
            children: [
              if (req) const TextSpan(text: ' *', style: TextStyle(color: Colors.red)),
            ],
          )),
          if (sub != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(sub, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
            ),
        ]),
      );

  Widget _pickRow(String label,
      {required bool req, String? value, bool error = false, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: Color(0xFFE4E9EC)))),
        child: Row(children: [
          Expanded(
            child: Text.rich(TextSpan(
              text: label,
              style: const TextStyle(fontSize: 16, color: Colors.black87),
              children: [
                if (req) const TextSpan(text: ' *', style: TextStyle(color: Colors.red)),
              ],
            )),
          ),
          Text(value ?? 'انتخاب',
              style: TextStyle(
                color: error ? Colors.red : (value == null ? Colors.grey : Colors.black87),
                fontWeight: value == null ? FontWeight.w400 : FontWeight.w700,
              )),
          const Icon(Icons.chevron_left, color: Colors.grey),
        ]),
      ),
    );
  }

  Widget _photoTile(String p) => Stack(children: [
        Container(
          width: 100,
          height: 100,
          margin: const EdgeInsets.only(left: 8),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(14)),
          child: p.startsWith('http')
              ? Image.network(p, fit: BoxFit.cover, width: 100, height: 100)
              : Image.file(File(p), fit: BoxFit.cover, width: 100, height: 100),
        ),
        Positioned(
          top: 4,
          right: 4,
          child: InkWell(
            onTap: () => setState(() => _picked.remove(p)),
            child: const CircleAvatar(
                radius: 11,
                backgroundColor: Colors.black54,
                child: Icon(Icons.close, size: 14, color: Colors.white)),
          ),
        ),
      ]);

  // ───── مرحله ۱
  Widget _s1() => Form(
        key: _f1,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _sec('عکس آگهی', req: true, sub: 'حداکثر ۵ عکس'),
          SizedBox(
            height: 100,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              InkWell(
                onTap: _pick,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  width: 100,
                  margin: const EdgeInsets.only(left: 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(
                        color: (_photoErr && _picked.isEmpty)
                            ? Colors.red
                            : const Color(0xFFB8C2C8),
                        width: 1.4),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    const Icon(Icons.add_a_photo_outlined, size: 30, color: Colors.black54),
                    const SizedBox(height: 4),
                    Text(trf('افزودن عکس ({0}/۵)', [fa(_picked.length)]),
                        textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5)),
                  ]),
                ),
              ),
              for (final p in _picked) _photoTile(p),
            ]),
          ),
          if (_photoErr && _picked.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text('حداقل یک عکس اضافه کنید',
                  style: TextStyle(color: Colors.red, fontSize: 12)),
            ),
          const Divider(height: 28),
          _sec('عنوان آگهی', req: true),
          TextFormField(
            controller: _title,
            decoration: dec(null, hint: 'عنوان آگهی خود را بنویسید'),
            validator: (v) => (v == null || v.trim().length < 3) ? tr('عنوان را بنویسید') : null,
          ),
          const Divider(height: 28),
          _sec('توضیحات آگهی', req: true),
          TextFormField(
            controller: _desc,
            maxLines: 6,
            decoration: dec(null, hint: 'توضیحات مربوط به آگهی را بنویسید'),
            validator: (v) =>
                (v == null || v.trim().length < 10) ? tr('توضیحات را کمی کامل‌تر بنویسید') : null,
          ),
        ]),
      );

  // ───── مرحله ۲
  Widget _s2() {
    final feats = visibleFeats(_cat, _feat);
    return Form(
      key: _f2,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 8),
        _pickRow('دسته‌بندی',
            req: true,
            value: _cat,
            error: _catErr,
            onTap: () async {
              final r = await pickCategory(context, _cat);
              if (r != null && r != _cat) {
                setState(() {
                  _cat = r;
                  _feat = {};
                  _missing = {};
                  _catErr = false;
                });
              }
            }),
        if (_cat != null && feats.isNotEmpty) _sec('ویژگی‌ها'),
        for (final f in feats)
          if (f.choices != null)
            _pickRow(f.label,
                req: f.required,
                value: _feat[f.key],
                error: _missing.contains(f.key),
                onTap: () async {
                  final r = await pickOne(context, f.label, f.choices!, current: _feat[f.key]);
                  if (r != null) {
                    setState(() {
                      _feat[f.key] = r;
                      _missing.remove(f.key);
                    });
                  }
                })
          else
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: TextFormField(
                key: ValueKey('${_cat}_${f.key}'),
                initialValue: _feat[f.key],
                keyboardType: f.numeric ? TextInputType.number : TextInputType.text,
                decoration: dec(f.label, required: f.required),
                onChanged: (v) => _feat[f.key] = v,
                validator: f.required
                    ? (v) => (v == null || v.trim().isEmpty) ? tr('این مورد را پر کنید') : null
                    : null,
              ),
            ),
        if (_cat == null)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Text('ابتدا دسته‌بندی را انتخاب کنید تا ویژگی‌ها نمایش داده شود.',
                style: TextStyle(color: Colors.grey.shade600, height: 1.7)),
          ),
      ]),
    );
  }

  // ───── مرحله ۳
  Widget _s3() {
    return Form(
      key: _f3,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _sec('موقعیت آگهی', req: true),
        _pickRow('ولایت',
            req: true,
            value: _province,
            error: _provErr,
            onTap: () async {
              final r = await pickProvince(context, current: _province);
              if (r != null) {
                setState(() {
                  _province = r;
                  _provErr = false;
                });
              }
            }),
        const SizedBox(height: 12),
        TextFormField(
          controller: _area,
          decoration: dec('محله / ناحیه', hint: 'مثلاً شهرنو', required: true),
          validator: (v) =>
              (v == null || v.trim().isEmpty) ? tr('محله یا ناحیه را بنویسید') : null,
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
                color: (_locError && _lat == null) ? Colors.red : const Color(0xFFD9E0E4)),
          ),
          child: Row(children: [
            Icon(_lat != null ? Icons.my_location : Icons.location_searching,
                color: _lat != null ? Colors.green : kBrand),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _lat != null
                    ? 'موقعیت دقیق روی آگهی ثبت شد'
                    : 'موقعیت دقیق روی نقشه را ثبت کنید *',
                style: TextStyle(
                    fontSize: 13,
                    color: (_locError && _lat == null) ? Colors.red : null),
              ),
            ),
            if (_locating)
              const SizedBox(
                  width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
            else if (_lat != null)
              TextButton(
                  onPressed: () => setState(() {
                        _lat = null;
                        _lng = null;
                      }),
                  child: const Text('حذف'))
            else
              FilledButton.tonal(onPressed: _locate, child: const Text('موقعیت من')),
          ]),
        ),
        _sec(_rent ? 'پیش‌پرداخت و کرایه' : _priceTitle, req: _isHouse),
        if (_rent) ...[
          TextFormField(
            controller: _deposit,
            keyboardType: TextInputType.number,
            decoration: dec('پیش‌پرداخت', required: true),
            validator: (v) => _num(v ?? '') <= 0 ? tr('مبلغ پیش‌پرداخت را بنویسید') : null,
          ),
          const SizedBox(height: 12),
        ],
        TextFormField(
          controller: _price,
          keyboardType: TextInputType.number,
          decoration: _isHouse
              ? dec(_priceTitle, required: true)
              : dec(_priceTitle, hint: 'خالی = توافقی'),
          validator: _isHouse
              ? (v) => _num(v ?? '') <= 0 ? tr('مبلغ را بنویسید') : null
              : null,
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'AFN', label: Text('افغانی')),
              ButtonSegment(value: 'USD', label: Text('دالر')),
            ],
            selected: {_cur},
            onSelectionChanged: (s) => setState(() => _cur = s.first),
          ),
        ),
        _sec('اطلاعات تماس', req: true),
        TextFormField(
          controller: _seller,
          decoration: dec('نام شما', required: true),
          validator: (v) => (v == null || v.trim().isEmpty) ? tr('نام خود را بنویسید') : null,
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          readOnly: store.verified,
          textDirection: TextDirection.ltr,
          decoration: dec('شماره تماس', hint: '0700000000', required: true),
          validator: (v) {
            final d = en(v ?? '').replaceAll(RegExp(r'[^0-9]'), '');
            return d.length < 9 ? tr('شماره درست را بنویسید') : null;
          },
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.ad != null;
    final bottom = MediaQuery.of(context).padding.bottom;
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          centerTitle: false,
          leading: IconButton(
            icon: Icon(_step == 0 ? Icons.close : (L.i.rtl ? Icons.arrow_forward : Icons.arrow_back)),
            onPressed: _back,
          ),
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(editing ? 'ویرایش آگهی' : 'ثبت آگهی',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            Text(trf('صفحهٔ {0} از ۳: {1}', [fa(_step + 1), tr(_stepTitles[_step])]),
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
          ]),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(4),
            child: Row(children: [
              for (var i = 0; i < 3; i++)
                Expanded(
                  child: Container(
                    height: 4,
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    color: i <= _step ? kBrand : const Color(0xFFE0E5E8),
                  ),
                ),
            ]),
          ),
        ),
        body: Column(children: [
          Expanded(
            child: SingleChildScrollView(
              controller: _sc,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: _step == 0 ? _s1() : (_step == 1 ? _s2() : _s3()),
            ),
          ),
          Container(
            color: const Color(0xFFF1F3F4),
            padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + bottom),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _next,
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                child: _saving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text(_step < 2 ? 'بعدی' : (editing ? 'ذخیره تغییرات' : 'انتشار آگهی'),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

// ───────────────────────── درباره ما و تماس با ما

const String kEmail = 'navidsalary55@gmail.com';
const String kTelegram = 'na112233vi';
const String kWhatsApp = 'na11223344vad';

class ContactSection extends StatelessWidget {
  const ContactSection({super.key});

  Future<void> _copy(BuildContext context, String v) async {
    await Clipboard.setData(ClipboardData(text: v));
    if (context.mounted) snack(context, 'کپی شد');
  }

  Widget _row(BuildContext context, IconData icon, String label, String value, {Uri? link}) {
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: const Color(0x1A0B6E7F),
        child: Icon(icon, color: kBrand, size: 20),
      ),
      title: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Text(value, style: TextStyle(color: Colors.grey.shade700)),
        ),
      ),
      trailing: IconButton(
        tooltip: tr('کپی'),
        icon: const Icon(Icons.copy, size: 18),
        onPressed: () => _copy(context, value),
      ),
      onTap: () => link != null ? openUri(context, link) : _copy(context, value),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text('تماس با ما و پشتیبانی',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          ),
        ),
        _row(context, Icons.email_outlined, 'ایمیل', kEmail,
            link: Uri.parse('mailto:$kEmail')),
        const Divider(height: 1, indent: 16, endIndent: 16),
        _row(context, Icons.send_outlined, 'تلگرام', '@$kTelegram',
            link: Uri.parse('https://t.me/$kTelegram')),
        const Divider(height: 1, indent: 16, endIndent: 16),
        _row(context, Icons.chat_bubble_outline, 'روبیکا', '@$kTelegram',
            link: Uri.parse('https://rubika.ir/$kTelegram')),
        const Divider(height: 1, indent: 16, endIndent: 16),
        _row(context, Icons.chat, 'واتساپ', '@$kWhatsApp'),
        const SizedBox(height: 6),
      ]),
    );
  }
}

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  Widget _feature(IconData i, String t) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Icon(i, color: kBrand, size: 22),
          const SizedBox(width: 12),
          Expanded(child: Text(t, style: const TextStyle(height: 1.6))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('درباره ما')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 24 + MediaQuery.of(context).padding.bottom),
        children: [
          const Icon(Icons.storefront, size: 70, color: kBrand),
          const SizedBox(height: 8),
          const Center(
              child: Text('افغان دیوار',
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800))),
          const SizedBox(height: 4),
          const Center(child: VersionTap()),
          const SizedBox(height: 18),
          const Text(
            'افغان دیوار جای ساده و رایگان برای خرید و فروش، اعلان و خدمات در تمام ولایت‌های افغانستان است.',
            style: TextStyle(height: 1.8, fontSize: 15),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE4E9EC)),
            ),
            child: Row(children: [
              const CircleAvatar(
                radius: 26,
                backgroundColor: kBrand,
                child: Text('ن',
                    style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('سازنده', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                  const SizedBox(height: 2),
                  const Text('نوید سالاری',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          _feature(Icons.public, 'آگهی از همه ۳۴ ولایت'),
          _feature(Icons.location_on, 'ثبت موقعیت دقیق و دیدن روی نقشه'),
          _feature(Icons.near_me, 'مرتب‌سازی آگهی‌ها بر اساس نزدیک بودن به شما'),
          _feature(Icons.call, 'تماس و واتساپ مستقیم با فروشنده'),
          _feature(Icons.chat_bubble_outline, 'چت داخل برنامه با فروشنده'),
          _feature(Icons.bookmark, 'نشان کردن و اشتراک‌گذاری آگهی'),
          _feature(Icons.flag, 'گزارش آگهی مشکوک'),
          const SizedBox(height: 16),
          const ContactSection(),
          const SizedBox(height: 16),
          const LegalLinks(),
          const SizedBox(height: 16),
          const ConnectionStatus(),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
                color: Colors.orange.shade50, borderRadius: BorderRadius.circular(12)),
            child: Text(
              Backend.enabled
                  ? 'آگهی‌ها روی سرور ذخیره می‌شوند و برای همه کاربران دیده می‌شوند.'
                  : 'نسخه آزمایشی: آگهی‌ها فعلاً فقط روی همین گوشی ذخیره می‌شوند.',
              style: const TextStyle(height: 1.7),
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── ورود / ثبت‌نام و پروفایل

Future<bool> ensureProfile(BuildContext context) async {
  if (store.canPost) return true;
  final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
          builder: (_) => store.remote ? const TelegramVerifyPage() : const RegisterPage()));
  return ok == true;
}

Future<void> openAddAd(BuildContext context) async {
  if (!await ensureProfile(context)) return;
  if (!context.mounted) return;
  // سقف آگهی فعال هر شماره (پیش‌فرض ۱؛ مدیر می‌تواند بیشتر کند)
  if (store.remote) {
    final limit = await store.myAdLimit();
    final active = store.mine.where((a) => !a.sold).length;
    if (active >= limit) {
      if (!context.mounted) return;
      final go = await showDialog<String>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('به سقف آگهی رسیده‌اید'),
          content: Text(limit <= 1
              ? 'هر شماره یک آگهی فعال دارد. برای ثبت آگهی بیشتر از یکی، لطفاً با مدیر ارتباط بگیرید.\n\nیا اگر کالا فروخته شده، آگهی قبلی را «فروخته شد» کنید یا حذفش کنید.'
              : trf('شما {0} آگهی فعال دارید و به سقف رسیده‌اید. برای ثبت آگهی بیشتر، لطفاً با مدیر ارتباط بگیرید.\n\nیا اگر کالایی فروخته شده، آگهی آن را «فروخته شد» کنید یا حذف کنید.', [fa(limit)])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, 'close'), child: const Text('بستن')),
            TextButton(onPressed: () => Navigator.pop(c, 'mine'), child: const Text('آگهی‌های من')),
            TextButton(onPressed: () => Navigator.pop(c, 'admin'), child: const Text('ارتباط با مدیر')),
          ],
        ),
      );
      if (!context.mounted) return;
      if (go == 'mine') {
        Navigator.push(context, MaterialPageRoute(builder: (_) => const MyAdsPage()));
      } else if (go == 'admin') {
        Navigator.push(context, MaterialPageRoute(builder: (_) => const ContactPage()));
      }
      return;
    }
  }
  Navigator.push(context, MaterialPageRoute(builder: (_) => const AddAdPage()));
}

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});
  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name = TextEditingController(text: store.profileName);
  late final TextEditingController _phone = TextEditingController(text: store.profilePhone);

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    await store.saveProfile(_name.text, _phone.text);
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final editing = store.hasProfile;
    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'ویرایش پروفایل' : 'ورود / ثبت‌نام')),
      body: Form(
        key: _form,
        child: ListView(
          padding: EdgeInsets.fromLTRB(20, 12, 20, 24 + MediaQuery.of(context).padding.bottom),
          children: [
            const Icon(Icons.account_circle, size: 80, color: kBrand),
            const SizedBox(height: 8),
            Center(
              child: Text(editing ? 'اطلاعات شما' : 'به افغان دیوار خوش آمدید',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(height: 6),
            Text(
              'برای ثبت آگهی، نام و شماره‌ی خود را بنویسید. این اطلاعات خودکار در فرم آگهی پر می‌شود.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade700, height: 1.7),
            ),
            const SizedBox(height: 22),
            TextFormField(
              controller: _name,
              decoration: dec('نام و تخلص', required: true),
              validator: (v) => (v == null || v.trim().length < 2) ? tr('نام خود را بنویسید') : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
          readOnly: store.verified,
              textDirection: TextDirection.ltr,
              decoration: dec('شماره تماس', hint: '0700000000', required: true),
              validator: (v) {
                final d = en(v ?? '').replaceAll(RegExp(r'[^0-9]'), '');
                return d.length < 9 ? tr('شماره درست را بنویسید') : null;
              },
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: Colors.orange.shade50, borderRadius: BorderRadius.circular(12)),
              child: Text(
                store.verified
                    ? 'شماره‌ی شما با تلگرام تأیید شده و قابل تغییر نیست. نام و شماره‌ی شما داخل آگهی‌هایتان برای خریداران نمایش داده می‌شود.'
                    : 'شماره با پیامک تأیید نمی‌شود. نام و شماره‌ی شما داخل آگهی‌هایتان برای خریداران نمایش داده می‌شود.',
                style: const TextStyle(height: 1.7, fontSize: 13),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _save,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
              child: Text(editing ? 'ذخیره' : 'ثبت‌نام و ادامه',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }
}

Color _avatarColor(String name) {
  const cs = [
    Color(0xFFAD3B8F), Color(0xFF1E88E5), Color(0xFF43A047),
    Color(0xFFF4511E), Color(0xFF8E24AA), Color(0xFF00897B),
  ];
  var h = 0;
  for (final c in name.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return cs[h % cs.length];
}

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  Widget _group(List<Widget> items) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFE4E9EC)),
        ),
        child: Column(children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
            items[i],
          ],
        ]),
      );

  Widget _item(IconData icon, String title, VoidCallback onTap,
          {Color? color, String? trailing}) =>
      ListTile(
        leading: Icon(icon, color: color ?? Colors.black54),
        title: Text(title, style: TextStyle(color: color, fontWeight: FontWeight.w500)),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (trailing != null)
            Text(trailing, style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
          const Icon(Icons.chevron_left, color: Colors.grey),
        ]),
        onTap: onTap,
      );

  Widget _square(IconData icon, String label, int count, VoidCallback onTap) => Expanded(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFE4E9EC)),
            ),
            child: Column(children: [
              Icon(icon, size: 30, color: kBrand),
              const SizedBox(height: 8),
              Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(trf('{0} مورد', [fa(count)]),
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
            ]),
          ),
        ),
      );

  void _push(BuildContext c, Widget w) =>
      Navigator.push(c, MaterialPageRoute(builder: (_) => w));

  Widget _profileCard(BuildContext context) {
    final deco = BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0xFFE4E9EC)),
    );
    if (!store.hasProfile) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: deco,
        child: Column(children: [
          const CircleAvatar(
              radius: 36,
              backgroundColor: Color(0x1A0B6E7F),
              child: Icon(Icons.person, size: 40, color: kBrand)),
          const SizedBox(height: 12),
          const Text('به افغان دیوار خوش آمدید',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('برای ثبت آگهی وارد شوید یا ثبت‌نام کنید',
              style: TextStyle(color: Colors.grey.shade600)),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: () => _push(context,
                store.remote ? const TelegramVerifyPage() : const RegisterPage()),
            child: Text(store.remote ? 'ورود با تلگرام' : 'ورود / ثبت‌نام'),
          ),
        ]),
      );
    }
    final name = store.profileName;
    return InkWell(
      onTap: () => _push(context, const RegisterPage()),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
        decoration: deco,
        child: Stack(children: [
          const Positioned(
              left: 0, top: 0, child: Icon(Icons.chevron_left, color: Colors.grey)),
          Center(
            child: Column(children: [
              CircleAvatar(
                radius: 38,
                backgroundColor: _avatarColor(name),
                child: Text(String.fromCharCode(name.runes.first),
                    style: const TextStyle(
                        color: Colors.white, fontSize: 30, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(height: 12),
              mat.Text(name, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text(fa(store.profilePhone),
                    style: TextStyle(color: Colors.grey.shade700, fontSize: 15)),
              ),
              const SizedBox(height: 6),
              if (store.verified)
                Row(mainAxisSize: MainAxisSize.min, children: const [
                  Icon(Icons.verified, size: 16, color: Colors.green),
                  SizedBox(width: 4),
                  Text('شماره با تلگرام تأیید شده',
                      style: TextStyle(fontSize: 12.5, color: Colors.green)),
                ])
              else if (store.remote)
                TextButton.icon(
                  onPressed: () => _push(context, const TelegramVerifyPage()),
                  icon: const Icon(Icons.send, size: 16),
                  label: const Text('تأیید شماره با تلگرام'),
                )
              else
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.info_outline, size: 15, color: Colors.grey.shade600),
                  const SizedBox(width: 4),
                  Text('شماره تأیید نشده',
                      style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600)),
                ]),
            ]),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: const Text('افغان دیوار من', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            tooltip: tr('راهنما و پشتیبانی'),
            icon: const Icon(Icons.headset_mic_outlined),
            onPressed: () => _push(context, const HelpPage()),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            _profileCard(context),
            const SizedBox(height: 12),
            Row(children: [
              _square(Icons.list_alt, 'آگهی‌های من', store.mine.length,
                  () => _push(context, const MyAdsPage())),
              const SizedBox(width: 12),
              _square(Icons.bookmark_border, 'نشان‌شده‌ها', store.favoriteAds.length,
                  () => _push(context, const FavoritesPage())),
            ]),
            const SizedBox(height: 12),
            _group([
              _item(Icons.history, 'بازدیدهای اخیر',
                  () => _push(context, const RecentPage())),
            ]),
            _group([
              _item(Icons.help_outline, 'راهنما و پشتیبانی',
                  () => _push(context, const HelpPage())),
            ]),
            _group([
              _item(Icons.lock_outline, 'امنیت و حریم خصوصی',
                  () => _push(context, const InfoPage(title: 'امنیت و حریم خصوصی', sections: _privacy))),
              _item(Icons.language, 'زبان برنامه', () => _push(context, const LanguagePage()), trailing: kLangs.firstWhere((x) => x.lang == L.i.lang).native),
              _item(Icons.settings_outlined, 'تنظیمات',
                  () => _push(context, const SettingsPage())),
            ]),
            _group([
              _item(Icons.shield_outlined, 'مقابله با مزاحمت و کلاهبرداری',
                  () => _push(context, const InfoPage(title: 'مقابله با مزاحمت و کلاهبرداری', sections: _fraud))),
              _item(Icons.info_outline, 'درباره ما و تماس با ما',
                  () => _push(context, const AboutPage())),
            ]),
            if (store.hasProfile && !store.remote)
              _group([
                _item(Icons.logout, 'خروج از حساب', () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: const Text('خروج از حساب'),
                      content: const Text(
                          'نام و شماره‌ی شما از روی این گوشی پاک می‌شود. آگهی‌های شما می‌ماند.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('لغو')),
                        TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('خروج')),
                      ],
                    ),
                  );
                  if (ok == true) await store.logout();
                }, color: Colors.red),
              ]),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(children: [
                Text('نسخه', style: TextStyle(color: Colors.grey.shade600)),
                const Spacer(),
                Text(fa('5.5.0'), style: TextStyle(color: Colors.grey.shade600)),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── صفحه‌های داخل پروفایل

class RecentPage extends StatelessWidget {
  const RecentPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('بازدیدهای اخیر'), actions: [
          IconButton(
              tooltip: tr('پاک کردن'),
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: () => store.clearRecent()),
        ]),
        body: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final l = store.recentAds;
            if (l.isEmpty) {
              return const EmptyState(
                  icon: Icons.history, text: 'هنوز آگهی‌ای را باز نکرده‌اید.');
            }
            return ListView(children: [for (final a in l) AdTile(ad: a)]);
          },
        ),
      );
}

class HelpPage extends StatelessWidget {
  const HelpPage({super.key});

  static const _qa = [
    ['چطور آگهی ثبت کنم؟',
        'از نوار پایین «ثبت آگهی» را بزنید. در سه صفحه، عکس و توضیحات، دسته و ویژگی‌ها، و بعد موقعیت، قیمت و اطلاعات تماس را کامل کنید.'],
    ['چرا باید موقعیت دقیق را ثبت کنم؟',
        'تا خریدار بتواند آگهی را روی نقشه ببیند و آگهی‌های نزدیک خودش را پیدا کند.'],
    ['آگهی‌ام را چطور ویرایش یا حذف کنم؟',
        'به «افغان دیوار من» بروید، «آگهی‌های من» را باز کنید و روی سه نقطه‌ی کنار آگهی بزنید.'],
    ['«فروخته شد» یعنی چه؟',
        'با این گزینه آگهی از صفحه‌ی اصلی پنهان می‌شود ولی در «آگهی‌های من» می‌ماند و می‌توانید دوباره فعالش کنید.'],
    ['چطور با فروشنده چت کنم؟',
        'در صفحه‌ی آگهی دکمه‌ی «چت با فروشنده» را بزنید. پیام‌ها در تب «پیام‌ها» هستند و تعداد پیام‌های نخوانده روی آیکون نشان داده می‌شود. وقتی برنامه باز است پیام تازه اعلام می‌شود. وقتی برنامه بسته است، خبر پیام تازه (بدون متن پیام) از طریق ربات تلگرام برایتان فرستاده می‌شود.'],
    ['چرا نمی‌توانم آگهی دوم بگذارم؟',
        'هر شماره به‌طور پیش‌فرض یک آگهی فعال دارد. اگر کالایتان فروخته شده، در «آگهی‌های من» گزینه‌ی «فروخته شد» را بزنید یا آگهی را حذف کنید. برای ثبت آگهی بیشتر از یکی، با مدیر ارتباط بگیرید (از «من ← درباره ما»).'],
    ['آگهی مشکوک را چطور گزارش کنم؟',
        'پایین صفحه‌ی آگهی، «گزارش آگهی» را بزنید. آگهی از لیست شما پنهان می‌شود.'],
    ['چرا آگهی من برای دیگران دیده نمی‌شود؟',
        'اگر برنامه به سرور وصل نباشد (نسخه آزمایشی)، آگهی‌ها فقط روی همین گوشی ذخیره می‌شوند. اینترنت را هم بررسی کنید و صفحه‌ی آگهی‌ها را به پایین بکشید تا تازه شود.'],
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('راهنما و پشتیبانی')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const ContactSection(),
            const SizedBox(height: 14),
            for (final q in _qa)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ExpansionTile(
                  shape: const Border(),
                  collapsedShape: const Border(),
                  title: Text(q[0], style: const TextStyle(fontWeight: FontWeight.w700)),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  expandedCrossAxisAlignment: CrossAxisAlignment.start,
                  children: [Text(q[1], style: const TextStyle(height: 1.8))],
                ),
              ),
          ],
        ),
      );
}

const List<List<String>> _privacy = [
  ['تأیید شماره',
      'برای ثبت آگهی، شماره‌ی شما با تلگرام تأیید می‌شود. ربات فقط نام و شماره‌ی تلگرام شما را می‌گیرد و همان شماره به‌عنوان شماره‌ی تماس آگهی‌هایتان نمایش داده می‌شود.'],
  ['شماره تماس',
      'شماره‌ی شما فقط داخل آگهی‌هایی که خودتان منتشر می‌کنید نمایش داده می‌شود.'],
  ['اعلان پیام',
      'وقتی برنامه بسته است، ربات تلگرام فقط خبر می‌دهد که پیام تازه دارید و متن پیام را نمی‌فرستد. برای قطع آن می‌توانید ربات را در تلگرام مسدود کنید.'],
  ['موقعیت مکانی',
      'موقعیت فقط وقتی گرفته می‌شود که خودتان دکمه‌ی «موقعیت من» را بزنید. برای مرتب‌سازی «نزدیک من» هم فقط همان لحظه استفاده می‌شود و ذخیره نمی‌شود.'],
  ['ذخیره‌ی اطلاعات',
      'اگر برنامه به سرور وصل باشد، آگهی‌ها (با عکس، نام و شماره‌ی تماس داخل آگهی و موقعیتی که خودتان ثبت کرده‌اید) روی سرور ذخیره و برای همه نمایش داده می‌شود. پروفایل، نشان‌ها و بازدیدهای اخیر فقط روی گوشی شما می‌ماند.'],
];

const List<List<String>> _fraud = [
  ['پیش‌پرداخت نکنید', 'تا جنس یا ملک را از نزدیک ندیده‌اید، پول پیش‌پرداخت ندهید.'],
  ['جای عمومی', 'برای دیدن و معامله، جای عمومی و شلوغ را انتخاب کنید و تنها نروید.'],
  ['قیمت‌های غیرعادی', 'قیمتی که خیلی پایین‌تر از بازار است معمولاً نشانه‌ی کلاهبرداری است.'],
  ['اطلاعات شخصی', 'رمز، کد پیامک یا اطلاعات حساب بانکی و کیف پول موبایلی را به هیچ‌کس ندهید.'],
  ['گزارش', 'آگهی یا فروشنده‌ی مشکوک را با دکمه‌ی «گزارش آگهی» گزارش کنید.'],
];

class InfoPage extends StatelessWidget {
  final String title;
  final List<List<String>> sections;
  const InfoPage({super.key, required this.title, required this.sections});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final s in sections)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE4E9EC)),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s[0], style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  const SizedBox(height: 6),
                  Text(s[1], style: const TextStyle(height: 1.8)),
                ]),
              ),
          ],
        ),
      );
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  Future<bool> _confirm(BuildContext context, String title, String body) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('لغو')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('تأیید')),
        ],
      ),
    );
    return ok == true;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('تنظیمات')),
        body: ListenableBuilder(
          listenable: store,
          builder: (context, _) => ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: Column(children: [
                  ListTile(
                    leading: const Icon(Icons.history),
                    title: const Text('پاک کردن بازدیدهای اخیر'),
                    onTap: () async {
                      await store.clearRecent();
                      if (context.mounted) snack(context, 'پاک شد');
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.visibility_outlined),
                    title: const Text('نمایش دوباره‌ی آگهی‌های گزارش‌شده'),
                    subtitle: Text(trf('{0} آگهی پنهان است', [fa(store.reported.length)])),
                    onTap: () async {
                      await store.unhideReported();
                      if (context.mounted) snack(context, 'آگهی‌ها دوباره نمایش داده می‌شوند');
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.delete_forever_outlined, color: Colors.red),
                    title: const Text('حذف همه‌ی اطلاعات برنامه',
                        style: TextStyle(color: Colors.red)),
                    subtitle: const Text('پروفایل، آگهی‌ها و نشان‌ها پاک می‌شود'),
                    onTap: () async {
                      final ok = await _confirm(context, 'حذف همه‌ی اطلاعات',
                          'همه‌ی آگهی‌های شما، پروفایل و نشان‌ها از روی این گوشی پاک می‌شود. ادامه می‌دهید؟');
                      if (ok) {
                        await store.resetAll();
                        if (context.mounted) snack(context, 'همه‌ی اطلاعات پاک شد');
                      }
                    },
                  ),
                ]),
              ),
            ],
          ),
        ),
      );
}

// ───────────────────────── تأیید شماره با تلگرام

class TelegramVerifyPage extends StatefulWidget {
  const TelegramVerifyPage({super.key});
  @override
  State<TelegramVerifyPage> createState() => _TelegramVerifyPageState();
}

class _TelegramVerifyPageState extends State<TelegramVerifyPage>
    with WidgetsBindingObserver {
  bool _starting = false;
  bool _waiting = false;
  String? _error;
  Uri? _link;
  Timer? _timer;
  int _ticks = 0;
  bool _done = false; // تا بعد از تأیید، صفحه فقط یک بار بسته شود
  bool _checking = false; // جلوگیری از دو بررسی همزمان
  final _form = GlobalKey<FormState>();
  final TextEditingController _phone = TextEditingController();
  Country _country = countries.first;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _phone.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _waiting) _check();
  }

  Future<void> _check() async {
    if (_done || _checking) return;
    _checking = true;
    try {
      final ok = await store.checkVerified();
      if (!mounted || _done) return;
      if (ok) {
        _done = true;
        _timer?.cancel();
        Navigator.pop(context, true);
      }
    } finally {
      _checking = false;
    }
  }

  void _poll() {
    _timer?.cancel();
    _ticks = 0;
    _timer = Timer.periodic(const Duration(seconds: 3), (t) async {
      _ticks++;
      await _check();
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_ticks > 60) {
        t.cancel();
        setState(() {
          _waiting = false;
          _error = 'زمان تمام شد. دوباره امتحان کنید.';
        });
      }
    });
  }

  Future<void> _start() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      final full = composePhone(_country.dial, _phone.text);
      final link = await store.startTelegramVerify('+$full');
      final opened = await openTelegramLink(link);
      if (!mounted) return;
      setState(() {
        _starting = false;
        _waiting = true;
        _link = link;
        if (!opened) _error = 'تلگرام باز نشد؛ روی «باز کردن دوباره‌ی تلگرام» بزنید.';
      });
      _poll();
    } catch (e) {
      if (!mounted) return;
      final m = e.toString();
      setState(() {
        _starting = false;
        _error = 'شروع تأیید ناموفق بود. اینترنت و تنظیمات سرور را بررسی کنید.\n'
            '${m.length > 140 ? m.substring(0, 140) : m}';
      });
    }
  }

  Widget _step(String n, String t) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CircleAvatar(
              radius: 12,
              backgroundColor: kBrand,
              child: Text(n, style: const TextStyle(color: Colors.white, fontSize: 12))),
          const SizedBox(width: 10),
          Expanded(child: Text(t, style: const TextStyle(height: 1.6))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('تأیید شماره با تلگرام')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 24 + MediaQuery.of(context).padding.bottom),
        children: [
          const Icon(Icons.send_rounded, size: 70, color: kBrand),
          const SizedBox(height: 10),
          const Center(
            child: Text('شماره‌ی خود را تأیید کنید',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 16),
          _step('۱', 'کشور خود را انتخاب کنید و شماره‌ی تلگرام خود را بنویسید.'),
          _step('۲', 'دکمه‌ی «تأیید با تلگرام» را بزنید تا ربات باز شود و «Start» را بزنید.'),
          _step('۳', 'دکمه‌ی «ارسال شماره‌ی من» را لمس کنید. ربات شماره را با شماره‌ای که نوشتید مقایسه می‌کند.'),
          _step('۴', 'به برنامه برگردید؛ تأیید خودکار انجام می‌شود.'),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.red.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.red.shade200),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(Icons.warning_amber_rounded, color: Colors.red.shade700, size: 20),
                const SizedBox(width: 6),
                Text('آگاهی مهم',
                    style: TextStyle(
                        fontWeight: FontWeight.w800, color: Colors.red.shade800)),
              ]),
              const SizedBox(height: 6),
              const Text(
                '۱) اول کشور خود را انتخاب کنید تا کد کشور خودکار گذاشته شود، بعد شماره را بنویسید (صفر اول اشکالی ندارد). بدون کد کشور تأیید انجام نمی‌شود.\n'
                '۲) شماره‌ای که در برنامه می‌نویسید حتماً باید با شماره‌ی تلگرام شما یکی باشد؛ اگر یکی نباشد، ربات تأیید نمی‌کند.\n'
                '۳) هر شماره به‌طور پیش‌فرض یک آگهی فعال دارد؛ برای ثبت آگهی بیشتر با مدیر ارتباط بگیرید.',
                style: TextStyle(height: 1.8, fontSize: 13),
              ),
            ]),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: Colors.orange.shade50, borderRadius: BorderRadius.circular(12)),
            child: const Text(
              'این شماره به‌عنوان شماره‌ی تماس آگهی‌هایتان ثبت می‌شود و قابل تغییر نیست. '
              'این روش فقط برای کسانی است که تلگرام دارند. '
              'خبر پیام‌های تازه‌ی چت هم از همین ربات برایتان می‌آید (بدون متن پیام).',
              style: TextStyle(height: 1.7, fontSize: 13),
            ),
          ),
          const SizedBox(height: 20),
          if (!_waiting)
            Form(
              key: _form,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () async {
                      final r = await pickCountry(context, _country);
                      if (r != null) setState(() => _country = r);
                    },
                    child: Container(
                      height: 56,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFD9E0E4)),
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(_country.flag, style: const TextStyle(fontSize: 22)),
                        const SizedBox(width: 6),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text('+${_country.dial}',
                              style: const TextStyle(fontWeight: FontWeight.w700)),
                        ),
                        const Icon(Icons.arrow_drop_down),
                      ]),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _phone,
                      keyboardType: TextInputType.phone,
                      textDirection: TextDirection.ltr,
                      decoration: dec('شماره‌ی تلگرام', hint: '700123456', required: true),
                      validator: (v) => composePhone(_country.dial, v ?? '').isEmpty
                          ? tr('شماره را درست بنویسید')
                          : null,
                    ),
                  ),
                ]),
                ListenableBuilder(
                  listenable: _phone,
                  builder: (context, _) {
                    final full = composePhone(_country.dial, _phone.text);
                    if (full.isEmpty) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(trf('شماره‌ی کامل: +{0}', [full]),
                            style: TextStyle(color: Colors.green.shade700, fontWeight: FontWeight.w600)),
                      ),
                    );
                  },
                ),
              ]),
            ),
          if (!_waiting) const SizedBox(height: 14),
          if (_waiting) ...[
            const Center(child: CircularProgressIndicator()),
            const SizedBox(height: 12),
            const Center(child: Text('منتظر تأیید در تلگرام...')),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _link == null
                  ? null
                  : () => openTelegramLink(_link!),
              icon: const Icon(Icons.open_in_new),
              label: const Text('باز کردن دوباره‌ی تلگرام'),
            ),
            TextButton(
              onPressed: () {
                _timer?.cancel();
                setState(() {
                  _waiting = false;
                  _error = null;
                });
              },
              child: const Text('تغییر شماره'),
            ),
          ] else
            FilledButton.icon(
              onPressed: _starting ? null : _start,
              icon: _starting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.send),
              label: const Text('تأیید با تلگرام', style: TextStyle(fontSize: 16)),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, style: const TextStyle(color: Colors.red, height: 1.6)),
            ),
          const SizedBox(height: 10),
          Center(
            child: TextButton.icon(
              onPressed: () async {
                final ok = await Navigator.push<bool>(
                    context, MaterialPageRoute(builder: (_) => const ManualVerifyPage()));
                if (ok == true && context.mounted) Navigator.pop(context, true);
              },
              icon: const Icon(Icons.support_agent),
              label: const Text('تلگرام ندارم؟ تأیید شماره با مدیر'),
            ),
          ),
          const SizedBox(height: 14),
          const LegalConsent(),
        ],
      ),
    );
  }
}


// ───────────────────────── وضعیت اتصال به سرور (برای عیب‌یابی)

class ConnectionStatus extends StatelessWidget {
  const ConnectionStatus({super.key});

  Widget _row(String label, bool ok) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Icon(ok ? Icons.check_circle : Icons.cancel,
              size: 18, color: ok ? Colors.green : Colors.red),
          const SizedBox(width: 8),
          Expanded(child: Text(label, style: const TextStyle(fontSize: 13))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final key = Backend.anonKey;
    final keyShown = key.isEmpty ? '' : '${key.length < 10 ? key : key.substring(0, 10)}… (${key.length})';
    final host = Uri.tryParse(Backend.url)?.host ?? '';
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE4E9EC)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('وضعیت اتصال به سرور',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 8),
          _row('آدرس و کلید سرور داخل برنامه هست', Backend.enabled),
          _row('اتصال به سرور راه‌اندازی شد', store.remote),
          _row('ورود بی‌نام انجام شد', store.uid != null),
          _row('دریافت آگهی‌ها از سرور', store.remote && !store.refreshFailed),
          const SizedBox(height: 6),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              'url: ${host.isEmpty ? "-" : host}\nkey: ${keyShown.isEmpty ? "-" : keyShown}',
              style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700),
            ),
          ),
          if (store.initError != null || store.refreshError != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  [store.initError, store.refreshError]
                      .whereType<String>()
                      .map((e) => e.length > 200 ? e.substring(0, 200) : e)
                      .join('\n'),
                  style: const TextStyle(fontSize: 11, color: Colors.red),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

// ───────────────────────── چت و پیام‌ها

/// برای چت فقط یک نام لازم است (تأیید شماره لازم نیست).
Future<bool> ensureChatName(BuildContext context) async {
  if (!store.remote) return ensureProfile(context);
  if (store.profileName.trim().length >= 2) return true;
  final c = TextEditingController();
  final name = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('نام شما برای چت'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('این نام برای فروشنده دیده می‌شود.', style: TextStyle(height: 1.7)),
        const SizedBox(height: 10),
        TextField(controller: c, maxLength: 40, autofocus: true, decoration: dec('نام شما')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('لغو')),
        TextButton(
          onPressed: () {
            final v = c.text.trim();
            if (v.length >= 2) Navigator.pop(d, v);
          },
          child: const Text('تأیید'),
        ),
      ],
    ),
  );
  if (name == null) return false;
  await store.saveName(name);
  return true;
}

/// پیام خطای چت برای کاربر
String chatError(Object e, String fallback) {
  final m = e.toString();
  if (m.contains('chat_rate_limit')) {
    return tr('تعداد گفتگو یا پیام‌های شما زیاد است؛ کمی بعد دوباره امتحان کنید.');
  }
  if (m.contains('user_blocked')) {
    return tr('حساب شما مسدود شده است. برای پیگیری با پشتیبانی تماس بگیرید.');
  }
  return '${tr(fallback)}\n${m.length > 120 ? m.substring(0, 120) : m}';
}

Future<void> startChat(BuildContext context, Ad ad) async {
  if (!await ensureChatName(context)) return;
  if (!context.mounted) return;
  try {
    final id = await store.openConversation(ad.id);
    if (!context.mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatPage(
          convId: id,
          title: ad.title,
          adId: ad.id,
          adImage: ad.images.isNotEmpty ? ad.images.first : null,
          adPrice: ad.price,
          adCurrency: ad.currency,
          adCategory: ad.category,
          counterpart: ad.sellerName.trim().isEmpty ? tr('فروشنده') : ad.sellerName.trim(),
        ),
      ),
    );
  } catch (e) {
    if (!context.mounted) return;
    snack(context, chatError(e, 'باز کردن چت ناموفق بود.'));
  }
}

class ChatsPage extends StatefulWidget {
  const ChatsPage({super.key});
  @override
  State<ChatsPage> createState() => _ChatsPageState();
}

class _ChatsPageState extends State<ChatsPage> {
  List<Conversation> _items = [];
  bool _loading = true;
  String? _error;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _load();
    _t = Timer.periodic(const Duration(seconds: 12), (_) => _load());
    store.addListener(_onStore);
  }

  void _onStore() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _t?.cancel();
    store.removeListener(_onStore);
    super.dispose();
  }

  Future<void> _load() async {
    if (!store.chatReady) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final l = await store.loadConversations();
      if (!mounted) return;
      setState(() {
        _items = l;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  String _who(Conversation c) {
    final iAmBuyer = c.buyer == store.uid;
    if (!iAmBuyer) return c.buyerName.trim().isEmpty ? tr('خریدار') : c.buyerName.trim();
    return c.sellerName.trim().isEmpty ? tr('فروشنده') : c.sellerName.trim();
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (!store.remote) {
      body = ListView(children: const [
        SizedBox(
          height: 360,
          child: EmptyState(
              icon: Icons.chat_bubble_outline,
              text: 'چت وقتی فعال است که برنامه به سرور وصل باشد.'),
        ),
      ]);
    } else if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_error != null && _items.isEmpty) {
      body = ListView(children: [
        SizedBox(
          height: 360,
          child: EmptyState(
              icon: Icons.error_outline,
              text: '${tr('دریافت پیام‌ها ناموفق بود.')}\n${_error!.length > 100 ? _error!.substring(0, 100) : _error}'),
        ),
      ]);
    } else if (_items.isEmpty) {
      body = ListView(children: const [
        SizedBox(
          height: 360,
          child: EmptyState(
              icon: Icons.chat_bubble_outline,
              text: 'هنوز گفتگویی ندارید.\nاز صفحه‌ی هر آگهی روی «چت با فروشنده» بزنید.'),
        ),
      ]);
    } else {
      body = ListView(children: [
        for (final c in _items)
          Builder(builder: (context) {
            final n = store.unreadBy[c.id] ?? 0;
            final img = c.adImage;
            final who = _who(c);
            return ListTile(
              leading: (img != null && img.startsWith('http'))
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(img,
                          width: 52,
                          height: 52,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => CircleAvatar(
                              radius: 26,
                              backgroundColor: _avatarColor(who),
                              child: Text(String.fromCharCode(who.runes.first),
                                  style: const TextStyle(color: Colors.white))),
                        ),
                    )
                  : CircleAvatar(
                      radius: 26,
                      backgroundColor: _avatarColor(who),
                      child: Text(String.fromCharCode(who.runes.first),
                          style: const TextStyle(color: Colors.white, fontSize: 20)),
                    ),
              title: mat.Text(who,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: n > 0 ? FontWeight.w800 : FontWeight.w600)),
              subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                mat.Text(c.adTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                c.lastMessage.isEmpty
                    ? const Text('گفتگو را شروع کنید', maxLines: 1, overflow: TextOverflow.ellipsis)
                    : mat.Text(c.lastMessage, maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
              isThreeLine: true,
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(clock(c.lastAt),
                      style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600)),
                  if (n > 0) ...[
                    const SizedBox(height: 4),
                    Badge(label: Text(fa(n))),
                  ],
                ],
              ),
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ChatPage(
                      convId: c.id,
                      title: c.adTitle,
                      adId: c.adId,
                      adImage: c.adImage,
                      adPrice: c.adPrice,
                      adCurrency: c.adCurrency,
                      counterpart: who,
                    ),
                  ),
                );
                _load();
              },
            );
          }),
      ]);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('پیام‌ها', style: TextStyle(fontWeight: FontWeight.w800))),
      body: RefreshIndicator(onRefresh: _load, child: body),
    );
  }
}

class ChatPage extends StatefulWidget {
  final String convId;
  final String title;
  final String adId;
  final String? adImage;
  final double adPrice;
  final String adCurrency;
  final String adCategory;
  final String counterpart;
  const ChatPage({
    super.key,
    required this.convId,
    required this.title,
    required this.adId,
    this.adImage,
    this.adPrice = 0,
    this.adCurrency = 'AFN',
    this.adCategory = 'سایر',
    required this.counterpart,
  });
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  List<ChatMsg> _msgs = [];
  final TextEditingController _c = TextEditingController();
  final ScrollController _sc = ScrollController();
  Timer? _t;
  bool _sending = false;
  bool _loaded = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _t = Timer.periodic(const Duration(seconds: 3), (_) => _load());
  }

  @override
  void dispose() {
    _t?.cancel();
    _c.dispose();
    _sc.dispose();
    super.dispose();
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_sc.hasClients) _sc.jumpTo(_sc.position.maxScrollExtent);
      });

  Future<void> _load() async {
    try {
      final m = await store.loadMessages(widget.convId);
      if (!mounted) return;
      final changed = m.length != _msgs.length ||
          (m.isNotEmpty && _msgs.isNotEmpty && m.last.id != _msgs.last.id);
      setState(() {
        _loaded = true;
        _error = null;
        if (changed) _msgs = m;
      });
      if (changed) _toBottom();
      final me = store.uid;
      if (m.any((x) => x.sender != me && !x.read)) {
        await store.markRead(widget.convId);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loaded = true;
        _error = e.toString();
      });
    }
  }

  Future<void> _send() => _sendText(_c.text.trim());

  Future<void> _sendText(String text) async {
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await store.sendMessage(widget.convId, text);
      if (text == _c.text.trim()) _c.clear();
      await _load();
    } catch (e) {
      if (mounted) {
        snack(context, chatError(e, 'ارسال نشد.'));
      }
    }
    if (mounted) setState(() => _sending = false);
  }

  Future<void> _openAd() async {
    final ad = await store.adById(widget.adId);
    if (!mounted) return;
    if (ad == null) {
      snack(context, 'این آگهی دیگر موجود نیست.');
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => AdDetailPage(ad: ad)));
  }

  Widget _adStrip() {
    final img = widget.adImage;
    final cat = catOf(widget.adCategory);
    final placeholder = Container(
      color: cat.color.withAlpha(40),
      child: Icon(cat.icon, color: cat.color),
    );
    return Material(
      color: const Color(0xFFEFF2F4),
      child: InkWell(
        onTap: _openAd,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: 50,
                height: 50,
                child: (img != null && img.startsWith('http'))
                    ? Image.network(img,
                        fit: BoxFit.cover, errorBuilder: (_, __, ___) => placeholder)
                    : placeholder,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                mat.Text(widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                const SizedBox(height: 3),
                Text(money(widget.adPrice, widget.adCurrency),
                    style: const TextStyle(
                        color: kBrand, fontWeight: FontWeight.w700, fontSize: 12.5)),
              ]),
            ),
            const Icon(Icons.chevron_left, color: Colors.grey),
          ]),
        ),
      ),
    );
  }

  Widget _dateChip(DateTime d) => Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 10),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          decoration: BoxDecoration(
              color: const Color(0xFFE6EBEE), borderRadius: BorderRadius.circular(12)),
          child: Text(dayLabel(d),
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final me = store.uid;
    final bottom = MediaQuery.of(context).padding.bottom;
    final who = widget.counterpart;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'ad') {
                _openAd();
              } else if (v == 'report') {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: const Text('گزارش آگهی'),
                    content: const Text('این آگهی مشکوک یا نادرست است؟ از لیست شما پنهان می‌شود.'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('لغو')),
                      TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('گزارش')),
                    ],
                  ),
                );
                if (ok == true) {
                  await store.report(widget.adId);
                  if (mounted) Navigator.pop(context);
                }
              }
            },
            itemBuilder: (_) => const <PopupMenuEntry<String>>[
              PopupMenuItem(value: 'ad', child: Text('مشاهده‌ی آگهی')),
              PopupMenuItem(value: 'report', child: Text('گزارش آگهی')),
            ],
          ),
        ],
        title: Row(children: [
          CircleAvatar(
            radius: 19,
            backgroundColor: _avatarColor(who),
            child: Text(String.fromCharCode(who.runes.first),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                mat.Text(who,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                Text('گفتگو درباره‌ی این آگهی',
                    style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600)),
              ],
            ),
          ),
        ]),
      ),
      body: Column(children: [
        _adStrip(),
        Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
              color: const Color(0xFFFFEFE2), borderRadius: BorderRadius.circular(12)),
          child: const Text(
            'برای امنیت، پیش از دیدن جنس پول پیش‌پرداخت نکنید و اطلاعات مهم و شخصی (رمز، کد پیامک، اطلاعات بانکی) را در چت ننویسید.',
            style: TextStyle(fontSize: 12.5, height: 1.8),
          ),
        ),
        Expanded(
          child: !_loaded
              ? const Center(child: CircularProgressIndicator())
              : (_msgs.isEmpty
                  ? EmptyState(
                      icon: Icons.chat_bubble_outline,
                      text: _error != null
                          ? 'دریافت پیام‌ها ناموفق بود.'
                          : 'اولین پیام را بنویسید.')
                  : ListView.builder(
                      controller: _sc,
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                      itemCount: _msgs.length,
                      itemBuilder: (_, i) {
                        final m = _msgs[i];
                        final mine = m.sender == me;
                        final newDay = i == 0 || !sameDay(_msgs[i - 1].at, m.at);
                        return Column(children: [
                          if (newDay) _dateChip(m.at),
                          Align(
                            alignment: mine
                                ? AlignmentDirectional.centerStart
                                : AlignmentDirectional.centerEnd,
                            child: Container(
                              constraints: BoxConstraints(
                                  maxWidth: MediaQuery.of(context).size.width * 0.78),
                              margin: const EdgeInsets.symmetric(vertical: 3),
                              padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                              decoration: BoxDecoration(
                                color: mine ? const Color(0xFFD6EDF1) : const Color(0xFFF0F1F2),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  mat.Text(m.body,
                                      style: TextStyle(
                                          color: Colors.black87,
                                          height: 1.6)),
                                  const SizedBox(height: 2),
                                  Row(mainAxisSize: MainAxisSize.min, children: [
                                    Text(clock(m.at),
                                        style: TextStyle(
                                            fontSize: 10.5,
                                            color: Colors.grey.shade600)),
                                    if (mine) ...[
                                      const SizedBox(width: 4),
                                      Icon(m.read ? Icons.done_all : Icons.done,
                                          size: 14, color: m.read ? kBrand : Colors.grey.shade500),
                                    ],
                                  ]),
                                ],
                              ),
                            ),
                          ),
                        ]);
                      },
                    )),
        ),
        ColoredBox(
          color: Colors.white,
          child: SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              children: [
                for (final q in const ['سلام', 'هنوز موجوده؟', 'آخرین قیمت؟', 'کجا می‌تونم ببینمش؟'])
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ActionChip(
                      label: Text(q, style: const TextStyle(fontSize: 13)),
                      onPressed: _sending ? null : () => _sendText(q),
                      backgroundColor: Colors.white,
                      side: BorderSide(color: Colors.grey.shade400),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Container(
          color: Colors.white,
          padding: EdgeInsets.fromLTRB(10, 0, 10, 8 + bottom),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: TextField(
                controller: _c,
                minLines: 1,
                maxLines: 4,
                maxLength: 2000,
                decoration: InputDecoration(
                  hintText: tr('پیام بنویسید...'),
                  counterText: '',
                  filled: true,
                  fillColor: const Color(0xFFF1F3F4),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: _sending ? null : _send,
              icon: _sending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.send),
            ),
          ]),
        ),
      ]),
    );
  }
}

// ───────────────────────── قوانین

class LegalLinks extends StatelessWidget {
  const LegalLinks({super.key});
  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined, color: kBrand),
            title: const Text('حریم خصوصی'),
            trailing: const Icon(Icons.chevron_left),
            onTap: () => openLegal(context, true),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.description_outlined, color: kBrand),
            title: const Text('شرایط استفاده'),
            trailing: const Icon(Icons.chevron_left),
            onTap: () => openLegal(context, false),
          ),
        ]),
      );
}

class LegalConsent extends StatelessWidget {
  const LegalConsent({super.key});
  @override
  Widget build(BuildContext context) {
    const link = TextStyle(color: kBrand, fontWeight: FontWeight.w700, fontSize: 12.5);
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('با ادامه دادن، ', style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700)),
        InkWell(
            onTap: () => openLegal(context, false),
            child: const Text('شرایط استفاده', style: link)),
        Text(' و ', style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700)),
        InkWell(
            onTap: () => openLegal(context, true),
            child: const Text('حریم خصوصی', style: link)),
        Text(' را می‌پذیرید.', style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700)),
      ],
    );
  }
}


// ───────────────────────── ارتباط با مدیر

class ContactPage extends StatelessWidget {
  const ContactPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('ارتباط با مدیر')),
        body: ListView(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 24 + MediaQuery.of(context).padding.bottom),
          children: const [
            Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                'برای ثبت آگهی بیشتر یا هر مشکل دیگر، از یکی از راه‌های زیر پیام بدهید. لطفاً شماره‌ای که با آن ثبت‌نام کرده‌اید را هم بنویسید.',
                style: TextStyle(height: 1.8),
              ),
            ),
            ContactSection(),
          ],
        ),
      );
}


Future<Country?> pickCountry(BuildContext context, Country current) {
  return showModalBottomSheet<Country>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => _CountrySheet(current: current),
  );
}

class _CountrySheet extends StatefulWidget {
  final Country current;
  const _CountrySheet({required this.current});
  @override
  State<_CountrySheet> createState() => _CountrySheetState();
}

class _CountrySheetState extends State<_CountrySheet> {
  String q = '';

  @override
  Widget build(BuildContext context) {
    final items = countries
        .where((c) => q.isEmpty || c.name.contains(q.trim()) || c.dial.contains(q.trim()))
        .toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.72,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              onChanged: (v) => setState(() => q = v),
              decoration: dec('جستجوی کشور').copyWith(prefixIcon: const Icon(Icons.search)),
            ),
          ),
          Expanded(
            child: ListView(children: [
              for (final c in items)
                ListTile(
                  leading: Text(c.flag, style: const TextStyle(fontSize: 26)),
                  title: Text(c.name),
                  trailing: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text('+${c.dial}',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  selected: c == widget.current,
                  onTap: () => Navigator.pop(context, c),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}


// ───────────────────────── پنل مدیر داخل اپ (ورود مخفی: ۷ بار لمس شماره‌ی نسخه)

class VersionTap extends StatefulWidget {
  const VersionTap({super.key});
  @override
  State<VersionTap> createState() => _VersionTapState();
}

class _VersionTapState extends State<VersionTap> {
  int _n = 0;
  Timer? _t;

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        _t?.cancel();
        _n++;
        if (_n >= 7) {
          _n = 0;
          Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminPanelPage()));
        } else {
          _t = Timer(const Duration(seconds: 3), () => _n = 0);
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
        child: Text(trf('نسخه {0}', [fa('5.5.0')]), style: TextStyle(color: Colors.grey.shade600)),
      ),
    );
  }
}

class AdminPanelPage extends StatefulWidget {
  /// true = برنامه‌ی مدیرِ جدا (بدون نوار بالای اپ)
  final bool standalone;
  const AdminPanelPage({super.key, this.standalone = false});
  @override
  State<AdminPanelPage> createState() => _AdminPanelPageState();
}

class _AdminPanelPageState extends State<AdminPanelPage> {
  WebViewController? _c;
  bool _loading = true;
  String? _err;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      var html = await rootBundle.loadString('assets/admin/admin.html');
      if (Backend.enabled) {
        html = html
            .replaceFirst(RegExp(r"const DEFAULT_URL = '[^']*';"), "const DEFAULT_URL = '${Backend.url}';")
            .replaceFirst("const DEFAULT_KEY = '';", "const DEFAULT_KEY = '${Backend.anonKey}';");
      }
      final c = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(const Color(0xFFEFF4F7))
        ..setNavigationDelegate(NavigationDelegate(onPageFinished: (_) {
          if (mounted) setState(() => _loading = false);
        }))
        ..loadHtmlString(html, baseUrl: 'https://localhost/');
      if (!mounted) return;
      setState(() => _c = c);
    } catch (e) {
      if (mounted) {
        setState(() {
          _err = e.toString();
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.standalone) {
      return Scaffold(
        backgroundColor: const Color(0xFF0C161C),
        body: SafeArea(
          child: _err != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_err!)))
              : (_c == null
                  ? const Center(child: CircularProgressIndicator())
                  : Stack(children: [
                      WebViewWidget(controller: _c!),
                      if (_loading) const Center(child: CircularProgressIndicator()),
                    ])),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('پنل مدیر')),
      body: _err != null
          ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_err!)))
          : (_c == null
              ? const Center(child: CircularProgressIndicator())
              : Stack(children: [
                  WebViewWidget(controller: _c!),
                  if (_loading) const Center(child: CircularProgressIndicator()),
                ])),
    );
  }
}


// ───────────────────────── انتخاب زبان

class LanguagePage extends StatelessWidget {
  final bool first;
  const LanguagePage({super.key, this.first = false});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: first ? null : AppBar(title: const Text('زبان برنامه')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (first) ...[
                  const Icon(Icons.storefront, size: 72, color: kBrand),
                  const SizedBox(height: 10),
                  const Text('افغان دیوار',
                      style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 18),
                  Text('زبان خود را انتخاب کنید  ·  Choose your language',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey.shade700, height: 1.8)),
                  const SizedBox(height: 18),
                ],
                for (final l in kLangs)
                  Card(
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                      leading: const Icon(Icons.language, color: kBrand),
                      title: Text(l.native,
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                      trailing: l.lang == L.i.lang && L.i.chosen
                          ? const Icon(Icons.check_circle, color: kBrand)
                          : null,
                      onTap: () => L.i.set(l.lang),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}


// ───────────────────────── تأیید شماره با مدیر (برای کسی که تلگرام ندارد)

class ManualVerifyPage extends StatefulWidget {
  const ManualVerifyPage({super.key});
  @override
  State<ManualVerifyPage> createState() => _ManualVerifyPageState();
}

class _ManualVerifyPageState extends State<ManualVerifyPage> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  Country _country = countries.first;
  String? _code;
  String? _shownPhone;
  bool _busy = false;
  bool _loading = true;
  bool _rejected = false;
  bool _done = false;
  bool _checking = false;
  String? _error;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (store.profileName.trim().isNotEmpty) _name.text = store.profileName;
    _restore();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    try {
      final r = await store.myManualVerification();
      if (!mounted) return;
      if (r != null && r['status'] == 'pending') {
        _code = '${r['code']}';
        _shownPhone = '${r['phone']}';
        _startPolling();
      } else if (r != null && r['status'] == 'rejected') {
        _rejected = true;
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  void _startPolling() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 8), (_) => _poll());
  }

  Future<void> _poll() async {
    if (_done || _checking) return;
    _checking = true;
    try {
      if (await store.checkVerified()) {
        if (!mounted || _done) return;
        _done = true;
        _timer?.cancel();
        Navigator.pop(context, true);
        return;
      }
      final r = await store.myManualVerification();
      if (!mounted) return;
      if (r != null && r['status'] == 'rejected') {
        _timer?.cancel();
        setState(() {
          _code = null;
          _rejected = true;
        });
      }
    } catch (_) {
    } finally {
      _checking = false;
    }
  }

  Future<void> _request() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
      _rejected = false;
    });
    try {
      final full = '+${composePhone(_country.dial, _phone.text)}';
      final code = await store.requestManualVerification(full, _name.text.trim());
      if (!mounted) return;
      setState(() {
        _busy = false;
        _code = code;
        _shownPhone = full;
      });
      _startPolling();
    } catch (e) {
      if (!mounted) return;
      final m = e.toString();
      String msg;
      if (m.contains('already_verified')) {
        msg = tr('شماره‌ی شما قبلاً تأیید شده است.');
        await store.checkVerified();
      } else if (m.contains('too_many_requests')) {
        msg = tr('تعداد درخواست‌ها زیاد است؛ فردا دوباره امتحان کنید.');
      } else if (m.contains('user_blocked')) {
        msg = tr('حساب شما مسدود شده است. برای پیگیری با پشتیبانی تماس بگیرید.');
      } else {
        msg = tr('درخواست ناموفق بود. اینترنت را بررسی کنید.');
      }
      setState(() {
        _busy = false;
        _error = msg;
      });
    }
  }

  void _again() => setState(() {
        _timer?.cancel();
        _code = null;
        _rejected = false;
        _error = null;
      });

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;
    return Scaffold(
      appBar: AppBar(title: const Text('تأیید شماره با مدیر')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: EdgeInsets.fromLTRB(20, 14, 20, 24 + bottom),
              children: _code == null ? _formView() : _codeView(),
            ),
    );
  }

  List<Widget> _formView() => [
        const Icon(Icons.support_agent, size: 64, color: kBrand),
        const SizedBox(height: 10),
        const Text(
          'اگر تلگرام ندارید، شماره‌ی خود را با کمک مدیر تأیید کنید. نام و شماره‌ی خود را بنویسید تا یک کد بگیرید.',
          style: TextStyle(height: 1.8),
        ),
        const SizedBox(height: 16),
        if (_rejected)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: Colors.red.shade50, borderRadius: BorderRadius.circular(12)),
            child: const Text('درخواست شما رد شد. می‌توانید دوباره درخواست بدهید یا با مدیر تماس بگیرید.',
                style: TextStyle(height: 1.7)),
          ),
        Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextFormField(
              controller: _name,
              maxLength: 40,
              decoration: dec('نام شما', hint: 'نام خود را بنویسید', required: true),
              validator: (v) => (v == null || v.trim().length < 2) ? tr('نام خود را بنویسید') : null,
            ),
            const SizedBox(height: 6),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () async {
                  final r = await pickCountry(context, _country);
                  if (r != null) setState(() => _country = r);
                },
                child: Container(
                  height: 56,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFD9E0E4)),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(_country.flag, style: const TextStyle(fontSize: 22)),
                    const SizedBox(width: 6),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text('+${_country.dial}',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    const Icon(Icons.arrow_drop_down),
                  ]),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                  decoration: dec('شماره‌ی تماس', hint: '700123456', required: true),
                  validator: (v) => composePhone(_country.dial, v ?? '').isEmpty
                      ? tr('شماره را درست بنویسید')
                      : null,
                ),
              ),
            ]),
          ]),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(_error!, style: const TextStyle(color: Colors.red, height: 1.6)),
          ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _busy ? null : _request,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          child: _busy
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
              : const Text('درخواست تأیید'),
        ),
      ];

  List<Widget> _codeView() => [
        const Icon(Icons.verified_user_outlined, size: 64, color: kBrand),
        const SizedBox(height: 10),
        const Center(
          child: Text('کد تأیید شما',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 18),
          decoration: BoxDecoration(
            color: kBrand.withAlpha(20),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: kBrand.withAlpha(80)),
          ),
          child: Column(children: [
            Directionality(
              textDirection: TextDirection.ltr,
              child: mat.Text(_code!,
                  style: const TextStyle(
                      fontSize: 40, fontWeight: FontWeight.w800, letterSpacing: 8, color: kBrand)),
            ),
            if (_shownPhone != null)
              Directionality(
                textDirection: TextDirection.ltr,
                child: mat.Text(_shownPhone!,
                    style: TextStyle(color: Colors.grey.shade700, fontWeight: FontWeight.w600)),
              ),
            TextButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: _code!));
                if (context.mounted) snack(context, tr('کپی شد'));
              },
              icon: const Icon(Icons.copy, size: 18),
              label: const Text('کپی'),
            ),
          ]),
        ),
        const SizedBox(height: 14),
        const Text(
          'این کد را همراه با شماره‌ای که نوشتید برای مدیر بفرستید (از یکی از راه‌های زیر). مدیر بعد از بررسی شماره‌ی شما را تأیید می‌کند و می‌توانید آگهی ثبت کنید.',
          style: TextStyle(height: 1.8),
        ),
        const SizedBox(height: 12),
        const ContactSection(),
        const SizedBox(height: 16),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const SizedBox(
              width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: 10),
          Text('در انتظار تأیید مدیر...', style: TextStyle(color: Colors.grey.shade700)),
        ]),
        const SizedBox(height: 10),
        Center(child: TextButton(onPressed: _again, child: const Text('درخواست جدید'))),
      ];
}
