import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:flutter/material.dart' as m;
import 'package:shared_preferences/shared_preferences.dart';
import 'i18n_data.dart';

/// زبان‌های برنامه: دری (پیش‌فرض)، پشتو، انگلیسی، عربی
enum AppLang { fa, ps, en, ar }

class LangInfo {
  final AppLang lang;
  final String code;
  final String native;
  const LangInfo(this.lang, this.code, this.native);
}

const List<LangInfo> kLangs = [
  LangInfo(AppLang.fa, 'fa', 'دری'),
  LangInfo(AppLang.ps, 'ps', 'پښتو'),
  LangInfo(AppLang.en, 'en', 'English'),
  LangInfo(AppLang.ar, 'ar', 'العربية'),
];

class L extends ChangeNotifier {
  static final L i = L._();
  L._();

  AppLang lang = AppLang.fa;
  bool chosen = false;

  bool get rtl => lang != AppLang.en;
  m.TextDirection get dir => rtl ? m.TextDirection.rtl : m.TextDirection.ltr;
  String get comma => lang == AppLang.en ? ', ' : '، ';
  String get thousands => lang == AppLang.en ? ',' : '٬';

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    final c = p.getString('lang');
    if (c != null) {
      for (final l in kLangs) {
        if (l.code == c) {
          lang = l.lang;
          chosen = true;
        }
      }
    }
  }

  Future<void> set(AppLang l) async {
    lang = l;
    chosen = true;
    final p = await SharedPreferences.getInstance();
    await p.setString('lang', kLangs.firstWhere((x) => x.lang == l).code);
    notifyListeners();
  }
}

const String _pers = '۰۱۲۳۴۵۶۷۸۹';
const String _arab = '٠١٢٣٤٥٦٧٨٩';

/// همه‌ی ارقام (لاتین، فارسی، عربی) را به سبک ارقام زبان فعلی درمی‌آورد.
String digits(String s) {
  final lang = L.i.lang;
  final sb = StringBuffer();
  for (final r in s.runes) {
    final ch = String.fromCharCode(r);
    var d = '0123456789'.indexOf(ch);
    if (d < 0) d = _pers.indexOf(ch);
    if (d < 0) d = _arab.indexOf(ch);
    if (d < 0) {
      sb.write(ch);
    } else if (lang == AppLang.en) {
      sb.write(d);
    } else if (lang == AppLang.ar) {
      sb.write(_arab[d]);
    } else {
      sb.write(_pers[d]);
    }
  }
  return sb.toString();
}

/// فقط ارقام فارسی/عربی داخل متن‌های ثابت را به سبک زبان فعلی درمی‌آورد؛
/// ارقام لاتین (شماره تلفن، ایمیل و ...) دست‌نخورده می‌ماند.
String ld(String s) {
  final lang = L.i.lang;
  final sb = StringBuffer();
  for (final r in s.runes) {
    final ch = String.fromCharCode(r);
    var d = _pers.indexOf(ch);
    if (d < 0) d = _arab.indexOf(ch);
    if (d < 0) {
      sb.write(ch);
    } else if (lang == AppLang.en) {
      sb.write(d);
    } else if (lang == AppLang.ar) {
      sb.write(_arab[d]);
    } else {
      sb.write(_pers[d]);
    }
  }
  return sb.toString();
}

/// ترجمه‌ی یک متن فارسی (کلید) به زبان فعلی؛ اگر ترجمه نبود، همان متن را برمی‌گرداند.
String tr(String s) {
  final l = L.i.lang;
  if (l == AppLang.fa || s.isEmpty) return s;
  final v = kTr[s] ?? kTr[s.trim()];
  if (v == null) return s;
  final t = v[l.index - 1];
  return t.isEmpty ? s : t;
}

/// ترجمه‌ی الگوی متنی با جاگذاری {0}، {1}، ...
String trf(String template, List<Object> args) {
  var s = tr(template);
  for (var i = 0; i < args.length; i++) {
    s = s.replaceAll('{$i}', args[i].toString());
  }
  return s;
}

/// جایگزین Text فلاتر: متن را خودکار به زبان فعلی ترجمه می‌کند.
class Text extends m.StatelessWidget {
  final String? data;
  final m.InlineSpan? textSpan;
  final m.TextStyle? style;
  final m.TextAlign? textAlign;
  final m.TextOverflow? overflow;
  final int? maxLines;

  const Text(String this.data, {super.key, this.style, this.textAlign, this.overflow, this.maxLines})
      : textSpan = null;

  const Text.rich(m.InlineSpan this.textSpan,
      {super.key, this.style, this.textAlign, this.overflow, this.maxLines})
      : data = null;

  @override
  m.Widget build(m.BuildContext context) {
    if (textSpan != null) {
      return m.Text.rich(_trSpan(textSpan!),
          style: style, textAlign: textAlign, overflow: overflow, maxLines: maxLines);
    }
    return m.Text(ld(tr(data!)),
        style: style, textAlign: textAlign, overflow: overflow, maxLines: maxLines);
  }
}

m.InlineSpan _trSpan(m.InlineSpan s) {
  if (s is m.TextSpan) {
    return m.TextSpan(
      text: s.text == null ? null : ld(tr(s.text!)),
      children: s.children?.map(_trSpan).toList(),
      style: s.style,
      recognizer: s.recognizer,
      semanticsLabel: s.semanticsLabel,
    );
  }
  return s;
}
