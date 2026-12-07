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
