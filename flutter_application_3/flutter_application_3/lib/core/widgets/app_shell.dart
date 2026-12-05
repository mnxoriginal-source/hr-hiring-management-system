import '../i18n/tr.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/notifications/notifications_screen.dart';
import '../../models/models.dart';
import '../providers.dart';
import '../theme/app_colors.dart';
import 'appearance_buttons.dart';
import 'brand.dart';
import 'common.dart';

class NavItem {
  const NavItem(this.label, this.icon, this.path, {this.exact = false});
  final String label;
  final IconData icon;
  final String path;
  final bool exact;
}

List<NavItem> navFor(UserInfo? user) {
  if (user == null) {
    return const [NavItem('Find jobs', Icons.travel_explore_outlined, '/jobs')];
  }
  if (user.isAdmin) {
    return const [
      NavItem('Overview', Icons.space_dashboard_outlined, '/admin', exact: true),
      NavItem('HR team', Icons.badge_outlined, '/admin/users'),
      NavItem('Departments', Icons.apartment_outlined, '/admin/departments'),
      NavItem('Workflow & screening', Icons.tune_outlined, '/admin/settings'),
      NavItem('Reports', Icons.insert_chart_outlined, '/admin/reports'),
      NavItem('Audit log', Icons.receipt_long_outlined, '/admin/audit'),
    ];
  }
  if (user.isHr) {
    return const [
      NavItem('Overview', Icons.space_dashboard_outlined, '/hr', exact: true),
      NavItem('Hiring requests', Icons.assignment_outlined, '/hr/hiring-requests'),
      NavItem('Vacancies', Icons.work_outline, '/hr/jobs'),
      NavItem('Applicants', Icons.people_alt_outlined, '/hr/applications'),
      NavItem('Interviews', Icons.event_outlined, '/hr/interviews'),
      NavItem('Training', Icons.school_outlined, '/hr/training'),
      NavItem('Reports', Icons.insert_chart_outlined, '/hr/reports'),
    ];
  }
  return const [
    NavItem('Home', Icons.home_outlined, '/candidate', exact: true),
    NavItem('Find jobs', Icons.travel_explore_outlined, '/jobs'),
    NavItem('My applications', Icons.description_outlined, '/candidate/applications'),
    NavItem('Interviews', Icons.event_outlined, '/candidate/interviews'),
    NavItem('Profile & CV', Icons.person_outline, '/candidate/profile'),
    NavItem('Saved jobs', Icons.bookmark_outline, '/candidate/saved'),
    NavItem('Training', Icons.school_outlined, '/candidate/training'),
  ];
}

bool _isActive(NavItem item, String location) =>
    item.exact ? location == item.path : (location == item.path || location.startsWith('${item.path}/'));

final unreadCountProvider = FutureProvider.autoDispose<int>((ref) async {
  final session = ref.watch(sessionProvider);
  if (!session.isSignedIn) return 0;
  final r = await ref.read(apiClientProvider).getMap('/api/notifications/unread-count');
  return (r['count'] as num?)?.toInt() ?? 0;
});

/// Role-aware application frame.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.child, required this.location});
  final Widget child;
  final String location;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).user;
    final items = navFor(user);
    final wide = Breakpoints.isWide(context);

    if (user == null) return _PublicFrame(child: child);

    final current = items.where((i) => _isActive(i, location)).firstOrNull;
    final topBar = _TopBar(title: current?.label ?? '', showMenu: !wide);

    if (wide) {
      return Scaffold(
        body: Row(children: [
          _Sidebar(items: items, location: location, user: user),
          Expanded(child: Column(children: [topBar, Expanded(child: child)])),
        ]),
      );
    }
    return Scaffold(
      drawer: Drawer(
        backgroundColor: AppColors.navy,
        child: _SidebarContent(items: items, location: location, user: user, inDrawer: true),
      ),
      body: SafeArea(bottom: false, child: Column(children: [topBar, Expanded(child: child)])),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.items, required this.location, required this.user});
  final List<NavItem> items;
  final String location;
  final UserInfo user;

  @override
  Widget build(BuildContext context) => Container(
        width: 260,
        color: AppColors.navy,
        child: SafeArea(child: _SidebarContent(items: items, location: location, user: user)),
      );
}

class _SidebarContent extends ConsumerWidget {
  const _SidebarContent({required this.items, required this.location, required this.user, this.inDrawer = false});
  final List<NavItem> items;
  final String location;
  final UserInfo user;
  final bool inDrawer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final roleLine = user.isAdmin
        ? tr('Administrator')
        : user.isHr
            ? (user.permissions.isEmpty ? tr('HR') : '${tr('HR')} · ${user.permissions.map(Permissions.label).join(tr(', '))}')
            : tr('Candidate');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Padding(padding: EdgeInsets.fromLTRB(22, 26, 16, 26), child: BrandLockup(onDark: true)),
      Expanded(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          children: [
            for (final item in items)
              _NavTile(
                item: item,
                active: _isActive(item, location),
                onTap: () {
                  if (inDrawer) Navigator.of(context).pop();
                  context.go(item.path);
                },
              ),
          ],
        ),
      ),
      Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.06), borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: AppColors.blueOnDark.withValues(alpha: 0.25),
            child: Text(user.initials, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(user.fullName, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleSmall?.copyWith(color: Colors.white)),
              Text(roleLine, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.bodySmall?.copyWith(color: Colors.white60, fontSize: 11.5)),
            ]),
          ),
        ]),
      ),
    ]);
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({required this.item, required this.active, required this.onTap});
  final NavItem item;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: active ? Colors.white.withValues(alpha: 0.10) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(children: [
              // Active marker echoes the teal connector of the mark.
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 3,
                height: 18,
                decoration: BoxDecoration(
                    color: active ? AppColors.tealOnDark : Colors.transparent, borderRadius: BorderRadius.circular(2)),
              ),
              const SizedBox(width: 10),
              Icon(item.icon, size: 20, color: active ? Colors.white : Colors.white60),
              const SizedBox(width: 12),
              Expanded(
                child: Text(tr(item.label),
                    style: t.bodyMedium?.copyWith(
                        color: active ? Colors.white : Colors.white70, fontWeight: active ? FontWeight.w700 : FontWeight.w500)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends ConsumerWidget {
  const _TopBar({required this.title, required this.showMenu});
  final String title;
  final bool showMenu;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadCountProvider).value ?? 0;
    final session = ref.watch(sessionProvider);
    final scheme = Theme.of(context).colorScheme;
    final container = ProviderScope.containerOf(context, listen: false);
    final router = GoRouter.of(context);
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        border: Border(bottom: BorderSide(color: scheme.outline)),
      ),
      child: Row(children: [
        if (showMenu)
          Builder(
            builder: (c) => IconButton(
              tooltip: tr('Menu'),
              icon: const Icon(Icons.menu),
              onPressed: () => Scaffold.of(c).openDrawer(),
            ),
          ),
        if (showMenu) const BrandMark(size: 26),
        const SizedBox(width: 8),
        Expanded(child: Text(showMenu ? tr(title) : '', style: Theme.of(context).textTheme.titleMedium, overflow: TextOverflow.ellipsis)),
        const AppearanceButtons(),
        IconButton(
          tooltip: unread == 0 ? tr('Notifications') : tr('{0} unread notifications', [unread]),
          onPressed: () async {
            await NotificationsSheet.show(context);
            ref.invalidate(unreadCountProvider);
          },
          icon: Badge(
            isLabelVisible: unread > 0,
            label: Text(unread > 99 ? '99+' : '$unread'),
            backgroundColor: AppColors.danger,
            child: const Icon(Icons.notifications_none_rounded),
          ),
        ),
        PopupMenuButton<void>(
          tooltip: tr('Account'),
          position: PopupMenuPosition.under,
          icon: CircleAvatar(
            radius: 16,
            backgroundColor: AppColors.blue.withValues(alpha: 0.12),
            child: Text(session.user?.initials ?? '?',
                style: const TextStyle(color: AppColors.blue, fontWeight: FontWeight.w800, fontSize: 12)),
          ),
          itemBuilder: (_) => [
            PopupMenuItem(
              enabled: false,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(session.user?.fullName ?? '', style: Theme.of(context).textTheme.titleSmall),
                Text(session.user?.email ?? '', style: Theme.of(context).textTheme.bodySmall),
              ]),
            ),
            const PopupMenuDivider(),
            // Actions run from each item's onTap with the container and router captured here, so they
            // still work if the shell is rebuilt (e.g. a layout switch) while the menu is open;
            // PopupMenuButton.onSelected is silently skipped once the button has been unmounted.
            PopupMenuItem(onTap: () => router.push('/change-password'), child: const _MenuRow(Icons.key_outlined, 'Change password')),
            PopupMenuItem(
              onTap: () async {
                final ctx = router.routerDelegate.navigatorKey.currentContext;
                if (ctx == null) return;
                if (await confirmAction(ctx,
                    title: tr('Sign out?'),
                    message: tr('You will need your email and password to sign in again.'),
                    confirmLabel: tr('Sign out'))) {
                  await container.read(sessionProvider.notifier).logout();
                }
              },
              child: const _MenuRow(Icons.logout, 'Sign out'),
            ),
            PopupMenuItem(
              onTap: () async {
                final ctx = router.routerDelegate.navigatorKey.currentContext;
                if (ctx == null) return;
                if (await confirmAction(ctx,
                    title: tr('Sign out on all devices?'),
                    message: tr('Every active session for your account, including this one, will be ended.'),
                    confirmLabel: tr('Sign out everywhere'))) {
                  await container.read(sessionProvider.notifier).logout(everywhere: true);
                }
              },
              child: const _MenuRow(Icons.devices_other_outlined, 'Sign out on all devices'),
            ),
          ],
        ),
      ]),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow(this.icon, this.label);
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) => Row(children: [Icon(icon, size: 20), const SizedBox(width: 12), Text(tr(label))]);
}

/// Frame for anonymous visitors browsing the job board.
class _PublicFrame extends StatelessWidget {
  const _PublicFrame({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final compact = Breakpoints.isCompact(context);
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Container(
            height: 68,
            padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 28),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Theme.of(context).colorScheme.outline))),
            child: Row(children: [
              InkWell(onTap: () => context.go('/jobs'), child: BrandLockup(compact: compact)),
              const Spacer(),
              const AppearanceButtons(),
              TextButton(onPressed: () => context.go('/login'), child: Text(tr('Sign in'))),
              const SizedBox(width: 6),
              FilledButton(onPressed: () => context.go('/register'), child: Text(compact ? tr('Join') : tr('Create account'))),
            ]),
          ),
          Expanded(child: child),
        ]),
      ),
    );
  }
}
