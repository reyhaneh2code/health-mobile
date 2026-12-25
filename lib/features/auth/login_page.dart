import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hdashboard/core/i18n/digits.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/core/router/app_router.dart';
import 'package:hdashboard/features/auth/auth_controller.dart';
import 'package:hdashboard/features/auth/auth_repository.dart';
import 'package:material_ui/material_ui.dart';

/// Validates a national code after digit normalisation: exactly 10 digits.
String? validateNationalCode(String? value) {
  final v = Digits.toLatin((value ?? '').trim());
  if (v.isEmpty) return 'کد ملی را وارد کنید';
  if (!RegExp(r'^\d{10}$').hasMatch(v)) return 'کد ملی باید ۱۰ رقم باشد';
  return null;
}

String? validatePassword(String? value) =>
    (value == null || value.isEmpty) ? 'رمز عبور را وارد کنید' : null;

/// Persian message for a failed login attempt.
String loginErrorMessage(ApiFailure f) => switch (f.kind) {
  ApiFailureKind.unauthorized => 'کد ملی یا رمز عبور اشتباه است',
  ApiFailureKind.rateLimited =>
    'تعداد تلاش زیاد است، یک دقیقه دیگر امتحان کنید',
  _ => f.message,
};

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _nCode = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  String? _error;
  String? _nCodeError;
  String? _passwordError;

  @override
  void dispose() {
    _nCode.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _error = null;
      _nCodeError = null;
      _passwordError = null;
    });
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      final result = await ref
          .read(authRepositoryProvider)
          .login(
            nCode: Digits.toLatin(_nCode.text.trim()),
            password: _password.text,
          );
      // Router redirects to home once the status flips.
      await ref
          .read(authControllerProvider.notifier)
          .signIn(result.token, expiresAt: result.expiresAt);
    } on ApiFailure catch (f) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        if (f.kind == ApiFailureKind.validation &&
            (f.fieldError('n_code') != null ||
                f.fieldError('password') != null)) {
          _nCodeError = f.fieldError('n_code');
          _passwordError = f.fieldError('password');
        } else {
          _error = loginErrorMessage(f);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ورود')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'داشبورد سلامت',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 24),
                    TextFormField(
                      key: const Key('nCodeField'),
                      controller: _nCode,
                      enabled: !_busy,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                          RegExp('[0-9۰-۹٠-٩]'),
                        ),
                        LengthLimitingTextInputFormatter(10),
                      ],
                      decoration: InputDecoration(
                        labelText: 'کد ملی',
                        errorText: _nCodeError,
                      ),
                      validator: validateNationalCode,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      key: const Key('passwordField'),
                      controller: _password,
                      enabled: !_busy,
                      obscureText: _obscure,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        labelText: 'رمز عبور',
                        errorText: _passwordError,
                        suffixIcon: IconButton(
                          tooltip: _obscure ? 'نمایش رمز' : 'پنهان کردن رمز',
                          icon: Icon(
                            _obscure ? Icons.visibility : Icons.visibility_off,
                          ),
                          onPressed: () => setState(() => _obscure = !_obscure),
                        ),
                      ),
                      validator: validatePassword,
                    ),
                    if (ref.watch(sessionNoticeProvider)
                        case final notice?) ...[
                      const SizedBox(height: 16),
                      Text(
                        notice,
                        key: const Key('sessionNotice'),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 16),
                      Text(
                        _error!,
                        key: const Key('loginError'),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    FilledButton(
                      key: const Key('loginButton'),
                      onPressed: _busy ? null : _submit,
                      child: _busy
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('ورود'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => context.go(serverSettingsPath),
                      child: const Text('تنظیم آدرس سرور'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
