# ريموت الراوتر (Router Remote)

تطبيق Android بصلاحيات الروت (Kotlin + Jetpack Compose + Material 3، واجهة عربية RTL) للتحكم الكامل
بجوال يعمل كراوتر 5G بلا شاشة، من أي متصفح (Android / iPhone / Windows) عبر الشبكة المحلية أو Tailscale.

- **بلا MediaProjection وبلا AccessibilityService**: لا نوافذ إذن، ويعمل على شاشة القفل وإعدادات النظام ونوافذ Magisk.
- **فيديو H.264 بالعتاد** بسرعة 30–60 إطار/ث عبر WebSocket، مع جودة تكيّفية.
- **لمس وسحب وتكبير بإصبعين وتمرير وكتابة (عربي/إنجليزي) وأزرار النظام** تُحقن مباشرة عبر `InputManager.injectInputEvent`.
- **لا يلمس الجدار الناري إطلاقاً**: `RootShell` يرفض أي أمر فيه `iptables`/`ip6tables`/`nft`/`HOTSPOT_GUARD`/`FORWARD`.

## كيف يعمل

```
المتصفح ──HTTPS/WSS :8443 أو HTTP/WS :8080──▶ خدمة أمامية في التطبيق (RemoteService)
                                               │  خادم HTTP/WebSocket + تسجيل دخول + حالة الراوتر
                                               │  StreamHub: يوزع البث على المشاهدين (طابور لكل مشاهد)
                                               ▼  127.0.0.1:27199 (رمز سري عشوائي)
                       su <uid> -c app_process … com.routerremote.daemon.Daemon
                         ├─ التقاط: DisplayManager.createVirtualDisplay(mirror) ← SurfaceControl ← screenrecord
                         ├─ ترميز: MediaCodec H.264 (سطح إدخال، بدون B-frames، bitrate قابل للتغيير لحظياً)
                         └─ إدخال: InputManagerGlobal/InputManager/IInputManager.injectInputEvent
```

| المكوّن | الملف |
|---|---|
| خدمة الروت (app_process) | `daemon/Daemon.kt`, `ScreenCapture.kt`, `VideoStreamer.kt`, `InputInjector.kt`, `DeviceState.kt`, `Hidden.kt` |
| تشغيل الخدمة والاتصال بها | `service/DaemonClient.kt` (هوية تلقائية: shell ← system ← root، إعادة تشغيل مع تأخير متزايد) |
| توزيع البث + الجودة التكيفية + MJPEG | `service/StreamHub.kt`, `service/MjpegTranscoder.kt` |
| الحالة والإجراءات | `service/StatusCollector.kt`, `service/RouterActions.kt` |
| الخادم | `web/HttpServer.kt`, `web/WebSocket.kt`, `web/WebApi.kt`, `web/Auth.kt`, `web/AccessPolicy.kt`, `web/SelfSignedCert.kt` |
| واجهة الويب | `assets/web/index.html`, `app.js`, `fmp4.js`, `style.css` |

### فك الترميز في المتصفح (اختيار تلقائي)
1. **WebCodecs** (عتادي، أقل تأخير) — يتطلب HTTPS: Chrome/Edge/Samsung Internet، وSafari 16.4+ على iPhone.
2. **MSE / fMP4** — يعمل على HTTP العادي (Chrome، وiPhone عبر ManagedMediaSource في iOS 17.1+).
3. **MJPEG** — الأكثر توافقاً: الجوال يفك H.264 بالعتاد ويرسل JPEG (~12 إطار/ث).

## الأمان
- كلمة مرور/رمز (PBKDF2-SHA256)، أول تشغيل يولّد رمزاً من 6 أرقام يظهر في التطبيق.
- جلسات بـ token عشوائي 256-bit (Cookie `HttpOnly; SameSite=Strict` + Bearer)، قفل تدريجي بعد 5 محاولات خاطئة.
- خيار (مفعّل افتراضياً) **محلي + Tailscale فقط**: يقبل الشبكات الخاصة و`100.64.0.0/10` بشرط أن يصل الاتصال عبر واجهة Tailscale
  وليس عبر الواجهة الخلوية (لأن بعض المشغلين يستخدمون نفس النطاق CGNAT).
- شهادة HTTPS ذاتية التوقيع تُولَّد على الجهاز (صالحة 800 يوم ليقبلها iOS). بصمتها تظهر في التطبيق، ويمكن تنزيلها من `/router-remote.crt`.

## التشغيل التلقائي
- `LOCKED_BOOT_COMPLETED` + `directBootAware`: يبدأ الريموت **قبل أول فك قفل** بعد إعادة التشغيل، فيمكن إدخال رمز القفل عن بُعد.
- خدمة أمامية `specialUse` + Wake lock جزئي أثناء المشاهدة (أو دائماً حسب الإعداد) + إضافة التطبيق لقائمة استثناء البطارية عبر الروت.

## أول استخدام
1. ثبّت الـ APK وافتحه، ثم **امنح صلاحية الروت في Magisk** عند ظهور الطلب.
2. انسخ الرابط الظاهر (مثلاً `https://100.x.y.z:8443`) وافتحه من المتصفح، واقبل تحذير الشهادة مرة واحدة.
3. أدخل الرمز الظاهر في التطبيق، ثم غيّره من قسم «الحماية».

## البناء
```bash
./gradlew testDebugUnitTest      # اختبارات الخادم/الأمان/TLS/WebSocket/تقسيم H.264
./gradlew assembleRelease        # app/build/outputs/apk/release/app-release.apk
```
للتوقيع بمفتاحك: ضع `keystore.properties` (storeFile/storePassword/keyAlias/keyPassword) بجانب `settings.gradle.kts`
(الملف ومفتاح `.jks` مستثنيان من git). بدونه يُوقَّع الإصدار بمفتاح debug.

## ملاحظات توافق Android 16
- واجهات الالتقاط والإدخال هي نفسها التي يستخدمها scrcpy على Android 14–16
  (`DisplayManager.createVirtualDisplay(name,w,h,displayId,surface)`، `DisplayManagerGlobal.getDisplayInfo`،
  `injectInputEvent(InputEvent,int)`، `IPowerManager.isDisplayInteractive`)، مع بدائل عند فشل أي منها.
- `app_process` لا يطبّق قيود الواجهات المخفية، و`HiddenApiBypass` مُضمَّن احتياطاً.
- الهوية الافتراضية (تلقائي) تبدأ بـ `shell` (uid 2000) وهو المسار المجرّب في scrcpy، ثم `system` ثم `root`.
  خيار «التقاط النوافذ المحمية» يستخدم SurfaceControl بشاشة secure ويتطلب system أو root.
