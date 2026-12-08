import 'package:hdashboard/core/i18n/digits.dart';
import 'package:hdashboard/core/i18n/jalali_format.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shamsi_date/shamsi_date.dart';

/// Asks for a Jalali date (day, month, year dropdowns). Returns the chosen
/// day at local midnight, or null when cancelled.
Future<DateTime?> pickJalaliDate(
  BuildContext context, {
  DateTime? initial,
  String title = 'انتخاب تاریخ',
}) => showDialog<DateTime>(
  context: context,
  builder: (_) => JalaliDateDialog(initial: initial, title: title),
);

class JalaliDateDialog extends StatefulWidget {
  const JalaliDateDialog({required this.title, this.initial, super.key});

  final DateTime? initial;
  final String title;

  @override
  State<JalaliDateDialog> createState() => _JalaliDateDialogState();
}

class _JalaliDateDialogState extends State<JalaliDateDialog> {
  late final Jalali _today = Jalali.now();
  late int _y;
  late int _m;
  late int _d;

  @override
  void initState() {
    super.initState();
    final j = widget.initial == null
        ? _today
        : Jalali.fromDateTime(widget.initial!.toLocal());
    _y = j.year;
    _m = j.month;
    _d = j.day;
  }

  int get _len => Jalali(_y, _m).monthLength;

  @override
  Widget build(BuildContext context) {
    final years = [for (var i = -2; i <= 3; i++) _today.year + i];
    if (!years.contains(_y)) years.add(_y);
    years.sort();
    if (_d > _len) _d = _len;
    return AlertDialog(
      title: Text(widget.title),
      content: Row(
        children: [
          Expanded(
            child: DropdownButton<int>(
              value: _d,
              isExpanded: true,
              items: [
                for (var i = 1; i <= _len; i++)
                  DropdownMenuItem(value: i, child: Text(Digits.toPersian(i))),
              ],
              onChanged: (v) => setState(() => _d = v!),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: DropdownButton<int>(
              value: _m,
              isExpanded: true,
              items: [
                for (var i = 1; i <= 12; i++)
                  DropdownMenuItem(
                    value: i,
                    child: Text(JalaliFormat.monthNames[i - 1]),
                  ),
              ],
              onChanged: (v) => setState(() => _m = v!),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: DropdownButton<int>(
              value: _y,
              isExpanded: true,
              items: [
                for (final y in years)
                  DropdownMenuItem(value: y, child: Text(Digits.toPersian(y))),
              ],
              onChanged: (v) => setState(() => _y = v!),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('انصراف'),
        ),
        FilledButton(
          onPressed: () {
            final g = Jalali(_y, _m, _d).toDateTime();
            Navigator.pop(context, DateTime(g.year, g.month, g.day));
          },
          child: const Text('تایید'),
        ),
      ],
    );
  }
}
