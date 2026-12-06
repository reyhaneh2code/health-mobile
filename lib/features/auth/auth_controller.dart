import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/network/providers.dart';

/// Whether a token exists. `unknown` only while the stored token loads.
enum AuthStatus { unknown, signedOut, signedIn }

/// Holds the session state the router redirects on. The login flow (#9)
/// calls [signIn]; 401 handling and logout (#10) call [signOut].
class AuthController extends Notifier<AuthStatus> {
  @override
  AuthStatus build() {
    unawaited(_load());
    return AuthStatus.unknown;
  }

  Future<void> _load() async {
    final token = await ref.read(tokenStoreProvider).read();
    if (state != AuthStatus.unknown) return;
    state = (token == null || token.isEmpty)
        ? AuthStatus.signedOut
        : AuthStatus.signedIn;
  }

  Future<void> signIn(String token) async {
    await ref.read(tokenStoreProvider).write(token);
    state = AuthStatus.signedIn;
  }

  Future<void> signOut() async {
    await ref.read(tokenStoreProvider).clear();
    state = AuthStatus.signedOut;
  }

  /// State only, for when the token is already cleared elsewhere.
  void markSignedOut() => state = AuthStatus.signedOut;
}

final authControllerProvider = NotifierProvider<AuthController, AuthStatus>(
  AuthController.new,
);
