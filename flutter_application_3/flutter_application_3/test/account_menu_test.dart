import 'package:flutter/material.dart';
import 'package:flutter_application_3/core/providers.dart';
import 'package:flutter_application_3/core/widgets/app_shell.dart';
import 'package:flutter_application_3/features/auth/session_controller.dart';
import 'package:flutter_application_3/models/models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class FakeSession extends SessionController {
  int logouts = 0;
  @override
  SessionState build() => SessionState.signedIn(UserInfo({
        'id': 1, 'fullName': 'Test User', 'email': 't@example.com', 'role': Roles.hr,
        'permissions': <String>[], 'mustChangePassword': false,
      }));
  @override
  Future<void> logout({bool everywhere = false}) async {
    logouts++;
    state = const SessionState.signedOut();
  }
}

void main() {
  testWidgets('choosing Sign out in the account menu signs the user out', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final original = FlutterError.onError;
    FlutterError.onError = (d) { if (!d.exceptionAsString().contains('overflowed')) original?.call(d); };
    addTearDown(() => FlutterError.onError = original);
    final fake = FakeSession();
    final router = GoRouter(initialLocation: '/hr', routes: [
      GoRoute(path: '/login', builder: (_, _) => const Text('login page')),
      ShellRoute(
        builder: (_, s, child) => AppShell(location: s.uri.path, child: child),
        routes: [GoRoute(path: '/hr', builder: (_, _) => const Text('hr home'))],
      ),
    ]);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sessionProvider.overrideWith(() => fake),
        unreadCountProvider.overrideWith((ref) async => 0),
      ],
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Account'));
    await tester.pumpAndSettle();
    expect(find.text('Sign out'), findsOneWidget);
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    // A confirmation dialog appears first; nothing happens until it is confirmed.
    expect(find.text('Sign out?'), findsOneWidget);
    expect(fake.logouts, 0);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await tester.pumpAndSettle();
    expect(fake.logouts, 1);
  });

  testWidgets('Sign out still works if the layout switches while the menu is open', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final original = FlutterError.onError;
    FlutterError.onError = (d) { if (!d.exceptionAsString().contains('overflowed')) original?.call(d); };
    addTearDown(() => FlutterError.onError = original);
    final fake = FakeSession();
    final router = GoRouter(initialLocation: '/hr', routes: [
      GoRoute(path: '/login', builder: (_, _) => const Text('login page')),
      ShellRoute(
        builder: (_, s, child) => AppShell(location: s.uri.path, child: child),
        routes: [GoRoute(path: '/hr', builder: (_, _) => const Text('hr home'))],
      ),
    ]);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sessionProvider.overrideWith(() => fake),
        unreadCountProvider.overrideWith((ref) async => 0),
      ],
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Account'));
    await tester.pumpAndSettle();
    expect(find.text('Sign out'), findsOneWidget);
    tester.view.physicalSize = const Size(700, 900);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    // A confirmation dialog appears first; nothing happens until it is confirmed.
    expect(find.text('Sign out?'), findsOneWidget);
    expect(fake.logouts, 0);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await tester.pumpAndSettle();
    expect(fake.logouts, 1);
  });
}
