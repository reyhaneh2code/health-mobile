import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/features/auth/auth_repository.dart';

/// Shown on the login page after the session was ended by a 401.
const sessionExpiredMessage = 'نشست شما منقضی شد، دوباره وارد شوید';

/// One-shot notice for the login page; cleared on sign-in.
class SessionNotice extends Notifier<String?> {
  @override
  String? build() => null;

  // ignore: use_setters_to_change_properties, notifier method API
  void show(String? message) => state = message;
}

final sessionNoticeProvider = NotifierProvider<SessionNotice, String?>(
  SessionNotice.new,
);

/// Whether a token exists. `unknown` only while the stored token loads.
enum AuthStatus { unknown, signedOut, signedIn }

/// Holds the session state the router redirects on. The login flow (#9)
/// calls [signIn]; 401 handling and logout (#10) call [signOut].
class AuthController extends Notifier<AuthStatus> {
  @override
  AuthStatus build() {
    // Any 401 while signed in ends the session (login's own 401 is ignored
    // because the status is then signedOut).
    final sub = ref
        .watch(apiClientProvider)
        .onUnauthorized
        .listen((_) => unawaited(expireSession()));
    ref.onDispose(sub.cancel);
    unawaited(_load());
    return AuthStatus.unknown;
  }

  Future<void> _load() async {
    final token = await ref.read(tokenStoreProvider).read();
    if (state != AuthStatus.unknown) return;
    if (token == null || token.isEmpty) {
      state = AuthStatus.signedOut;
      return;
    }
    state = AuthStatus.signedIn;
    await validateToken();
  }

  /// `GET /api/user` with the stored token. Only a 401 ends the session
  /// (via the shared 401 handler); offline or server errors keep the user
  /// signed in so the app still opens without a connection.
  Future<void> validateToken() async {
    try {
      await ref.read(authRepositoryProvider).fetchUser();
    } on ApiFailure {
      // 401 is handled by the client's onUnauthorized stream.
    }
  }

  /// Clears the token and returns to login with an expiry notice.
  Future<void> expireSession() async {
    if (state != AuthStatus.signedIn) return;
    ref.read(sessionNoticeProvider.notifier).show(sessionExpiredMessage);
    await ref.read(tokenStoreProvider).clear();
    state = AuthStatus.signedOut;
  }

  Future<void> signIn(String token) async {
    await ref.read(tokenStoreProvider).write(token);
    ref.read(sessionNoticeProvider.notifier).show(null);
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
