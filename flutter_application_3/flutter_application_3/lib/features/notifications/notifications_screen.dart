import '../../core/i18n/tr.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../models/models.dart';

final notificationsProvider = FutureProvider.autoDispose.family<Paged<AppNotification>, bool>((ref, unreadOnly) async =>
    Paged.fromJson(
        await ref.read(apiClientProvider).getMap('/api/notifications', query: {'pageSize': 50, 'unreadOnly': unreadOnly}),
        AppNotification.new));

IconData _iconFor(String type) => switch (type) {
      'Interview' => Icons.event_outlined,
      'Decision' => Icons.flag_outlined,
      'Training' => Icons.school_outlined,
      'HiringRequest' => Icons.assignment_outlined,
      'Account' => Icons.person_outline,
      'Application' => Icons.description_outlined,
      _ => Icons.notifications_none,
    };

/// In-app notification list (email delivery is tracked separately on the server).
class NotificationList extends ConsumerStatefulWidget {
  const NotificationList({super.key, this.onOpen});
  final VoidCallback? onOpen;
  @override
  ConsumerState<NotificationList> createState() => _NotificationListState();
}

class _NotificationListState extends ConsumerState<NotificationList> {
  bool _unreadOnly = false;

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(notificationsProvider(_unreadOnly));
    final api = ref.read(apiClientProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        FilterChip(label: Text(tr('Unread only')), selected: _unreadOnly, onSelected: (v) => setState(() => _unreadOnly = v)),
        const Spacer(),
        TextButton(
          onPressed: () async {
            await runAction(context, () => api.post('/api/notifications/read-all'), success: tr('All notifications marked as read'));
            ref.invalidate(notificationsProvider);
          },
          child: Text(tr('Mark all as read')),
        ),
      ]),
      const SizedBox(height: 8),
      AsyncBody<Paged<AppNotification>>(
        value: data,
        onRetry: () => ref.invalidate(notificationsProvider(_unreadOnly)),
        builder: (page) => page.items.isEmpty
            ? EmptyState(icon: Icons.notifications_none, title: tr('You are all caught up'), message: tr('Updates about your work appear here.'))
            : Column(children: [
                for (final n in page.items)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    leading: CircleAvatar(
                      backgroundColor: (n.isRead ? AppColors.slate : AppColors.blue).withValues(alpha: 0.1),
                      child: Icon(_iconFor(n.type), size: 20, color: n.isRead ? AppColors.slate : AppColors.blue),
                    ),
                    title: Text(n.title, style: TextStyle(fontWeight: n.isRead ? FontWeight.w500 : FontWeight.w700)),
                    subtitle: Text(tr('{0}\n{1}', [n.message, Fmt.relative(n.createdAt)])),
                    isThreeLine: true,
                    trailing: n.isRead ? null : Container(width: 8, height: 8, decoration: const BoxDecoration(color: AppColors.blue, shape: BoxShape.circle)),
                    onTap: () async {
                      if (!n.isRead) {
                        try {
                          await api.post('/api/notifications/${n.id}/read');
                        } catch (_) {}
                        ref.invalidate(notificationsProvider);
                      }
                      if (n.link != null && context.mounted) {
                        widget.onOpen?.call();
                        context.go(n.link!);
                      }
                    },
                  ),
              ]),
      ),
    ]);
  }
}

class NotificationsSheet {
  static Future<void> show(BuildContext context) {
    final wide = Breakpoints.isWide(context);
    Widget body(BuildContext c) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text(tr('Notifications'), style: Theme.of(c).textTheme.titleLarge)),
              IconButton(tooltip: tr('Close'), onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close)),
            ]),
            const SizedBox(height: 8),
            Expanded(child: SingleChildScrollView(child: NotificationList(onOpen: () => Navigator.pop(c)))),
          ]),
        );
    if (wide) {
      return showGeneralDialog(
        context: context,
        barrierDismissible: true,
        barrierLabel: tr('Close notifications'),
        pageBuilder: (c, _, _) => Align(
          alignment: Alignment.centerRight,
          child: Material(
            elevation: 8,
            child: SizedBox(width: 420, height: double.infinity, child: SafeArea(child: body(c))),
          ),
        ),
      );
    }
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (c) => SizedBox(height: MediaQuery.sizeOf(c).height * 0.85, child: body(c)),
    );
  }
}

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});
  @override
  Widget build(BuildContext context) =>
      PageBody(maxWidth: 760, children: [PageHeader(title: tr('Notifications')), NotificationList()]);
}
