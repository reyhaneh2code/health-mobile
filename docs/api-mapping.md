# نگاشت صفحه‌های اپ به endpointهای بک‌اند

همه مسیرها زیر `API_BASE_URL` و با هدر `Authorization: Bearer <token>` هستند، مگر `login` و `/up`.
محدودیت نرخ: ۶۰ درخواست در دقیقه برای کاربر، ۵ در دقیقه برای login. هر ماژول هم ability توکن و هم permission سرور را می‌خواهد.

| صفحه / قابلیت | کد | endpoint |
|---|---|---|
| تنظیم آدرس سرور و تست اتصال | `features/server` | `GET /up`، `GET /api/user` |
| ورود | `features/auth` | `POST /api/login` {n_code, password} → {token} |
| بازیابی نشست در شروع | `features/auth` | `GET /api/user` (فقط 401 نشست را پایان می‌دهد) |
| خروج | `features/auth` | `POST /api/logout` |
| تشخیص ماژول‌های مجاز (موقت تا #41) | `core/capabilities` | probe: `GET /api/tickets`، `/api/todos`، `/api/hardware`، `/api/hr/stats`، `/api/gis/stats` |
| نشان تعداد خوانده‌نشده | `features/notifications` | `GET /api/notifications/unread-count` (polling) |
| فهرست اعلان‌ها | `features/notifications` | `GET /api/notifications` (۲۰ در صفحه) |
| خوانده‌شدن اعلان | `features/notifications` | `POST /api/notifications/{id}/read`، `POST /api/notifications/read-all` |
| فهرست تیکت‌ها | `features/tickets` | `GET /api/tickets` |
| جزئیات تیکت | `features/tickets` | `GET /api/tickets/{id}` |
| تیکت جدید/ویرایش | `features/tickets` | `POST /api/tickets`، `PUT /api/tickets/{id}`، `GET /api/units`، `GET /api/tickets/target-units` |
| پذیرش/تکمیل/حذف/ارجاع | `features/tickets` | `POST /api/tickets/{id}/accept`، `/complete`، `DELETE /api/tickets/{id}`، `POST /api/tickets/{id}/assign`، `/assignees` |
| دیدگاه‌ها | `features/tickets` | `GET/POST /api/tickets/{id}/comments`، `PUT/DELETE …/comments/{cid}` |
| واکنش‌ها | `features/tickets` | `POST …/comments/{cid}/react`، `GET …/reactions` |
| پیوست‌ها | `features/tickets` | `POST /api/tickets/{id}/attachments`، `GET/DELETE …/attachments/{aid}` |
| کارها (روزانه/ماهانه) | `features/todos` | `GET/POST /api/todos`، `PUT/DELETE /api/todos/{id}`، `POST /api/todos/{id}/toggle-complete` |

نکته: مرجع دقیق پارامترها کد بک‌اند (`routes/api.php` و کنترلرها) و `docs/agents/api-auth.md` آن است؛ این جدول با افزوده‌شدن ماژول‌ها (سخت‌افزار، گزارش‌ها، نقشه) به‌روز شود.
