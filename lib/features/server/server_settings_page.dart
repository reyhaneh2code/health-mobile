import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/config/server_url.dart';
import 'package:hdashboard/features/server/connection_check.dart';
import 'package:hdashboard/features/server/server_url_controller.dart';
import 'package:material_ui/material_ui.dart';

/// «آدرس سرور»: edit, test and save the h-dashboard address before login.
class ServerSettingsPage extends ConsumerStatefulWidget {
  const ServerSettingsPage({super.key});

  @override
  ConsumerState<ServerSettingsPage> createState() => _ServerSettingsPageState();
}

class _ServerSettingsPageState extends ConsumerState<ServerSettingsPage> {
  late final TextEditingController _controller;
  String? _error;
  ConnectionResult? _result;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: ref.read(serverUrlProvider));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String? _validated() {
    final url = normalizeServerUrl(_controller.text);
    setState(() {
      _error = url == null
          ? 'آدرس معتبر نیست؛ مثال: http://192.168.1.10:8000'
          : !isCleartextAllowed(url)
          ? 'برای آدرس بیرونی از https استفاده کنید؛ '
                'http فقط برای شبکه داخلی مجاز است.'
          : null;
      _result = null;
    });
    return url == null || !isCleartextAllowed(url) ? null : url;
  }

  Future<void> _test() async {
    final url = _validated();
    if (url == null) return;
    setState(() => _busy = true);
    final result = await checkConnection(url);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _result = result;
    });
  }

  Future<void> _save() async {
    final url = _validated();
    if (url == null) return;
    await ref.read(serverUrlProvider.notifier).change(url);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('آدرس سرور ذخیره شد.')));
    if (Navigator.of(context).canPop()) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('آدرس سرور')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _controller,
            keyboardType: TextInputType.url,
            textDirection: TextDirection.ltr,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: 'آدرس سرور',
              hintText: 'http://192.168.1.10:8000',
              errorText: _error,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'با تغییر آدرس، از حساب فعلی خارج می‌شوید.',
            style: theme.textTheme.bodySmall,
          ),
          if (_result != null) ...[
            const SizedBox(height: 12),
            Text(
              _result!.message,
              style: TextStyle(
                color: _result!.isSuccess
                    ? theme.colorScheme.primary
                    : theme.colorScheme.error,
              ),
            ),
          ],
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: _busy ? null : _test,
            child: _busy
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('تست اتصال'),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: const Text('ذخیره'),
          ),
        ],
      ),
    );
  }
}
