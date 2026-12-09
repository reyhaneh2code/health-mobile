# Notification types and destinations

Read from the backend (`NotificationService::send` / `notifyUnit`,
`SendNotificationJob`). Payload fields: `type`, `title`, `body`, `icon`,
`color`, `url` (absolute web URL), `data` (JSON or null).

| type | source | `url` | `data` | app destination |
|---|---|---|---|---|
| `ticket_forwarded` | TicketsInboxFlow (notifyUnit) | `/tickets/inbox` | none | `/tickets` |
| `ticket_assigned` | Api\TicketController | `tickets.inbox?<id>` | `ticket_id` | `/tickets/:id` |
| `ticket_accepted`, `ticket_completed` | TicketTransitionService | `tickets.inbox?<id>` | `ticket_id` | `/tickets/:id` |
| `mention`, `reply`, `reaction` | Api\TicketCommentController | `tickets.inbox?<ticket id>` | none | `/tickets/:id` (id from the URL query key) |
| `backup` | CreateBackup (admins) | `route('backup')` | `consecutive_failures` | none: only marked read |
| create-ticket view | `tickets/create` (notifyUnit) | `/tickets/inbox` | none | `/tickets` |

Rules (`notificationDestination`): `data.ticket_id` wins; otherwise a
`/tickets/...` URL yields `/tickets/:id` when a numeric path segment or query
key exists, else `/tickets`; `/todos`, `/todo`, `/calendar` give `/todos`;
anything else is only marked read and stays in the app.

Write endpoints need the `notifications:write` ability. Tokens issued before
asgarimehdi/h-dashboard#1002 lack it and get `403`; the app asks the user to
sign out and in once.

## بررسی پس‌زمینه (#40)

- `workmanager` هر ۱۵ دقیقه (حداقل مجاز اندروید) و فقط با شبکه، `unread-count` را می‌خواند؛ اگر صفر نبود، صفحه اول اعلان‌ها را می‌گیرد و برای اعلان‌های خوانده‌نشدهٔ جدید اعلان محلی (`flutter_local_notifications`) می‌سازد.
- اجرای اول فقط شناسه‌ها را ثبت می‌کند (بدون سیل اعلان). شناسه‌های اعلان‌شده در secure storage (حداکثر ۲۰۰) نگه داشته می‌شوند و با خروج پاک می‌شوند.
- حداکثر ۵ اعلان جدا؛ بقیه در یک اعلان خلاصه. لمس اعلان به مقصد (مثلاً تیکت) می‌رود.
- با خروج از حساب یا خاموش‌کردن سوییچ «اعلان در پس‌زمینه» (پروفایل) کار لغو می‌شود. خطای ۴۰۱ در پس‌زمینه نادیده گرفته می‌شود؛ اپ هنگام بازشدن نشست را مدیریت می‌کند.
- FCM استفاده نمی‌شود. وقتی B5 (#45، ntfy/UnifiedPush) آماده شد، polling جایگزین می‌شود (چک‌باکس باز در #40).
