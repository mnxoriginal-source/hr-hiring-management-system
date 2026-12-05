import 'package:flutter/material.dart';
import 'package:flutter_application_3/core/config/server_settings.dart';
import 'package:flutter_application_3/core/providers.dart';
import 'package:flutter_application_3/features/auth/auth_screens.dart';
import 'package:flutter_application_3/features/auth/session_controller.dart';
import 'package:flutter_application_3/l10n/app_localizations.dart';
import 'package:flutter_application_3/models/models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// An HR user signed in with a temporary password.
class FirstLoginSession extends SessionController {
  @override
  SessionState build() => SessionState.signedIn(_user(mustChange: true));

  static UserInfo _user({required bool mustChange}) => UserInfo({
        'id': 7, 'fullName': 'New HR', 'email': 'hr@example.com', 'role': Roles.hr,
        'permissions': <String>[], 'mustChangePassword': mustChange,
      });

  @override
  Future<void> changePassword(String current, String next) async {
    state = SessionState.signedIn(_user(mustChange: false)); // what the server returns after a change
  }
}

void main() {
  testWidgets('after changing a temporary password the HR user lands on their home page', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(initialLocation: '/change-password', routes: [
      GoRoute(path: '/change-password', builder: (_, _) => const ChangePasswordScreen()),
      GoRoute(path: '/hr', builder: (_, _) => const Text('hr home')),
    ]);
    await tester.pumpWidget(ProviderScope(
      overrides: [sessionProvider.overrideWith(FirstLoginSession.new)],
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    ));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    expect(fields, findsNWidgets(3));
    await tester.enterText(fields.at(0), 'Temporary1!');
    await tester.enterText(fields.at(1), 'BrandNew123!');
    await tester.enterText(fields.at(2), 'BrandNew123!');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();

    expect(find.text('hr home'), findsOneWidget);
  });

  test('server links are cleaned up before use', () {
    expect(ServerSettings.normalize('abc.trycloudflare.com'), 'https://abc.trycloudflare.com');
    expect(ServerSettings.normalize(' https://abc.trycloudflare.com/#/login '), 'https://abc.trycloudflare.com');
    expect(ServerSettings.normalize('http://192.168.1.5:8080/jobs'), 'http://192.168.1.5:8080');
    expect(ServerSettings.normalize(''), isNull);
    expect(ServerSettings.normalize('ftp://x'), isNull);
  });
}
