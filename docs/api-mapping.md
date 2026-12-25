# نگاشت صفحه‌های اپ به endpointهای بک‌اند

همه مسیرها زیر `API_BASE_URL` و با هدر `Authorization: Bearer <token>` هستند، مگر `login` و `/up`.
محدودیت نرخ: ۶۰ درخواست در دقیقه برای کاربر، ۵ در دقیقه برای login (پاسخ ۴۲۹ با `Retry-After`). هر ماژول هم ability توکن و هم permission سرور را می‌خواهد.

## منبع حقیقت قرارداد

- قرارداد رسمی: `docs/api/openapi.json` در ریپوی بک‌اند (OpenAPI 3.1، شاخه `beta`).
- بخشی که اپ به آن وابسته است در `test/contract/openapi_subset.json` نگه داشته می‌شود و `test/contract/contract_test.dart` همه fixtureهای `test/fixtures/` را با آن اعتبارسنجی می‌کند و مدل‌ها را روی همان نمونه‌ها می‌آزماید.
- به‌روزرسانی پس از تغییر قرارداد بک‌اند:
  ```bash
  dart run tool/sync_openapi.dart ../h-dashboard/docs/api/openapi.json
  flutter test test/contract
  ```
  اگر اپ endpoint تازه‌ای به کار گرفت، آن را به فهرست `pinned` در `tool/sync_openapi.dart` و fixtureاش را به `_cases` در تست قراردادی اضافه کنید.

## قواعد مشترک قرارداد

| موضوع | قرارداد | در اپ |
|---|---|---|
| زمان‌ها | رشته ISO-8601 به UTC با پسوند `Z` (خروجی `toISOString()` لاراول، مثل `2026-12-05T06:30:00.000000Z`)؛ `null` وقتی مقدار ندارد | `DateTime.tryParse` → `DateTime` با `isUtc`؛ نمایش با تبدیل به شمسی/محلی |
| صفحه‌بندی فهرست‌ها | Resource collection لاراول: `{data, links:{first,last,prev,next}, meta:{current_page, from, last_page, links, path, per_page, to, total}}` | `Paginated.fromJson` |
| صفحه‌بندی دیدگاه‌ها | `{data, links, meta:{current_page, last_page, per_page, total}}` | `Paginated.fromJson` |
| فید افزایشی اعلان‌ها | با `since` یا `cursor`: `{data, meta:{next_since, next_cursor, has_more}}` (`cursor` بر `since` مقدم است) | `Paginated.nextCursor` / `nextSince` / `hasMore` |
| خطای ۴۰۱ / ۴۰۳ / ۴۰۴ | بدنه یکسان `{message}`؛ متن پیام قرارداد پایدار نیست، فقط روی کد وضعیت تصمیم بگیرید. ۴۰۴ یعنی «وجود ندارد یا خارج از محدوده واحد شماست» | `ApiFailure.kind` بر اساس کد؛ `serverMessage` فقط برای عیب‌یابی |
| خطای ۴۲۲ | اعتبارسنجی: `{message, errors:{field:[...]}}`؛ تعارض وضعیت (`DomainError`، مثل تیکت بسته): فقط `{message}` بدون `errors` | `ApiFailure.fieldErrors` / `fieldError()`؛ `fieldErrors` خالی یعنی خطای وضعیت |
| کاربر در تیکت (`TicketActorResource`) | `{id, n_code, name, is_active}`؛ `name` ممکن است `null` باشد، `is_active=false` برای حساب حذف‌شده | `UserRef.name` / `isActive` |
| `user_id` تیکت | می‌تواند `null` باشد | `Ticket.userId` از نوع `int?` |
| برچسب وضعیت/اولویت | `Ticket::STATUS_LABELS` و `PRIORITY_LABELS` (از `GET /api/tickets/meta` هم می‌آید): جدید، ارجاع شده، در حال پیگیری، پایان یافته، رد شده / کم‌اهمیت، عادی، فوری | `ticketStatusLabel` و `TicketPriority.label` با همین متن‌ها |
| کد ملی در `/api/user` و `/api/me` | ماسک‌شده (۳ رقم اول و ۲ رقم آخر) | هرگز برای ورود یا شناسه استفاده نشود |
| هدرها | `Cache-Control: private, no-store`؛ `X-Request-Id` برای عیب‌یابی | `ApiFailure.requestId` |

## نگاشت صفحه‌ها

| صفحه / قابلیت | کد | endpoint |
|---|---|---|
| تنظیم آدرس سرور و تست اتصال | `features/server` | `GET /up`، `GET /api/user` |
| ورود | `features/auth` | `POST /api/login` {n_code, password} → {token, abilities, expires_at, expires_in} |
| بازیابی نشست در شروع | `features/auth` | `GET /api/user` (فقط 401 نشست را پایان می‌دهد) |
| تمدید توکن (قدم ۳ فاز ۲) | `features/auth` | `POST /api/token/refresh` → {token, expires_at, expires_in}؛ فقط در ۶۰ دقیقه آخر عمر توکن، وگرنه ۴۰۰ |
| خروج | `features/auth` | `POST /api/logout` |
| تشخیص ماژول‌های مجاز | `core/capabilities` | فعلاً probe (`GET /api/tickets`، `/api/todos`، `/api/hardware`، `/api/hr/stats`، `/api/gis/stats`)؛ قدم ۲ فاز ۲: `GET /api/me` → {id, name, n_code, abilities, units} و probe فقط برای سرور قدیمی |
| نشان تعداد خوانده‌نشده | `features/notifications` | `GET /api/notifications/unread-count` (polling؛ `ETag` و `If-None-Match` → ۳۰۴) |
| فهرست اعلان‌ها | `features/notifications` | `GET /api/notifications` (`page`، `per_page`؛ یا `since`/`cursor`) |
| خوانده‌شدن اعلان | `features/notifications` | `POST /api/notifications/{id}/read`، `POST /api/notifications/read-all` |
| فهرست تیکت‌ها | `features/tickets` | `GET /api/tickets` (`status`، `priority`، `search`، `unit_id`، `assigned_to_me`، `per_page`، `page`) |
| جزئیات تیکت | `features/tickets` | `GET /api/tickets/{id}` |
| تیکت جدید/ویرایش | `features/tickets` | `POST /api/tickets`، `PUT /api/tickets/{id}`، `GET /api/tickets/target-units` → {data:[{id,name}]}، `GET /api/tickets/meta` → {priorities, statuses} |
| پذیرش/تکمیل/حذف | `features/tickets` | `POST /api/tickets/{id}/accept`، `/complete`، `DELETE /api/tickets/{id}` |
| ارجاع/رد/تعیین مسئول | `features/tickets` | `POST /api/tickets/{id}/assign`، `/forward`، `/reject`، `GET /api/tickets/{id}/assignees` |
| دیدگاه‌ها | `features/tickets` | `GET/POST /api/tickets/{id}/comments` (`threaded`)، `PUT/DELETE …/comments/{cid}` |
| واکنش‌ها | `features/tickets` | `POST/DELETE …/comments/{cid}/react`، `GET …/reactions` |
| پیوست‌ها | `features/tickets` | `POST /api/tickets/{id}/attachments` (multipart)، `GET …/attachments/{aid}` |
| کارها (روزانه/ماهانه) | `features/todos` | `GET /api/todos` (`date`، `month`/`year`، `from`/`to`، `is_completed`)، `POST`، `PUT/DELETE /api/todos/{id}`، `POST /api/todos/{id}/toggle-complete` |
| سخت‌افزار (فقط خواندن) | `features/hardware` | `GET /api/hardware`، `/api/hardware/{id}`، `/api/hardware/{id}/audits` |
| منابع انسانی (فقط خواندن) | `features/hr` | `GET /api/hr/stats`، `/api/hr/analytics/*`، `/api/hr/org-chart/*` |
| نقشه (فقط خواندن) | `features/map` | `GET /api/gis/*` |

## شکاف‌های باقی‌مانده در قرارداد

- `GET /api/tickets/{id}/assignees` و پاسخ `POST /api/tickets/{id}/attachments` در OpenAPI فقط `object` بی‌ساختار دارند؛ شکل واقعی هنگام پیاده‌سازی قدم‌های ۵ و ۶ از کنترلر خوانده و fixture و تست برایش نوشته می‌شود.
- کانال push (ntfy/UnifiedPush) هنوز در بک‌اند نیست؛ اپ با polling شمارنده کار می‌کند (#40، #45).
