# health-mobile

کلاینت موبایل اندروید «داشبورد سلامت» برای بک‌اند [h-dashboard](https://github.com/reyhaneh2code/h-dashboard).

- تصمیم‌های معماری: [docs/adr/0001-architecture.md](docs/adr/0001-architecture.md)
- نسخه Flutter: قفل‌شده در [`.fvmrc`](.fvmrc)
- نقشه راه: ایشو #1

## پیش‌نیازها

- Flutter 3.50.2 (ترجیحاً با [FVM](https://fvm.app): `fvm install && fvm flutter pub get`)
- Android SDK (حداقل API 24) و JDK 17

## اجرا

محیط‌ها (`dev`، `staging`، `prod`) با فایل‌های `env/*.json` و flavor هم‌نام انتخاب می‌شوند.
هر فایل کلیدهای `ENV`، `API_BASE_URL` و `SENTRY_DSN` دارد. مقدارهای واقعی/سرّی را در `env/<name>.local.json` بگذارید (در git نادیده گرفته می‌شود).

```bash
flutter pub get
flutter run --flavor dev --dart-define-from-file=env/dev.json
```

در شبیه‌ساز اندروید، `10.0.2.2` همان localhost میزبان است (مقدار پیش‌فرض `env/dev.json`).

## کیفیت

```bash
dart format .
flutter analyze
flutter test
```

## امضا

keystore و `key.properties` هرگز commit نمی‌شوند (`*.jks`، `*.keystore` در `.gitignore`).

## CI

workflow در `.github/workflows/ci.yml` روی هر push/PR: فرمت، تحلیل، تست با coverage، بررسی به‌روز بودن کد تولیدی و ساخت APK دیباگ (artifact). نسخه Flutter قفل روی 3.50.2 است.
