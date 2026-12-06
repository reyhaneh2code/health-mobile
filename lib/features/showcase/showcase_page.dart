import 'package:hdashboard/core/i18n/digits.dart';
import 'package:hdashboard/core/i18n/jalali_format.dart';
import 'package:hdashboard/core/widgets/state_views.dart';
import 'package:material_ui/material_ui.dart';

/// Sample page used to check RTL layout, font and widgets in both themes.
/// Replaced by the real home once navigation lands.
class ShowcasePage extends StatelessWidget {
  const ShowcasePage({required this.envName, super.key});

  final String envName;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final ago = JalaliFormat.relative(now.subtract(const Duration(minutes: 5)));
    return Scaffold(
      appBar: AppBar(title: Text('داشبورد سلامت ($envName)')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.event),
              title: Text(JalaliFormat.dateLong(now)),
              subtitle: Text(
                '${JalaliFormat.dateTime(now)} • $ago',
              ),
              trailing: Text(Digits.toPersian(1234567)),
            ),
          ),
          const SizedBox(height: 12),
          const TextField(
            decoration: InputDecoration(
              labelText: 'کد ملی',
              prefixIcon: Icon(Icons.badge_outlined),
            ),
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => showErrorSnackBar(context, 'خطای نمونه'),
            child: const Text('نمایش پیام خطا'),
          ),
          const SizedBox(height: 12),
          const SizedBox(height: 120, child: LoadingView()),
          const SizedBox(height: 160, child: EmptyView()),
          SizedBox(
            height: 260,
            child: ErrorView(message: 'خطا در دریافت اطلاعات', onRetry: () {}),
          ),
        ],
      ),
    );
  }
}
