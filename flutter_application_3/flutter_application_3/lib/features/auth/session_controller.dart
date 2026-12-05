import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/providers.dart';
import '../../models/models.dart';

enum SessionStatus { unknown, signedOut, signedIn }

class SessionState {
  const SessionState._(this.status, this.user, {this.expired = false});
  const SessionState.unknown() : this._(SessionStatus.unknown, null);
  const SessionState.signedOut({bool expired = false}) : this._(SessionStatus.signedOut, null, expired: expired);
  const SessionState.signedIn(UserInfo user) : this._(SessionStatus.signedIn, user);

  final SessionStatus status;
  final UserInfo? user;

  /// True when the user was signed out because the session could not be renewed.
  final bool expired;

  bool get isSignedIn => status == SessionStatus.signedIn;
}

/// Owns the signed-in user. The UI uses the role only to choose screens;
/// every permission is re-checked by the backend on each request.
class SessionController extends Notifier<SessionState> {
  ApiClient get _api => ref.read(apiClientProvider);

  @override
  SessionState build() {
    final api = ref.read(apiClientProvider);
    api.onSessionExpired = () {
      if (state.isSignedIn) state = const SessionState.signedOut(expired: true);
    };
    api.onRefreshed = (auth) {
      final user = AuthResult(auth).user;
      if (state.isSignedIn) state = SessionState.signedIn(user);
    };
    Future.microtask(_restore);
    return const SessionState.unknown();
  }

  Future<void> _restore() async {
    final auth = await _api.refreshSession();
    state = auth == null ? const SessionState.signedOut() : SessionState.signedIn(AuthResult(auth).user);
  }

  Future<void> _apply(Map<String, dynamic> json) async {
    final auth = AuthResult(json);
    await _api.setSession(auth.accessToken, auth.refreshToken);
    state = SessionState.signedIn(auth.user);
  }

  Future<void> login(String email, String password) async =>
      _apply(Map<String, dynamic>.from(await _api.post('/api/auth/login', {'email': email.trim(), 'password': password}, true)));

  Future<void> register({required String fullName, required String email, required String password, String? phone}) async =>
      _apply(Map<String, dynamic>.from(await _api.post('/api/auth/register',
          {'fullName': fullName.trim(), 'email': email.trim(), 'password': password, 'phone': phone}, true)));

  Future<void> changePassword(String current, String next) async =>
      _apply(await _api.postMap('/api/auth/change-password', {'currentPassword': current, 'newPassword': next}));

  Future<void> reloadUser() async {
    final me = UserInfo(await _api.getMap('/api/auth/me'));
    state = SessionState.signedIn(me);
  }

  Future<void> logout({bool everywhere = false}) async {
    try {
      if (everywhere) {
        await _api.post('/api/auth/logout-all');
      } else {
        final refresh = await ref.read(tokenStorageProvider).readRefreshToken();
        if (refresh != null) await _api.post('/api/auth/logout', {'refreshToken': refresh}, true);
      }
    } catch (_) {
      // Signing out locally must always succeed, even when offline.
    } finally {
      try {
        await _api.clearSession();
      } finally {
        state = const SessionState.signedOut();
      }
    }
  }

  /// Local sign-out after account deletion.
  Future<void> forgetLocally() async {
    await _api.clearSession();
    state = const SessionState.signedOut();
  }
}
