# انتشار نسخه اندروید

کانال توزیع نسخه ۱: **APK مستقیم** از GitHub Releases (کاربران، کارکنان داخلی سازمان‌اند؛ نیازی به بازار/مایکت نیست).

## یک‌بار: ساخت keystore و Secrets
```bash
keytool -genkeypair -v -keystore release.keystore -alias hdashboard \
  -keyalg RSA -keysize 2048 -validity 10000
base64 -w0 release.keystore   # مقدار برای ANDROID_KEYSTORE_BASE64
```
فایل keystore را **در ریپو نگذارید** و یک نسخه پشتیبان امن نگه دارید (گم شدن آن یعنی عدم امکان به‌روزرسانی روی نصب‌های فعلی).
در Settings → Secrets → Actions این چهار مقدار را بسازید:
`ANDROID_KEYSTORE_BASE64`، `ANDROID_KEYSTORE_PASSWORD`، `ANDROID_KEY_ALIAS`، `ANDROID_KEY_PASSWORD`.

## انتشار
```bash
git tag v1.0.0 && git push origin v1.0.0
```
workflow `release.yml`: تست، بیلد `apk` و `aab` امضاشده برای `prod` با `--obfuscate --split-debug-info`، سپس Release همراه changelog خودکار، `SHA256SUMS.txt` و نمادهای دیباگ (`symbols-*.zip`) می‌سازد.
- نسخه (`versionName`) از tag می‌آید (semver)؛ تگ دارای پسوند مثل `v1.0.0-rc1` به‌صورت pre-release منتشر می‌شود.
- build number (`versionCode`) برابر شماره اجرای workflow است و همیشه افزایشی است.

## لینک دانلود روی سرور h-dashboard
به آدرس `https://github.com/reyhaneh2code/health-mobile/releases/latest` ارجاع دهید (ردیف تغییر بک‌اند در #1 پیگیری می‌شود).

## بررسی نسخه جدید داخل اپ
صفحه اصلی در شروع، آخرین Release را از GitHub API می‌خواند و اگر نسخه جدیدتر از نسخه نصب‌شده بود بنر «نسخه جدید موجود است» با دکمه دانلود APK نشان می‌دهد. خطای شبکه نادیده گرفته می‌شود. نکته: اگر ریپو خصوصی بماند، API بدون توکن 404 می‌دهد و بنر نمایش داده نمی‌شود؛ در آن صورت ریپو/Release باید عمومی شود یا آدرس سرور سازمان جایگزین گردد.

## گزارش خطا (Sentry)
- فقط در `staging` و `prod` و فقط وقتی `SENTRY_DSN` در `env/<env>.json` پر باشد فعال است؛ در `dev` یا بدون DSN هیچ چیزی راه‌اندازی نمی‌شود و اپ بی‌خطر کار می‌کند (اگر Sentry از شبکه داخلی در دسترس نباشد هم راه‌اندازی شکست نمی‌خورد).
- environment در Sentry همیشه `mobile` است (همان پروژه سازمان).
- `beforeSend` درخواست/هدرها (Authorization)، کاربر، extra و breadcrumbها را حذف و توکن‌ها و کدملی را داخل متن پیام/استثنا پاک می‌کند؛ فقط stack trace و اطلاعات دستگاه می‌ماند. متن تیکت هیچ‌جا ارسال نمی‌شود.
- آپلود symbol (اختیاری): Secrets مقادیر `SENTRY_AUTH_TOKEN`، `SENTRY_ORG`، `SENTRY_PROJECT` (و در صورت self-hosted بودن `SENTRY_URL`) را بسازید؛ در غیر این صورت مرحله رد می‌شود و فایل `symbols-*.zip` در Release برای آپلود دستی می‌ماند.
- DSN واقعی را در `env/*.json` بگذارید (DSN راز محسوب نمی‌شود اما فقط برای سازمان خودتان).
