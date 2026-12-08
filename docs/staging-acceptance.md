# تست پذیرش روی staging (#33)

## ۱. راه‌اندازی سرور
1. ریپوی h-dashboard (شاخه `beta`) را روی یک ماشین جدا کلون کنید؛ `.env` را از `.env.example` بسازید (رمزها جدید، نه production).
2. `docker compose -f docker-compose-pgsql-mysql.yml up -d` سپس `php artisan migrate --seed`.
3. به‌خاطر `UsersTableSeeder` همهٔ کاربران رمز مشترک دارند؛ فقط روی شبکهٔ خصوصی/VPN و پس از تست پاک شود.
4. سه کاربر آزمایشی با نقش: `user` (create_ticket)، `unit_manager` (manage_unit_tickets)، `calendar`.

## ۲. اجرای سناریوها (هر نقش یک بار)
```
flutter test integration_test -d <device> \
  --dart-define=STAGING_URL=https://staging.example \
  --dart-define=ROLE=user|unit_manager|calendar \
  --dart-define=N_CODE=<کد ملی آزمایشی> --dart-define=PASSWORD=<رمز>
```
بدون defineها سناریوها skip می‌شوند. اعتبارنامه هرگز در کد یا لاگ commit نشود.
پوشش خودکار فعلی: ورود، ماژول‌های مجاز هر نقش، باز شدن اعلان‌ها.
باقی سناریوها (ثبت/پذیرش/تکمیل تیکت، کامنت، کار) در چک‌لیست دستی زیر است تا روی staging کلیدهای widget نهایی شوند.

## ۳. چک‌لیست دستی (دو گوشی: Android 8 با ۲ گیگ رم، Android 14)
| سناریو | user | unit_manager | calendar |
|---|---|---|---|
| ورود و خروج | ☐ | ☐ | ☐ |
| تب‌های مجاز مطابق نقش | ☐ | ☐ | ☐ |
| ثبت تیکت (+پیوست) | ☐ | ☐ | — |
| پذیرش و تکمیل تیکت | — | ☐ | — |
| کامنت و واکنش | ☐ | ☐ | — |
| اعلان‌ها (خواندن، نشان خوانده‌نشده) | ☐ | ☐ | ☐ |
| افزودن/تیک/حذف کار | — | — | ☐ |
| پایان نشست ۲۴ ساعته (۴۰۱) | ☐ | ☐ | ☐ |

## ۴. شبکه ضعیف
- `adb shell cmd connectivity airplane-mode enable/disable` برای قطع و وصل.
- Android Studio emulator: Network speed = GSM/EDGE و Latency بالا.
- انتظار: پیام خطای فارسی، دکمه «تلاش مجدد»، بدون crash و بدون ارسال دوبارهٔ تیکت.

نتیجهٔ هر اجرا در ایشو #33 ثبت شود.
