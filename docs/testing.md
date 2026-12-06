# قرارداد تست

- هر feature حداقل: یک تست مخزن داده (unit) با `FakeApi` + fixture، و یک تست widget برای صفحه اصلی.
- نمونه‌ها: `test/features/sample/`.
- ابزارها: `test/support/fake_api.dart` (سرور جعلی مسیرمحور و ثبت درخواست‌ها)، `test/support/fixtures.dart` (خواندن `test/fixtures/*.json`)، `test/support/test_container.dart` (override ها و `ProviderContainer`).
- fixtureها هم‌شکل Resourceهای بک‌اند و ساختگی‌اند؛ با دسترسی به staging با نسخه پاک‌سازی‌شده پاسخ واقعی جایگزین شوند.
- `integration_test/` اسکلت برای #33 است و روی دستگاه/شبیه‌ساز اجرا می‌شود (در CI عادی `flutter test` اجرا نمی‌شود).
