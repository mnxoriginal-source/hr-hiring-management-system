import 'package:flutter/material.dart';
import 'package:flutter_application_3/core/providers.dart';
import 'package:flutter_application_3/core/widgets/charts.dart';
import 'package:flutter_application_3/core/widgets/common.dart';
import 'package:flutter_application_3/features/admin/admin_screens.dart';
import 'package:flutter_application_3/features/auth/auth_screens.dart';
import 'package:flutter_application_3/l10n/app_localizations.dart';
import 'package:flutter_application_3/models/models.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'api_client_test.dart' show MemoryTokenStorage;

/// Plain theme: tests must not fetch web fonts.
Widget host(Widget child) => ProviderScope(
      overrides: [tokenStorageProvider.overrideWithValue(MemoryTokenStorage())],
      child: MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: child),
      ),
    );

void main() {
  testWidgets('status chip shows a readable label', (tester) async {
    await tester.pumpWidget(host(const StatusChip('ChangesRequested')));
    expect(find.text('Changes requested'), findsOneWidget);
  });

  testWidgets('email status never claims delivery', (tester) async {
    await tester.pumpWidget(host(const EmailStatusRows(points: [
      ChartPoint({'label': 'AcceptedByProvider', 'value': 3}),
      ChartPoint({'label': 'NotConfigured', 'value': 5}),
    ])));
    expect(find.text('Accepted by the mail server'), findsOneWidget);
    expect(find.text('Not sent: no mail server configured'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    expect(find.textContaining('does not confirm the message reached the inbox'), findsOneWidget);
    expect(find.textContaining('Delivered'), findsNothing);
  });

  testWidgets('bar list hides empty categories when asked and labels each bar', (tester) async {
    await tester.pumpWidget(host(const SizedBox(
      width: 500,
      child: BarList(hideZero: true, points: [
        ChartPoint({'label': 'Applied', 'value': 4}),
        ChartPoint({'label': 'Offer', 'value': 0}),
      ]),
    )));
    expect(find.text('Applied'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('Offer'), findsNothing);
  });

  testWidgets('pager moves between pages', (tester) async {
    var page = 1;
    await tester.pumpWidget(host(StatefulBuilder(
      builder: (c, set) => Pager(page: page, totalPages: 3, total: 55, onPage: (p) => set(() => page = p)),
    )));
    expect(find.text('Page 1 of 3 (55 total)'), findsOneWidget);
    await tester.tap(find.byTooltip('Next page'));
    await tester.pump();
    expect(find.text('Page 2 of 3 (55 total)'), findsOneWidget);
  });

  testWidgets('empty state explains what to do', (tester) async {
    await tester.pumpWidget(host(const EmptyState(icon: Icons.work_outline, title: 'No vacancies yet', message: 'Open an approved request.')));
    expect(find.text('No vacancies yet'), findsOneWidget);
    expect(find.text('Open an approved request.'), findsOneWidget);
  });

  testWidgets('sign-in form validates before calling the server', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(host(const LoginScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Sign in'), findsWidgets);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pump();
    expect(find.text('Required'), findsWidgets);

    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'not-an-email');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pump();
    expect(find.text('Enter a valid email address'), findsOneWidget);
  });
}
