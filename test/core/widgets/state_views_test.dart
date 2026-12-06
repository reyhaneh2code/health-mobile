import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/widgets/state_views.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Widget wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

  testWidgets('ErrorView retry callback', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      wrap(ErrorView(message: 'خطا', onRetry: () => taps++)),
    );
    await tester.tap(find.text('تلاش مجدد'));
    expect(taps, 1);
  });

  testWidgets('EmptyView and LoadingView render', (tester) async {
    await tester.pumpWidget(wrap(const EmptyView()));
    expect(find.text('موردی برای نمایش وجود ندارد.'), findsOneWidget);
    await tester.pumpWidget(wrap(const LoadingView()));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('showErrorSnackBar shows message', (tester) async {
    await tester.pumpWidget(
      wrap(
        Builder(
          builder: (c) => TextButton(
            onPressed: () => showErrorSnackBar(c, 'مشکل'),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pump();
    expect(find.text('مشکل'), findsOneWidget);
  });
}
