# حارس الشبكة (Hotspot Guard)

تطبيق Android أصلي (Kotlin + Jetpack Compose + Material 3، واجهة عربية كاملة RTL) **لأجهزة الروت (Magisk)**
يتحكم بمن يستخدم مشاركة الإنترنت من الهاتف — نقطة اتصال Wi-Fi (`wlan0`/`ap0`) **أو الإيثرنت عبر محول USB-C إلى RJ45**
(`eth0`/`enx…`) أو مشاركة USB (`rndis0`/`usb0`) — مع اكتشاف تلقائي للواجهة النشطة: رصد مباشر للأجهزة، حظر فوري، وضع القائمة البيضاء، مدد وصول
محددة لكل جهاز، وسجل النطاقات التي يزورها كل جهاز (DNS + HTTPS SNI).

مصمم للتعايش مع **SocialGate** (`com.socialgate`) دون لمس قواعده أو برامج eBPF الخاصة به.

![واجهة الأجهزة](app/src/test/snapshots/images/com.hotspotguard.ui_ScreenshotTest_deviceList.png)

## الميزات

| الميزة | التفاصيل |
|---|---|
| اكتشاف واجهة المشاركة (1.2.0) | يكتشف تلقائياً كل واجهة مشاركة نشطة من `dumpsys tethering` (`TetheredState`) وقواعد `tetherctrl_FORWARD` وقواعد `ip rule` الخاصة بالربط، ويستثني دائماً بيانات الجوال (`rmnet*`) و`lo` و`dummy*` والواجهات الافتراضية وأي واجهة **صاعدة** (مثلاً Wi-Fi عميل يوفّر الإنترنت). يعمل والـ Wi-Fi hotspot مطفأة. الحالة تعرض الواجهة: "الاتصال عبر الإيثرنت eth0 نشط". يمكن إيقاف الاكتشاف وإدخال قائمة يدوية (`wlan0, eth0`) |
| الأجهزة المتصلة | قراءة `/proc/net/arp` كل 3 ثوانٍ عبر صدفة روت دائمة (`0x2` = متصل، `0x0` = خامل)، مع جيران IPv6 من `ip -6 neigh`. التخزين في Room بالمفتاح MAC مع اسم مخصص (مثال: "جوال فلان")، آخر IP، والحالة |
| اسم الجهاز | من ملفات `dnsmasq.leases` إن وُجدت، وإلا من خيار DHCP 12 (hostname) الذي يلتقطه المُتنصّت — لأن Android 11+ لم يعد يستخدم dnsmasq للربط |
| حظر / سماح فوري | زر واحد في كل بطاقة. الحظر يُسقط كل حركة IPv4/IPv6 المُمرَّرة لذلك الجهاز فقط، ويقطع اتصالاته القائمة فوراً: حذف مدخلات conntrack الخاصة به + حذف مدخلات الجوار (neighbour) فيزيل تسريع الربط الخاص به، ومنعه من DNS وIPv6 نحو الهاتف |
| إعادة الفحص | زر تحديث أعلى الشاشة يعيد فحص الأجهزة المتصلة ويعيد تأكيد كل القواعد فوراً |
| القائمة البيضاء | "وضع القائمة البيضاء (حظر أي جهاز جديد تلقائياً)": أي جهاز غير مسموح صراحةً يظهر "بانتظار الموافقة • محظور" مع زرّي "موافقة" و"رفض" وشريط تنبيه بعددها. قاعدة `DROP` افتراضية في النهاية، فأي جهاز غير معتمد — حتى لو يعرف كلمة المرور أو غيّر MAC عشوائياً — محجوب في النواة **قبل** أن يلاحظه التطبيق. إشعار بزرّي "سماح/حظر" |
| مدد الوصول | دقائق / ساعات / أيام / أسابيع / أشهر (أو دائم)، واختصارات 15 و30 دقيقة. `expiresAt` في Room، عدّاد حي في البطاقة، وإلغاء تلقائي في اللحظة نفسها عبر `setExactAndAllowWhileIdle` (يعمل في Doze) + خدمة أمامية + WorkManager كشبكة أمان |
| سجل النطاقات | ملف C صغير (13KB) بمقبس `AF_PACKET` للقراءة فقط مع مرشح BPF: `udp/53` (DNS) و`udp/67` (DHCP) و`tcp/443` **مع حمولة فقط** (لا يمر أي ACK فارغ إلى المستخدم). يستخرج أسماء DNS وSNI من ClientHello (مع إعادة تجميع ClientHello المقسّم على عدة مقاطع — شائع مع مفاتيح ML-KEM). إزالة التكرار 30 ثانية لكل (جهاز، نطاق)، وتجاهل `.local`/`.arpa`/PTR وغيرها. بحث ومسح لكل جهاز |
| الاستمرارية | كل الحالة في Room. إعادة التطبيق عند الإقلاع (`BOOT_COMPLETED`)، بعد تحديث التطبيق، وعند تشغيل نقطة الاتصال أو الإيثرنت (`WIFI_AP_STATE_CHANGED` + `TETHER_STATE_CHANGED` + مراقبة `operstate`) |

## قواعد التعايش مع SocialGate (مُطبّقة ومُختبرة)

التطبيق يملك سلسلتين فقط في `iptables` و`ip6tables`: `HOTSPOT_GUARD` (الحركة المُمرَّرة) و`HOTSPOT_GUARD_IN` (الحركة نحو الهاتف نفسه).

القفزات التالية تُضاف **لكل واجهة مشاركة نشطة** (مثلاً `wlan0` و/أو `eth0`) في أعلى FORWARD وINPUT، وتُحذف قفزات أي واجهة توقفت:

```
-I FORWARD 1 -i wlan0 -j HOTSPOT_GUARD      # القفزات الثلاث الوحيدة خارج سلاسلنا (لكل واجهة)
-I FORWARD 1 -o wlan0 -j HOTSPOT_GUARD
-I INPUT   1 -i wlan0 -j HOTSPOT_GUARD_IN

HOTSPOT_GUARD_IN: للأجهزة المحظورة/غير المعتمدة فقط — منع DNS (v4) ومنع كل IPv6 نحو الهاتف
(بما فيه Neighbor Discovery) حتى لا يُعاد بناء تسريع IPv6 لها. DHCP وARP لا يُمسّان.

HOTSPOT_GUARD (IPv4), بالترتيب:
  -i wlan0 -m mac --mac-source <محظور>  -j DROP
  -i wlan0 -m mac --mac-source <مسموح>  -j RETURN     # يكمل طريقه إلى SocialGate والتوجيه العادي
  -o wlan0 -d <IP مسموح>/32             -j RETURN
  -i wlan0 -s <IP محظور>/32             -j DROP
  -o wlan0 -d <IP محظور>/32             -j DROP
  -i wlan0                              -j DROP       # فقط في وضع القائمة البيضاء
HOTSPOT_GUARD (IPv6): نفس المنطق بالـ MAC + عناوين IPv6 العامة لكل جهاز
```

- **لا** يُنفَّذ أبداً `iptables -F FORWARD` ولا `-P FORWARD` ولا أي تعديل على سلسلة أو برنامج eBPF آخر.
- محتوى السلسلة يُستبدل ذرياً بـ `iptables-restore -w --noflush` (لا يفرّغ إلا السلاسل المُعلنة = سلسلتنا).
- كل 30 ثانية (وعند تشغيل نقطة الاتصال) يتأكد أن القفزتين في الموضعين 1 و2؛ إن أدرج تطبيق آخر قاعدة فوقهما
  تُحذف قفزاتنا **فقط** ويُعاد إدراجها، دون لمس قاعدة التطبيق الآخر.
- عند إيقاف الحماية: حذف القفزتين ثم `-F`/`-X` لسلسلة `HOTSPOT_GUARD` فقط.
- إن لم تدعم النواة `xt_mac` يتحول تلقائياً للحظر بالـ IP.

### لماذا لم يكن الحظر يقطع الإنترنت في 1.0.0؟
يمرّر Android حركة نقطة الاتصال عبر تسريع eBPF/عتادي **تحت** netfilter، وحركة IPv6 تُسرَّع لكل عميل حسب جدول
الجوار وليس conntrack، فلا تمر بـ ip6tables إطلاقاً (عدادات قواعد DROP كانت 0). في 1.1.0: يُوقف التسريع في
مساحتَي DeviceConfig (`tethering` و`connectivity`)، ويُحذف جوار الجهاز المحظور فيُزيل Android قواعد تسريعه،
وتمنع `HOTSPOT_GUARD_IN` إعادة تعلّمه، ويظهر تنبيه "أعد تشغيل نقطة الاتصال" عند الحاجة.

### تسريع الربط (Tethering offload)
يمرّر Android الاتصالات القائمة عبر تسريع عتادي/BPF يتجاوز netfilter، ما قد يسمح لجهاز محظور بإكمال
اتصال مفتوح. لذلك (خيار مفعّل افتراضياً في الإعدادات) يضبط التطبيق
`settings put global tether_offload_disabled 1` و`device_config put {tethering,connectivity} override_tether_enable_bpf_offload false`،
ويحفظ القيم الأصلية ويستعيدها عند إيقاف الحماية. **أعد تشغيل نقطة الاتصال مرة واحدة بعد التفعيل.**
إضافة لذلك، عند حظر أي جهاز تُحذف مدخلات conntrack الخاصة بعناوينه فقط (`libhgsniff.so ctkill`) فيُقطع أي اتصال قائم.

## البناء والتثبيت

```bash
cd HotspotGuard
./gradlew assembleDebug          # app/build/outputs/apk/debug/app-debug.apk
./gradlew assembleRelease        # app/build/outputs/apk/release/app-release.apk (R8، ~1.3MB)
adb install -r app/build/outputs/apk/release/app-release.apk
```

يحتاج JDK 17+ وAndroid SDK 35 وNDK `27.2.12479018` (يُثبّت تلقائياً). يُبنى `libhgsniff.so` (ملف تنفيذي PIE وليس مكتبة)
من `app/src/main/native/hgsniff.c` لكل من `arm64-v8a` و`x86_64` ويُستخرج إلى `nativeLibraryDir`.
بدون `keystore.properties` تُوقَّع نسخة release بمفتاح debug لتكون قابلة للتثبيت مباشرة.

### أول تشغيل
1. افتح التطبيق ← فعّل "تفعيل الحماية" ← وافق على طلب Magisk.
2. اسمح بالإشعارات.
3. (موصى به) أعد تشغيل نقطة الاتصال لتطبيق إيقاف تسريع الربط.
4. فعّل "وضع القائمة البيضاء" — سيعرض اعتماد الأجهزة المتصلة حالياً أولاً حتى لا تُقطع أجهزتك.

### التحقق على الهاتف
```bash
adb shell su -c 'iptables -S FORWARD | head -n 4'        # أول قاعدتين: HOTSPOT_GUARD ثم قواعد SocialGate كما هي
adb shell su -c 'iptables -L HOTSPOT_GUARD -n -v'         # عدادات الحزم لكل جهاز
adb shell su -c 'ip6tables -L HOTSPOT_GUARD -n -v'
```
أو من التطبيق: الإعدادات ← التشخيص ← "عرض القواعد".

## الاختبارات

| الاختبار | ما يثبته |
|---|---|
| `PolicyTest` (JVM) | ترتيب القواعد، عدم إسقاط IP يخص جهازاً مسموحاً، منطق انتهاء المدة، رفض أي مدخل غير صالح قبل وصوله للصدفة |
| `NetnsIntegrationTest` (`tools/netns-integration-test.sh [nft\|legacy]`) | هاتف محاكى بنطاقات شبكة Linux: جسر `wlan0` بثلاثة عملاء، `rmnet_data0` للإنترنت، سياسة `FORWARD DROP` + `tetherctrl_FORWARD` كما في Android، وسلسلة SocialGate وهمية في الموضع 1 تحجب منفذاً. يشغّل `FirewallManager`/`HotspotScanner`/`hgsniff` الحقيقية ويتحقق بحركة TCP فعلية: حظر جهاز واحد فقط، الأجهزة المسموحة ما زالت تمر عبر SocialGate، القائمة البيضاء تحجب المجهول، استعادة الموضع 1 دون حذف قاعدة SocialGate، إزالة نظيفة لا تلمس شيئاً آخر. ناجح على `iptables-legacy` (كما في Android) و`nf_tables` |
| `NetnsIntegrationTest` u1–u4 (الإيثرنت) | جسر ثانٍ `eth0` بعميل رابع: الاكتشاف يجد `wlan0` و`eth0` فقط (لا `rmnet_data0`)، القائمة البيضاء تحجب عميل الإيثرنت غير المعتمد حتى الموافقة، الحظر يقطعه، المسموح ما زال يمر عبر SocialGate، المُتنصّت يلتقط DNS من الواجهتين بعملية واحدة، والعودة إلى Wi-Fi فقط تحذف قفزات `eth0` |
| `ScreenshotTest` (Paparazzi) | رسم واجهة الأجهزة الحقيقية بالعربية RTL دون جهاز |

## حدود معروفة
- **QUIC / HTTP3** (UDP 443) و**DNS المشفّر** (DoH/DoT أو "DNS الخاص" في الجهاز العميل) لا تظهر أسماؤها؛ SNI المشفّر (ECH) يظهر باسمه العام فقط.
- الهوية بالـ MAC: جهاز يزوّر MAC جهاز معتمد سيُعامل كأنه هو (القائمة البيضاء تحجب أي MAC **جديد**).
- اختُبر منطق الجدار الناري على نواة Linux حقيقية بمحاكاة؛ لم يُختبر على هاتف فعلي من بيئة البناء هذه.

## الهيكلة
```
com.hotspotguard/
├── root/RootShell.kt          صدفة su دائمة واحدة، أوامر مجمّعة، مهلة بقتل الصدفة
├── core/
│   ├── GuardEngine.kt         دورة واحدة: رصد ← Room ← المؤقتات ← HOTSPOT_GUARD ← conntrack ← المُتنصّت ← المنبّه
│   ├── FirewallManager.kt     كل أوامر iptables/ip6tables (سلسلتنا فقط) + offload
│   ├── HotspotScanner.kt      TetherDetector (اكتشاف واجهات المشاركة) + ARP / neigh / leases لكل الواجهات في استدعاء روت واحد
│   ├── SnifferManager.kt      تشغيل libhgsniff.so، إزالة التكرار، إدخال دفعات في Room
│   └── Notifier.kt            القنوات، إشعار جهاز جديد بأزرار، منبّه الانتهاء الدقيق
├── data/                      Room: devices، domain_log، settings
├── service/                   GuardService (خدمة أمامية)، Boot/Expiry/Action receivers، WatchdogWorker
└── ui/                        Compose: الأجهزة، تفاصيل الجهاز + السجل، الإعدادات/التشخيص
native/hgsniff.c               sniff <iface>... | ctkill <addr>...
```
