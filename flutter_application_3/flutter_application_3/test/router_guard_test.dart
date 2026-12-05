import 'package:flutter_application_3/core/router/app_router.dart';
import 'package:flutter_application_3/features/auth/session_controller.dart';
import 'package:flutter_application_3/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

UserInfo user(String role, {bool mustChange = false}) =>
    UserInfo({'id': 1, 'fullName': 'Test User', 'email': 't@example.com', 'role': role, 'permissions': <String>[], 'mustChangePassword': mustChange});

String? go(SessionState s, String location) => guard(s, Uri.parse(location));

void main() {
  const signedOut = SessionState.signedOut();
  final admin = SessionState.signedIn(user(Roles.admin));
  final hr = SessionState.signedIn(user(Roles.hr));
  final candidate = SessionState.signedIn(user(Roles.candidate));

  group('while the session is being restored', () {
    test('every route waits on the splash screen and remembers where it was going', () {
      expect(go(const SessionState.unknown(), '/hr/jobs'), '/splash?from=${Uri.encodeComponent('/hr/jobs')}');
      expect(go(const SessionState.unknown(), '/splash'), isNull);
    });
  });

  group('signed out', () {
    test('public pages are open', () {
      for (final p in ['/login', '/register', '/forgot-password', '/reset-password?email=a&token=b', '/jobs', '/jobs/12']) {
        expect(go(signedOut, p), isNull, reason: p);
      }
    });

    test('private pages send the visitor to sign in and come back afterwards', () {
      expect(go(signedOut, '/hr/applications/5'), '/login?from=${Uri.encodeComponent('/hr/applications/5')}');
      expect(go(signedOut, '/admin'), '/login?from=${Uri.encodeComponent('/admin')}');
    });

    test('splash without a target goes to plain sign-in', () {
      expect(go(signedOut, '/splash'), '/login');
    });
  });

  group('signed in', () {
    test('each role lands on its own home', () {
      expect(go(admin, '/login'), '/admin');
      expect(go(hr, '/login'), '/hr');
      expect(go(candidate, '/login'), '/candidate');
    });

    test('role areas are not reachable by other roles (UI only; the API enforces this too)', () {
      expect(go(candidate, '/hr/jobs'), '/candidate');
      expect(go(candidate, '/admin/users'), '/candidate');
      expect(go(hr, '/admin/users'), '/hr');
      expect(go(hr, '/candidate/profile'), '/hr');
      expect(go(admin, '/hr/hiring-requests/new'), '/admin');
      expect(go(admin, '/candidate'), '/admin');
    });

    test('own area and shared pages are allowed', () {
      expect(go(hr, '/hr/interviews/3'), isNull);
      expect(go(admin, '/admin/reports'), isNull);
      expect(go(candidate, '/jobs/4'), isNull);
      expect(go(hr, '/notifications'), isNull);
    });

    test('a forced password change blocks everything else', () {
      final forced = SessionState.signedIn(user(Roles.hr, mustChange: true));
      expect(go(forced, '/hr'), '/change-password');
      expect(go(forced, '/jobs'), '/change-password');
      expect(go(forced, '/change-password'), isNull);
    });

    test('splash forwards to the remembered page but never to sign-in or splash', () {
      expect(go(hr, '/splash?from=${Uri.encodeComponent('/hr/jobs/2')}'), '/hr/jobs/2');
      expect(go(hr, '/splash?from=${Uri.encodeComponent('/login')}'), '/hr');
      expect(go(hr, '/splash?from=${Uri.encodeComponent('https://evil.example')}'), '/hr');
    });
  });
}
