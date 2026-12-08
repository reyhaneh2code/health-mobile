# مشارکت در توسعه

## شاخه‌ها
- شاخه اصلی `main` همیشه سبز (CI) و قابل‌ساخت است.
- کار روزمره تیم کوچک مستقیم روی `main` انجام می‌شود؛ برای تغییر بزرگ یا پرریسک شاخه بسازید:
  `feat/<موضوع-کوتاه>`، `fix/<موضوع>`، `docs/<موضوع>`، `chore/<موضوع>` (حروف کوچک لاتین و خط‌تیره).
- force-push روی `main` ممنوع است.

## قالب commit (Conventional Commits)
`<type>(<scope>): <توضیح کوتاه به انگلیسی>` با typeهای `feat`، `fix`، `docs`، `test`، `chore`، `refactor`، `ci`، `build`.
مثال: `feat(tickets): add comment reactions`.
- بدنه: دلیل تصمیم‌ها؛ برای ایشو `Closes #N` (کامل) یا `Refs #N` (ناقص/منتظر بک‌اند).
- هرگز توکن، رمز، کد ملی واقعی یا keystore commit نشود.

## روند تغییر
1. ایشو را بخوانید (چک‌باکس‌ها و «معیار پذیرش») و وابستگی‌ها را بررسی کنید.
2. پیاده‌سازی + تست برای کد جدید (`test/`).
3. قبل از push:
   ```bash
   dart format .
   flutter analyze        # بدون هشدار/info
   flutter test
   dart run build_runner build --delete-conflicting-outputs   # اگر مدل/provider تولیدی تغییر کرد؛ فایل‌های تولیدی commit می‌شوند
   ```
4. اگر PR می‌سازید: عنوان به قالب commit، توضیح تغییر، نتیجه تست و ایشوی مرتبط. CI باید سبز باشد.
5. بخش‌هایی که به تغییر بک‌اند وابسته‌اند (ایشوهای `blocked:backend`، #41 تا #50) با راه‌حل موقت پیاده و چک‌باکسشان باز می‌ماند.

## قواعد کد
- معماری feature-first (`lib/features/<name>`)، state با Riverpod، مسیر با go_router، شبکه فقط از `ApiClient` (dio).
- لینت: `very_good_analysis`.
- متن‌های رابط فارسی (RTL)، تاریخ‌ها شمسی (`shamsi_date`).
- ثبت بیماری از موبایل ممنوع است (ADR 0002 بک‌اند).
