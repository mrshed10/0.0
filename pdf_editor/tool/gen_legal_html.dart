// Generates docs/privacy-policy.html and docs/terms.html from the in-app
// texts, for hosting (Google Play needs a public privacy policy URL).
// Run: dart run tool/gen_legal_html.dart
import 'dart:io';

import 'package:arabic_pdf_editor/features/legal/legal_texts.dart';

String _esc(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

String _section(String lang, String title, List<LegalSection> sections, String date) {
  final rtl = lang == 'ar';
  final b = StringBuffer()
    ..writeln('<section lang="$lang" dir="${rtl ? 'rtl' : 'ltr'}" id="$lang">')
    ..writeln('<h1>${_esc(title)}</h1>')
    ..writeln('<p class="date">${rtl ? 'تاريخ السريان' : 'Effective date'}: ${_esc(date)}</p>');
  for (final (h, body) in sections) {
    b.writeln('<h2>${_esc(h)}</h2>');
    for (final para in body.split('\n')) {
      b.writeln('<p>${_esc(para)}</p>');
    }
  }
  return (b..writeln('</section>')).toString();
}

String _page(String pageTitle, String arTitle, String enTitle, LegalDoc doc) => '''<!DOCTYPE html>
<html lang="ar">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${_esc(pageTitle)}</title>
<style>
body{font-family:"Noto Naskh Arabic","Segoe UI",Tahoma,Arial,sans-serif;line-height:1.8;color:#1b1b1f;background:#fafafa;margin:0}
main{max-width:820px;margin:0 auto;padding:24px 20px 48px}
nav{text-align:center;margin-bottom:16px}nav a{margin:0 10px}
section{background:#fff;border:1px solid #e3e3e8;border-radius:12px;padding:8px 24px 16px;margin-bottom:24px}
h1{font-size:1.5em}h2{font-size:1.1em;color:#1565c0;margin-top:1.4em}.date{color:#666;font-size:.9em}
footer{text-align:center;color:#666;font-size:.9em}
</style>
</head>
<body>
<main>
<nav><a href="#ar">العربية</a> | <a href="#en">English</a></nav>
${_section('ar', arTitle, legalSections(doc, arabic: true), kLegalDateAr)}
${_section('en', enTitle, legalSections(doc, arabic: false), kLegalDateEn)}
<footer>المحرّر العربي للـ PDF — مرشد الصالحي · Arabic PDF Editor — Murshed Al-Salehi</footer>
</main>
</body>
</html>
''';

void main() {
  File('docs/privacy-policy.html').writeAsStringSync(
    _page('سياسة الخصوصية · Privacy Policy', 'سياسة الخصوصية', 'Privacy Policy', LegalDoc.privacy),
  );
  File('docs/terms.html').writeAsStringSync(
    _page(
      'شروط الاستخدام · Terms of Use',
      'شروط الاستخدام وإخلاء المسؤولية',
      'Terms of Use & Disclaimer',
      LegalDoc.terms,
    ),
  );
  stdout.writeln('wrote docs/privacy-policy.html and docs/terms.html');
}
