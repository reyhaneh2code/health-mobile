# سخت‌سازی امنیتی (#32)

- **Backup:** `allowBackup=false` و قوانین `data_extraction_rules` (اندروید ۱۲+) هر نوع بک‌آپ/انتقال داده را می‌بندند.
- **Cleartext:** آدرس سرور را کاربر در زمان اجرا وارد می‌کند و اندروید CIDR نمی‌شناسد؛ پس در `network_security_config.xml` HTTP مجاز است اما `isCleartextAllowed()` در Dart فقط برای میزبان‌های داخلی (RFC1918، loopback، `.local`/`.lan`، نام تک‌بخشی) آن را می‌پذیرد؛ آدرس بیرونی باید https باشد. CAهای نصب‌شده توسط کاربر مورد اعتماد نیستند.
- **لاگ:** `_LogInterceptor` فقط متد، مسیر، وضعیت و `X-Request-Id` را می‌نویسد؛ هرگز header/body (توکن، رمز، کد ملی) را نه. Sentry هم با `sentry_scrubber` پاک‌سازی می‌شود.
- **FLAG_SECURE:** ویجت `SecureScreen` (`lib/core/security/secure_screen.dart`) را دور صفحات منابع انسانی/اطلاعات افراد بپیچید؛ هنوز چنین صفحه‌ای نیست (فاز ۲).
- **قفل برنامه:** در نسخه ۱ نیست (توکن ۲۴ ساعته است). بهبود بعدی: قفل بیومتریک (`local_auth`) هنگام بازگشت از پس‌زمینه.
- **وابستگی‌ها:** Dependabot هفتگی برای pub، gradle و actions؛ `dart pub outdated` به‌صورت دوره‌ای.
