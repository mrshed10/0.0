# ملصقات تيليجرام ← واتساب

تطبيق Android أصلي (Kotlin + Jetpack Compose) يجلب حزمة ملصقات من تيليجرام عبر Bot API،
ويحوّلها تلقائياً لتطابق شروط واتساب، ثم يضيفها مباشرة إلى واتساب أو واتساب بزنس.

## طريقة الاستخدام

1. أنشئ بوتاً من [@BotFather](https://t.me/BotFather) وانسخ التوكن، ثم الصقه في التطبيق واضغط **حفظ** (يُحفظ محلياً في SharedPreferences).
2. الصق رابط الحزمة (`t.me/addstickers/...`) أو شاركه من تيليجرام إلى التطبيق مباشرة، ثم اضغط **جلب الحزمة**.
3. تظهر الملصقات في شبكة وعلى كل منها علامة اختيار، وكلها **غير محددة** افتراضياً.
   استخدم **تحديد الكل** و**إلغاء التحديد**، ويعرض العداد "تم اختيار: X ملصق".
4. من الشريط السفلي:
   - **إرسال المحدد إلى واتساب**: إذا كان العدد من 3 إلى 30 يُحوَّل كحزمة ويفتح واتساب مباشرة.
     إذا كان أقل من 3 يظهر تنبيه بشرط واتساب، وإذا كان أكثر من 30 يُقسَّم إلى عدة حزم تُضاف بالتتابع.
   - **حفظ في حزمتي المخصصة**: يحفظ الملصقات المختارة، ولو ملصقاً واحداً، بعد تحويلها.
5. تبويب **حزمتي المخصصة** يجمع ملصقات مفردة من حزم مختلفة، ويمكنك حذف أي ملصق منه. يتفعّل زر
   **إضافة الحزمة المخصصة إلى واتساب** عند الوصول إلى 3 ملصقات من النوع نفسه.
   للحزمة معرّف ثابت، ويزيد `image_data_version` مع كل تعديل، فتُحدَّث في واتساب عند إعادة الضغط على الزر.

> واتساب لا يسمح بخلط الملصقات الثابتة والمتحركة في حزمة واحدة، لذلك يُشترط 3 على الأقل من كل نوع مختار،
> وتصبح حزمتي المخصصة حزمتين عند وجود النوعين: "حزمتي المخصصة" و"حزمتي المخصصة • متحركة".

## ما الذي يحدث في التحويل

| الشرط (واتساب) | التنفيذ |
|---|---|
| 512×512، خلفية شفافة، الحفاظ على النسبة | الرسم في منتصف لوحة شفافة بأكبر مقاس يحافظ على النسبة (`StickerConverter.drawFitted`) |
| WebP ثابت < 100KB | WebP بلا فقد إن كان أقل من 100KB، وإلا خفض الجودة تدريجياً |
| WebP متحرك < 500KB، مدة ≤ 10 ثوانٍ، إطار ≥ 8ms | رسم TGS بمكتبة Lottie، أو استخراج إطارات WebM، ثم تجميعها بـ `AnimatedWebpMuxer` (VP8X/ANIM/ANMF بلغة Kotlin فقط) مع خفض الإطارات/الجودة حتى يناسب الحجم، ودمج الإطارات المتطابقة |
| أيقونة الحزمة 96×96 < 50KB | PNG من إطار الملصق الأول |
| 3 إلى 30 ملصقاً لكل حزمة | تنبيه إذا كان العدد أقل من 3، والتقسيم إلى حزم متقاربة الحجم فوق 30 (31 ← 16 + 15) |
| عدم خلط الثابت والمتحرك | فصل كل نوع في حزم مستقلة |

## التكامل مع واتساب

يستخدم واجهة الملصقات الرسمية (نفس عقد [WhatsApp/stickers](https://github.com/WhatsApp/stickers)):

- `StickerContentProvider` بالسلطة `com.tgstickers.wa.stickercontentprovider`، محمي بإذن `com.whatsapp.sticker.READ`،
  ويقدّم المسارات `metadata` و`stickers/<id>` و`stickers_asset/<id>/<file>`.
- Intent بالإجراء `com.whatsapp.intent.action.ENABLE_STICKER_PACK` مع `sticker_pack_id` و`sticker_pack_authority` و`sticker_pack_name`،
  موجّه إلى `com.whatsapp` أو `com.whatsapp.w4b`.
- قراءة حالة "مضافة" من `<package>.provider.sticker_whitelist_check`.

## حدود معروفة

- **ملصقات الفيديو (WebM):** مفكّكات VP9 في أندرويد لا تدعم قناة الشفافية، لذلك قد تظهر خلفيتها سوداء.
- الحزم المحذوفة من التطبيق قد تبقى ظاهرة في واتساب حتى يحدّث ذاكرته.
- استخدم الملصقات وفق حقوق أصحابها.

## الهيكلة

```
com.tgstickers.wa/
├── telegram/   TelegramApi (getStickerSet / getFile / تنزيل) + StickerLink (تحليل الروابط)
├── convert/    StickerConverter (ثابت/TGS/WebM) + AnimatedWebpMuxer + WhatsAppSpec
├── whatsapp/   StickerContentProvider + StickerPackStore + CustomCollectionStore + PackBuilder + PackSplitter + WhatsAppHelper
├── ui/         MainViewModel + MainScreen (تبويبان) + ImportTab + CustomTab (Compose، RTL)
└── MainActivity.kt
```

## البناء

```bash
./gradlew :stickers:testDebugUnitTest   # اختبارات التقسيم وتحليل الروابط وحاوية WebP المتحركة
./gradlew :stickers:assembleDebug       # stickers/build/outputs/apk/debug/stickers-debug.apk
```
