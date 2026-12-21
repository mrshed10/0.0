# دليل النشر على Google Play — الإصدار 3.0.0

## 1) مفتاح الرفع (مرة واحدة فقط)
```bash
keytool -genkey -v -keystore ~/upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```
احفظ الملف وكلمات المرور في مكان آمن (فقدانه يمنع تحديث التطبيق إلا عبر طلب إعادة تعيين من Google).
ثم أنشئ `pdf_editor/android/key.properties` (مُستبعد من git):
```
storeFile=/home/you/upload-keystore.jks
storePassword=...
keyAlias=upload
keyPassword=...
```
بدون هذا الملف تُوقَّع نسخ release بمفتاح debug، وGoogle Play يرفضها.

## 2) البناء
```bash
cd pdf_editor
flutter build appbundle --release        # build/app/outputs/bundle/release/app-release.aab ← يُرفع إلى Play
flutter build apk --release --split-per-abi   # APK لكل معالج للتوزيع المباشر
```
فعّل **Play App Signing** عند أول رفع.

## 3) سياسة الخصوصية (رابط إلزامي)
الملف الجاهز: `docs/privacy-policy.html` (وشروط الاستخدام: `docs/terms.html`)، بالعربية والإنجليزية.
استضفه على أي رابط عام، مثلاً GitHub Pages أو Google Sites، وضع الرابط في Play Console ← محتوى التطبيق ← سياسة الخصوصية.
لإعادة توليدهما بعد تعديل النصوص في `lib/features/legal/legal_texts.dart`:
```bash
dart run tool/gen_legal_html.dart
```

## 4) نموذج أمان البيانات (Data safety)
- هل يجمع التطبيق أو يشارك أي بيانات مستخدم؟ **لا** (كل المعالجة على الجهاز).
- الاتصالات الشبكية الوحيدة: تنزيل بيانات لغة OCR العامة من GitHub، وتنزيل خط من رابط يُدخله المستخدم — بطلب منه، دون إرسال بيانات.
- لا إعلانات، لا تحليلات، لا حسابات.

## 5) ملاحظات أخرى
- تصنيف المحتوى: أداة إنتاجية، بلا محتوى حساس.
- الفئة المقترحة: الإنتاجية (Productivity).
- ترخيص Syncfusion المجتمعي مطلوب قبل النشر (انظر README).
- اسم المطوّر في المتجر وداخل التطبيق: **مرشد الصالحي**.
