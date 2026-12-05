# ADR 0001: معماری پایه و انتخاب کتابخانه‌های کلاینت موبایل

- **وضعیت:** پذیرفته‌شده
- **تاریخ:** 2026-12-06
- **ایشو:** #2
- **دامنه:** همه ایشوهای #3 تا #40 روی این تصمیم‌ها ساخته می‌شوند. تغییر هر بند فقط با یک ADR جدید که این را جایگزین کند.

## زمینه

«داشبورد سلامت» کلاینت موبایل بک‌اند [h-dashboard](https://github.com/reyhaneh2code/h-dashboard) است
(Laravel 13 + Sanctum، API با توکن Bearer، هر ماژول = یک token ability + یک Spatie permission).
تیم کوچک است، کاربران فارسی‌زبان‌اند و تقریباً همه با گوشی اندروید کار می‌کنند،
و نسخه ۱ باید ورود، اعلان‌ها، تیکت‌ها و کارها (todos) را پوشش دهد.
هدف این سند این است که قبل از نوشتن کد، پایه فنی یک‌بار و با دلیل ثبت شود.

## تصمیم‌ها

### ۱. پلتفرم: فقط اندروید در نسخه ۱
- `minSdk 24` (Android 7.0): بیش از ۹۷٪ دستگاه‌های فعال را پوشش می‌دهد و پایین‌ترین نسخه‌ای است که
  `flutter_secure_storage` (Keystore با AES-GCM) و TLS 1.2 را بدون دردسر پشتیبانی می‌کند.
- `targetSdk`: آخرین نسخه‌ای که Google Play الزام می‌کند (پیش‌فرض قالب Flutter پایدار).
- iOS بعد از نسخه ۱ و فقط در صورت نیاز واقعی. کد نباید مانعی برای iOS بسازد:
  هیچ API مخصوص اندروید مستقیم در لایه feature صدا زده نمی‌شود و هر کد پلتفرمی پشت یک interface در `lib/core/` می‌ماند.

**دلیل:** کاربران هدف اندرویدی‌اند؛ انتشار iOS برای سازمان داخلی ایران (حساب Apple Developer، توزیع) هزینه و ریسک بالایی دارد.

### ۲. Flutter، نسخه قفل‌شده
- آخرین stable در روز شروع: **Flutter 3.50.2**، قفل‌شده در `.fvmrc` ([FVM](https://fvm.app)).
- CI همان نسخه را از `.fvmrc` می‌خواند (#4).
- ارتقای Flutter فقط در یک commit جدا با عنوان `chore(deps): upgrade flutter to X.Y.Z` و با CI سبز.

**دلیل:** یک کدبیس برای اندروید و (بعداً) iOS، کیت UI کامل با پشتیبانی خوب RTL، و توسعه سریع برای تیم کوچک.
گزینه‌های ردشده: **React Native** (اکوسیستم RTL و تقویم شمسی ضعیف‌تر، وابستگی به پل JS)،
**Kotlin بومی** (فقط اندروید، مسیر iOS را می‌بندد و کار UI کندتر است).

### ۳. مدیریت state: `flutter_riverpod` + `riverpod_generator`
- همه وابستگی‌ها (dio، مخزن‌ها، storage) به‌صورت provider تزریق می‌شوند تا در تست override شوند.
- `AsyncValue` حالت‌های loading/error/data را یکدست نمایش می‌دهد.

**ردشده:** **BLoC** (boilerplate بیشتر برای تیم کوچک: event + state + bloc برای هر صفحه)،
**Provider خام** (وابسته به `BuildContext`، تست‌پذیری و override سخت‌تر)، **GetX** (جادوی سراسری، تست‌پذیری ضعیف).

### ۴. ناوبری: `go_router`
- مسیرها اعلانی و در `lib/core/router/` تعریف می‌شوند؛ redirect بر اساس وضعیت نشست (ورود/خروج) و دسترسی ماژول.
- deep link مقصد اعلان‌ها (#17) با همین مسیرها کار می‌کند.

**ردشده:** Navigator 1.0 خام (deep link و redirect را باید دستی ساخت)، `auto_route` (code-gen بیشتر، مزیت محسوسی برای این اندازه ندارد).

### ۵. شبکه: `dio`
- interceptorها برای افزودن `Authorization: Bearer`، نگاشت خطاهای Laravel (401، 403، 422، 429) به خطاهای دامنه، و لاگ بدون اطلاعات شخصی.
- پشتیبانی از آپلود multipart با پیشرفت و لغو (پیوست تیکت، #25).

**ردشده:** پکیج `http` (interceptor، لغو درخواست و پیشرفت آپلود ندارد)، `retrofit` (code-gen اضافه روی dio؛ فعلاً لازم نیست).

### ۶. مدل‌ها: `freezed` + `json_serializable`
- مدل‌های immutable با `copyWith`، برابری مقداری و union برای حالت‌ها؛ تبدیل JSON تولیدشده.
- فایل‌های تولیدشده (`*.g.dart`، `*.freezed.dart`) commit می‌شوند تا CI و بازبین‌ها بدون اجرای build_runner کد را ببینند؛
  CI بررسی می‌کند که با سورس هم‌خوان باشند.

### ۷. ذخیره امن: `flutter_secure_storage`
- توکن Sanctum فقط در secure storage (Android Keystore) نگه داشته می‌شود؛ هرگز در SharedPreferences یا لاگ.
- تنظیمات غیرحساس (آدرس سرور، تم) در `shared_preferences`.

**ردشده:** **Hive** برای توکن (رمزنگاری مبتنی بر Keystore ندارد و کلید را باید خودمان جایی امن نگه داریم).

### ۸. تاریخ شمسی: `shamsi_date` + `persian_datetime_picker`
- همه تاریخ‌ها در UI شمسی نمایش داده می‌شوند؛ بک‌اند میلادی/ISO 8601 می‌فرستد و تبدیل فقط در لایه نمایش انجام می‌شود.
- اعداد در UI با ارقام فارسی.

### ۹. تست: `flutter_test`، `mocktail`، `http_mock_adapter`، `integration_test`
- unit برای مخزن‌ها و نگاشت خطا (با `http_mock_adapter` روی dio)، widget test برای صفحه‌ها، integration برای مسیرهای اصلی.
- داده نمونه JSON از پاسخ‌های واقعی بک‌اند (بدون داده شخصی) در `test/fixtures/` (#9).

### ۱۰. ساختار پوشه: feature-first

```
lib/
  main.dart
  app.dart
  core/
    config/      # محیط (ENV، API_BASE_URL، SENTRY_DSN) از --dart-define-from-file
    network/     # dio، interceptorها، نگاشت خطا
    storage/     # secure storage، تنظیمات
    theme/       # تم، رنگ، فونت وزیرمتن
    router/      # go_router
    widgets/     # ویجت‌های مشترک
  features/
    <feature>/
      data/          # DTO، data source، پیاده‌سازی مخزن
      domain/        # مدل دامنه، interface مخزن
      presentation/  # صفحه‌ها، ویجت‌ها، providerهای UI
  l10n/
    app_fa.arb
```

قانون وابستگی: `presentation → domain ← data`؛ هیچ feature مستقیم از feature دیگر import نمی‌کند (اشتراک از طریق `core/`).

### ۱۱. شناسه بسته
- `applicationId`: `ir.abharhealth.hdashboard`
- flavorها: `dev` → `ir.abharhealth.hdashboard.dev`، `staging` → `ir.abharhealth.hdashboard.staging`، `prod` بدون پسوند؛
  تا هر سه هم‌زمان روی یک گوشی نصب شوند.
- نام اپ: «داشبورد سلامت» (در dev و staging با پسوند محیط).

### ۱۲. lint: `very_good_analysis`
- `flutter analyze` باید بدون هیچ خطا و هشداری باشد؛ استثناها فقط با `// ignore:` همراه با دلیل.

### ۱۳. زبان کد و متن‌ها
- نام‌ها، کامنت‌ها و پیام‌های commit به انگلیسی.
- همه متن‌های UI فارسی و در `lib/l10n/app_fa.arb` (با `flutter gen-l10n`)؛ متن فارسی hard-code در ویجت ممنوع.
- جهت پیش‌فرض اپ RTL، فونت وزیرمتن (bundle شده، نه دانلود از اینترنت).

### ۱۴. قالب commit و branch
- [Conventional Commits](https://www.conventionalcommits.org): `feat:`، `fix:`، `chore:`، `docs:`، `test:`، `refactor:`، `ci:` با scope اختیاری (`feat(auth): ...`).
- ارجاع به ایشو در بدنه commit: `Closes #N` وقتی کامل شد، `Refs #N` وقتی بخشی ماند.
- branch برای کار گروهی: `feat/<issue>-<slug>`، `fix/<issue>-<slug>`.
  در فاز فعلی، به تصمیم مالک مخزن (2026-12-06)، کار مرحله‌به‌مرحله مستقیم روی `main` انجام می‌شود و CI روی هر push اجرا می‌شود.
  وقتی توسعه‌دهنده دوم اضافه شد، `main` محافظت می‌شود و کار از طریق PR ادامه پیدا می‌کند.

### ۱۵. تصمیم‌های تکمیلی (از ایشوهای نقشه راه)
- **توزیع:** APK امضاشده مستقیم از GitHub Releases (#30)؛ Google Play بعداً.
- **اعلان سیستمی:** ntfy/UnifiedPush به‌جای FCM (#40)، چون سرویس‌های گوگل در ایران قابل اتکا نیستند؛ تا آن موقع poll شمارنده خوانده‌نشده.
- **کش آفلاین:** `drift` (SQLite) در فاز ۲ (#39).
- **سخت‌افزار:** فقط خواندنی؛ QR با قالب `HDASH:HW:<id>` (#36).
- **رنگ اصلی (seed):** `#0E7C66`.
- **بیماری‌ها:** طبق ADR 0002 بک‌اند، ثبت/ویرایش بیماری از موبایل ممنوع است؛ فقط لایه‌های تجمیعی خواندنی نقشه.

## پیامدها

- **مثبت:** پایه یکدست و تست‌پذیر؛ تزریق وابستگی با riverpod تست بدون شبکه را ساده می‌کند؛ مسیر iOS باز می‌ماند.
- **منفی:** code-gen (freezed، riverpod_generator، json_serializable) زمان build و حجم diff را بالا می‌برد؛
  تیم باید `dart run build_runner build` را بلد باشد (در README توضیح داده می‌شود).
- **ریسک:** وابستگی به ntfy برای push خارج از کنترل بک‌اند فعلی است (منتظر #45).

## گزینه‌های ردشده (خلاصه)

| حوزه | انتخاب | ردشده | دلیل رد |
|---|---|---|---|
| فریم‌ورک | Flutter | React Native، Kotlin بومی | RTL/تقویم شمسی ضعیف‌تر؛ بستن مسیر iOS |
| state | riverpod | BLoC، Provider خام، GetX | boilerplate؛ تست‌پذیری کمتر |
| ناوبری | go_router | Navigator 1.0، auto_route | deep link دستی؛ code-gen بی‌فایده |
| شبکه | dio | http، retrofit | interceptor/لغو/پیشرفت ندارد؛ code-gen اضافه |
| ذخیره توکن | flutter_secure_storage | Hive، SharedPreferences | رمزنگاری Keystore ندارد |
| push | ntfy/UnifiedPush | FCM | سرویس‌های گوگل در ایران ناپایدار |
