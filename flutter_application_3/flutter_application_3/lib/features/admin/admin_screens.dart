import '../../core/i18n/tr.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_exception.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/charts.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/forms.dart';
import '../../models/models.dart';
import '../auth/auth_screens.dart' show emailValidator, passwordValidator, requiredValidator;
import '../hr/hr_home_screen.dart' show chartPoints;
import '../public/job_board_screens.dart' show departmentsProvider;

final adminDashboardProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) => ref.read(apiClientProvider).getMap('/api/dashboard/admin'));

// ---------------------------------------------------------------- dashboard

class AdminHomeScreen extends ConsumerWidget {
  const AdminHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    return PageBody(
      onRefresh: () => ref.refresh(adminDashboardProvider.future),
      children: [
        PageHeader(
          title: tr('System overview'),
          subtitle: tr('Accounts, hiring activity and email delivery across the organisation.'),
          actions: [
            OutlinedButton.icon(onPressed: () => context.go('/admin/reports'), icon: const Icon(Icons.insert_chart_outlined, size: 18), label: Text(tr('Reports'))),
            FilledButton.icon(onPressed: () => context.go('/admin/users'), icon: const Icon(Icons.person_add_alt, size: 18), label: Text(tr('Manage HR accounts'))),
          ],
        ),
        AsyncBody<Map<String, dynamic>>(
          value: ref.watch(adminDashboardProvider),
          onRetry: () => ref.invalidate(adminDashboardProvider),
          builder: (d) {
            final activity = (d['recentActivity'] as List).map((e) => AuditLog(Map<String, dynamic>.from(e))).toList();
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ResponsiveGrid(minItemWidth: 170, children: [
                StatTile(label: tr('Active applications'), value: '${d['activeApplications']}', icon: Icons.people_alt_outlined, emphasis: true),
                StatTile(label: tr('HR accounts'), value: '${d['activeHrUsers']} active', hint: '${d['totalHrUsers']} in total', icon: Icons.badge_outlined, onTap: () => context.go('/admin/users')),
                StatTile(label: tr('Candidates'), value: '${d['totalCandidates']}', icon: Icons.person_outline),
                StatTile(label: tr('Open vacancies'), value: '${d['openJobs']}', icon: Icons.work_outline),
                StatTile(label: tr('Requests in review'), value: '${d['hiringRequestsInReview']}', icon: Icons.assignment_outlined),
                StatTile(label: tr('Hires'), value: '${d['hiresLast90Days']}', hint: tr('Last 90 days'), icon: Icons.how_to_reg_outlined),
              ]),
              const SizedBox(height: 16),
              _pair(
                context,
                SectionCard(title: tr('Applications per month'), child: ColumnChart(points: chartPoints(d['applicationsPerMonth']), valueLabel: tr('applications'))),
                SectionCard(title: tr('Active applications by stage'), child: BarList(points: chartPoints(d['applicationsByStage']), hideZero: true, labelFor: Fmt.enumLabel)),
              ),
              const SizedBox(height: 16),
              _pair(
                context,
                SectionCard(title: tr('Hiring requests by status'), child: BarList(points: chartPoints(d['hiringRequestsByStatus']), hideZero: true, labelFor: Fmt.enumLabel)),
                SectionCard(title: tr('Email delivery'), child: EmailStatusRows(points: chartPoints(d['emailStatus']))),
              ),
              const SizedBox(height: 16),
              SectionCard(
                title: tr('Recent activity'),
                trailing: TextButton(onPressed: () => context.go('/admin/audit'), child: Text(tr('Full audit log'))),
                child: activity.isEmpty
                    ? Text(tr('Nothing recorded yet.'), style: t.bodySmall)
                    : Column(children: [for (final a in activity) _AuditTile(a)]),
              ),
            ]);
          },
        ),
      ],
    );
  }

  Widget _pair(BuildContext context, Widget a, Widget b) => Breakpoints.isWide(context)
      ? IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: a), const SizedBox(width: 16), Expanded(child: b)]))
      : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, const SizedBox(height: 16), b]);
}

/// Email outcomes as labelled status rows (icon + label + count) rather than a chart:
/// status colours always travel with an icon and words.
class EmailStatusRows extends StatelessWidget {
  const EmailStatusRows({super.key, required this.points});
  final List<ChartPoint> points;

  static final _meta = {
    'AcceptedByProvider': (Icons.mark_email_read_outlined, tr('Accepted by the mail server'), AppColors.success),
    'Pending': (Icons.schedule_send_outlined, 'Waiting to send', AppColors.blue),
    'Failed': (Icons.error_outline, tr('Failed'), AppColors.danger),
    'NotConfigured': (Icons.settings_outlined, tr('Not sent: no mail server configured'), AppColors.warning),
  };

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final byLabel = {for (final p in points) p.label: p.value};
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final e in _meta.entries)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            Icon(e.value.$1, color: e.value.$3, size: 20),
            const SizedBox(width: 12),
            Expanded(child: Text(e.value.$2, style: t.bodyMedium)),
            Text((byLabel[e.key] ?? 0).toStringAsFixed(0), style: t.titleSmall),
          ]),
        ),
      const SizedBox(height: 8),
      Text(tr('"Accepted" means the mail server took the message. It does not confirm the message reached the inbox.'), style: t.bodySmall),
    ]);
  }
}

class _AuditTile extends StatelessWidget {
  const _AuditTile(this.a);
  final AuditLog a;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.history, size: 20),
      title: Text(a.action, style: t.labelLarge),
      subtitle: Text([
        a.userEmail ?? tr('System'),
        if (a.entityType != null) '${a.entityType} ${a.entityId ?? ''}'.trim(),
        if (a.details != null) a.details!,
      ].join(', '), maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: Text(Fmt.relative(a.createdAt), style: t.bodySmall),
    );
  }
}

// ---------------------------------------------------------------- HR accounts

typedef HrUserFilter = ({String search, bool? active, int page});

final hrUsersProvider = FutureProvider.autoDispose.family<Paged<HrUser>, HrUserFilter>((ref, f) async => Paged.fromJson(
    await ref.read(apiClientProvider).getMap('/api/admin/hr-users', query: {'search': f.search, 'isActive': f.active, 'page': f.page}), HrUser.new));

class HrUsersScreen extends ConsumerStatefulWidget {
  const HrUsersScreen({super.key});
  @override
  ConsumerState<HrUsersScreen> createState() => _HrUsersScreenState();
}

class _HrUsersScreenState extends ConsumerState<HrUsersScreen> {
  String _search = '';
  bool? _active;
  int _page = 1;

  @override
  Widget build(BuildContext context) {
    final filter = (search: _search, active: _active, page: _page);
    final api = ref.read(apiClientProvider);
    final me = ref.watch(sessionProvider).user!;
    final t = Theme.of(context).textTheme;
    void refresh() => ref.invalidate(hrUsersProvider);

    return PageBody(
      onRefresh: () => ref.refresh(hrUsersProvider(filter).future),
      children: [
        PageHeader(
          title: tr('HR accounts'),
          subtitle: tr('Only administrators create HR accounts. OD, training and final-approval rights are permissions on an HR account.'),
          actions: [
            FilledButton.icon(
              icon: const Icon(Icons.person_add_alt, size: 18),
              label: Text(tr('Add HR account')),
              onPressed: () async {
                if (await HrUserDialog.show(context) == true) refresh();
              },
            ),
          ],
        ),
        Wrap(spacing: 10, runSpacing: 10, children: [
          SizedBox(
            width: 260,
            child: TextField(
              decoration: InputDecoration(prefixIcon: Icon(Icons.search), hintText: tr('Name or email')),
              onSubmitted: (v) => setState(() {
                _search = v.trim();
                _page = 1;
              }),
            ),
          ),
          SegmentedButton<bool?>(
            segments: [
              ButtonSegment(value: null, label: Text(tr('All'))),
              ButtonSegment(value: true, label: Text(tr('Active'))),
              ButtonSegment(value: false, label: Text(tr('Deactivated'))),
            ],
            selected: {_active},
            onSelectionChanged: (s) => setState(() {
              _active = s.first;
              _page = 1;
            }),
          ),
        ]),
        const SizedBox(height: 16),
        AsyncBody<Paged<HrUser>>(
          value: ref.watch(hrUsersProvider(filter)),
          onRetry: () => ref.invalidate(hrUsersProvider(filter)),
          builder: (p) => p.items.isEmpty
              ? EmptyState(icon: Icons.badge_outlined, title: tr('No HR accounts match'))
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Card(
                    child: Column(children: [
                      for (final (i, u) in p.items.indexed) ...[
                        if (i > 0) const Divider(height: 1),
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                          leading: Avatar(u.fullName),
                          title: Text(u.fullName, style: t.titleSmall),
                          subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text([u.email, ?u.position, ?u.departmentName].join(tr(', '))),
                            const SizedBox(height: 4),
                            Wrap(spacing: 6, runSpacing: 4, children: [
                              for (final perm in u.permissions) TagChip(Permissions.label(perm)),
                              if (u.mustChangePassword) TagChip(tr('Must change password'), muted: false),
                              Text(u.lastLoginAt == null ? tr('Never signed in') : tr('Last sign-in {0}', [Fmt.relative(u.lastLoginAt!)]), style: t.bodySmall),
                            ]),
                          ]),
                          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                            StatusChip(u.isActive ? 'Approved' : 'Rejected', label: u.isActive ? 'Active' : tr('Deactivated')),
                            PopupMenuButton<String>(
                              tooltip: tr('Account actions'),
                              onSelected: (v) async {
                                switch (v) {
                                  case 'edit':
                                    if (await HrUserDialog.show(context, user: u) == true) refresh();
                                  case 'toggle':
                                    final ok = u.isActive
                                        ? await confirmAction(context,
                                            title: tr('Deactivate {0}?', [u.fullName]),
                                            message: tr('They are signed out everywhere immediately and cannot sign in until reactivated.'),
                                            confirmLabel: tr('Deactivate'),
                                            destructive: true)
                                        : true;
                                    if (ok && context.mounted) {
                                      if (await runAction(context, () => api.post('/api/admin/hr-users/${u.id}/${u.isActive ? 'deactivate' : 'activate'}'),
                                              success: u.isActive ? tr('Account deactivated') : tr('Account activated')) !=
                                          null) {
                                        refresh();
                                      }
                                    }
                                  case 'reset':
                                    final pw = await _passwordPrompt(context, u.fullName);
                                    if (pw != null && context.mounted) {
                                      await runAction(context, () => api.post('/api/admin/hr-users/${u.id}/reset-password', {'newPassword': pw}),
                                          success: tr('Password reset. {0} must change it at next sign-in.', [u.fullName]));
                                      refresh();
                                    }
                                  case 'delete':
                                    if (await confirmAction(context,
                                            title: tr('Delete {0}?', [u.fullName]),
                                            message: tr('The account is removed and its sessions end. Records they created keep their name for the audit trail.'),
                                            confirmLabel: tr('Delete account'),
                                            destructive: true) &&
                                        context.mounted) {
                                      if (await runAction(context, () => api.delete('/api/admin/hr-users/${u.id}'), success: tr('Account deleted')) != null) refresh();
                                    }
                                }
                              },
                              itemBuilder: (_) => [
                                PopupMenuItem(value: 'edit', child: Text(tr('Edit details and permissions'))),
                                PopupMenuItem(value: 'toggle', enabled: u.id != me.id, child: Text(u.isActive ? tr('Deactivate') : tr('Activate'))),
                                PopupMenuItem(value: 'reset', child: Text(tr('Set a temporary password'))),
                                PopupMenuItem(value: 'delete', enabled: u.id != me.id, child: Text(tr('Delete'))),
                              ],
                            ),
                          ]),
                        ),
                      ],
                    ]),
                  ),
                  Pager(page: p.page, totalPages: p.totalPages, total: p.totalCount, onPage: (v) => setState(() => _page = v)),
                ]),
        ),
      ],
    );
  }
}

Future<String?> _passwordPrompt(BuildContext context, String name) {
  final key = GlobalKey<FormState>();
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(tr('Temporary password for {0}', [name])),
      content: SizedBox(
        width: 420,
        child: Form(
          key: key,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(controller: c, obscureText: true, decoration: InputDecoration(labelText: tr('Temporary password')), validator: passwordValidator),
            const Gap(),
            Text(tr('Share it with them privately. They must choose a new one when they sign in, and their current sessions end now.'),
                style: Theme.of(d).textTheme.bodySmall),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: Text(tr('Cancel'))),
        FilledButton(
          onPressed: () {
            if (key.currentState!.validate()) Navigator.pop(d, c.text);
          },
          child: Text(tr('Set password')),
        ),
      ],
    ),
  );
}

class HrUserDialog extends ConsumerStatefulWidget {
  const HrUserDialog({super.key, this.user});
  final HrUser? user;
  static Future<bool?> show(BuildContext context, {HrUser? user}) => showDialog<bool>(context: context, builder: (_) => HrUserDialog(user: user));
  @override
  ConsumerState<HrUserDialog> createState() => _HrUserDialogState();
}

class _HrUserDialogState extends ConsumerState<HrUserDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.user?.fullName);
  late final _email = TextEditingController(text: widget.user?.email);
  late final _phone = TextEditingController(text: widget.user?.phone);
  late final _position = TextEditingController(text: widget.user?.position);
  final _password = TextEditingController();
  late int? _dept = widget.user?.departmentId;
  late final Set<String> _perms = {...?widget.user?.permissions};
  ApiException? _error;

  bool get _isNew => widget.user == null;

  @override
  void dispose() {
    for (final c in [_name, _email, _phone, _position, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final depts = ref.watch(departmentsProvider).value ?? const <Department>[];
    final t = Theme.of(context).textTheme;
    return AlertDialog(
      title: Text(_isNew ? tr('Add HR account') : tr('Edit {0}', [widget.user!.fullName])),
      content: SizedBox(
        width: 520,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextFormField(controller: _name, decoration: InputDecoration(labelText: tr('Full name')), validator: (v) => requiredValidator(v) ?? _error?.fieldError('fullName')),
              const Gap(),
              TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(labelText: tr('Work email')),
                  validator: (v) => emailValidator(v) ?? _error?.fieldError('email')),
              if (_isNew) ...[
                const Gap(),
                TextFormField(
                  controller: _password,
                  obscureText: true,
                  decoration: InputDecoration(labelText: tr('Temporary password'), helperText: tr('They must change it at first sign-in.')),
                  validator: (v) => passwordValidator(v) ?? _error?.fieldError('password'),
                ),
              ],
              const Gap(),
              FieldRow([
                TextFormField(controller: _phone, decoration: InputDecoration(labelText: tr('Phone (optional)'))),
                TextFormField(controller: _position, decoration: InputDecoration(labelText: tr('Position (optional)'))),
              ]),
              const Gap(),
              DropdownButtonFormField<int?>(
                initialValue: _dept,
                isExpanded: true,
                decoration: InputDecoration(labelText: tr('Department (optional)')),
                items: [
                  DropdownMenuItem<int?>(value: null, child: Text(tr('None'))),
                  for (final d in depts) DropdownMenuItem<int?>(value: d.id, child: Text(d.name)),
                ],
                onChanged: (v) => setState(() => _dept = v),
              ),
              const Gap(18),
              Text(tr('Approval permissions'), style: t.titleSmall),
              Text(tr('Who may review hiring requests at each stage.'), style: t.bodySmall),
              for (final p in Permissions.all)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: _perms.contains(p),
                  title: Text(Permissions.label(p)),
                  onChanged: (v) => setState(() => v == true ? _perms.add(p) : _perms.remove(p)),
                ),
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Cancel'))),
        BusyButton(
          label: _isNew ? tr('Create account') : tr('Save changes'),
          onPressed: () async {
            setState(() => _error = null);
            if (!_form.currentState!.validate()) return;
            final api = ref.read(apiClientProvider);
            final body = {
              'fullName': _name.text.trim(),
              'email': _email.text.trim(),
              if (_isNew) 'password': _password.text,
              'phone': emptyToNull(_phone.text),
              'position': emptyToNull(_position.text),
              'departmentId': _dept,
              'permissions': _perms.toList(),
            };
            try {
              if (_isNew) {
                await api.post('/api/admin/hr-users', body);
              } else {
                await api.put('/api/admin/hr-users/${widget.user!.id}', body);
              }
              if (!context.mounted) return;
              showToast(context, _isNew ? tr('HR account created') : tr('Account updated'));
              Navigator.pop(context, true);
            } on ApiException catch (e) {
              setState(() => _error = e);
              _form.currentState!.validate();
              if (context.mounted) showToast(context, e.message, error: true);
            }
          },
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- departments

final allDepartmentsProvider = FutureProvider.autoDispose<List<Department>>(
    (ref) async => (await ref.read(apiClientProvider).getList('/api/departments', query: {'includeInactive': true})).map(Department.new).toList());

class DepartmentsScreen extends ConsumerWidget {
  const DepartmentsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.read(apiClientProvider);
    void refresh() {
      ref.invalidate(allDepartmentsProvider);
      ref.invalidate(departmentsProvider);
    }

    Future<void> edit([Department? d]) async {
      final name = TextEditingController(text: d?.name);
      final desc = TextEditingController(text: d?.description);
      var active = d?.isActive ?? true;
      final body = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (c) => StatefulBuilder(
          builder: (c, set) => AlertDialog(
            title: Text(d == null ? tr('New department') : tr('Edit department')),
            content: SizedBox(
              width: 420,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(controller: name, decoration: InputDecoration(labelText: tr('Name'))),
                const Gap(),
                TextField(controller: desc, maxLines: 2, decoration: InputDecoration(labelText: tr('Description (optional)'))),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: active,
                  title: Text(tr('Active')),
                  subtitle: Text(tr('Inactive departments cannot be chosen for new requests.')),
                  onChanged: (v) => set(() => active = v),
                ),
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Cancel'))),
              FilledButton(
                onPressed: () {
                  if (name.text.trim().length >= 2) Navigator.pop(c, {'name': name.text.trim(), 'description': emptyToNull(desc.text), 'isActive': active});
                },
                child: Text(tr('Save')),
              ),
            ],
          ),
        ),
      );
      if (body == null || !context.mounted) return;
      final r = await runAction(context, () => d == null ? api.post('/api/departments', body) : api.put('/api/departments/${d.id}', body), success: tr('Department saved'));
      if (r != null) refresh();
    }

    return PageBody(maxWidth: 900, onRefresh: () => ref.refresh(allDepartmentsProvider.future), children: [
      PageHeader(
        title: tr('Departments'),
        actions: [FilledButton.icon(onPressed: () => edit(), icon: const Icon(Icons.add, size: 18), label: Text(tr('New department')))],
      ),
      AsyncBody<List<Department>>(
        value: ref.watch(allDepartmentsProvider),
        onRetry: () => ref.invalidate(allDepartmentsProvider),
        builder: (list) => list.isEmpty
            ? EmptyState(icon: Icons.apartment_outlined, title: tr('No departments yet'))
            : Card(
                child: Column(children: [
                  for (final (i, d) in list.indexed) ...[
                    if (i > 0) const Divider(height: 1),
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
                      title: Text(d.name),
                      subtitle: d.description == null ? null : Text(d.description!),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        if (!d.isActive) StatusChip('Unpublished', label: tr('Inactive')),
                        IconButton(tooltip: tr('Edit'), onPressed: () => edit(d), icon: const Icon(Icons.edit_outlined)),
                        IconButton(
                          tooltip: tr('Delete'),
                          onPressed: () async {
                            if (await confirmAction(context,
                                    title: tr('Delete {0}?', [d.name]),
                                    message: tr('Departments that are still used by requests, vacancies or accounts cannot be deleted; deactivate them instead.'),
                                    confirmLabel: tr('Delete'),
                                    destructive: true) &&
                                context.mounted) {
                              if (await runAction(context, () => api.delete('/api/departments/${d.id}'), success: tr('Department deleted')) != null) refresh();
                            }
                          },
                          icon: const Icon(Icons.delete_outline),
                        ),
                      ]),
                    ),
                  ],
                ]),
              ),
      ),
    ]);
  }
}

// ---------------------------------------------------------------- settings

final approvalStagesProvider = FutureProvider.autoDispose<List<ApprovalStage>>(
    (ref) async => (await ref.read(apiClientProvider).getList('/api/admin/approval-stages')).map(ApprovalStage.new).toList());
final screeningWeightsProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) => ref.read(apiClientProvider).getMap('/api/admin/screening-weights'));

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => PageBody(maxWidth: 900, children: [
        PageHeader(title: tr('Settings'), subtitle: tr('Changes apply to new reviews and new screenings. Past results are not recalculated.')),
        AsyncBody<List<ApprovalStage>>(
          value: ref.watch(approvalStagesProvider),
          onRetry: () => ref.invalidate(approvalStagesProvider),
          builder: (s) => _StagesCard(stages: s),
        ),
        const SizedBox(height: 16),
        AsyncBody<Map<String, dynamic>>(
          value: ref.watch(screeningWeightsProvider),
          onRetry: () => ref.invalidate(screeningWeightsProvider),
          builder: (w) => _WeightsCard(weights: w),
        ),
      ]);
}

class _StagesCard extends ConsumerStatefulWidget {
  const _StagesCard({required this.stages});
  final List<ApprovalStage> stages;
  @override
  ConsumerState<_StagesCard> createState() => _StagesCardState();
}

class _StagesCardState extends ConsumerState<_StagesCard> {
  late final List<Map<String, dynamic>> _rows = [
    for (final s in [...widget.stages]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)))
      {'id': s.id, 'name': s.name, 'isActive': s.isActive, 'permission': s.requiredPermission, 'code': s.code},
  ];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SectionCard(
      title: tr('Hiring request approval path'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('Drag to reorder. A turned-off stage is skipped for requests that reach it after the change.'), style: t.bodySmall),
        const SizedBox(height: 8),
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          onReorderItem: (o, n) => setState(() {
            final r = _rows.removeAt(o);
            _rows.insert(n, r);
          }),
          children: [
            for (final r in _rows)
              SwitchListTile(
                key: ValueKey(r['id']),
                contentPadding: const EdgeInsets.only(right: 32),
                value: r['isActive'] as bool,
                title: Text(r['name'] as String),
                subtitle: Text('Reviewers need ${Permissions.label(r['permission'] as String).toLowerCase()} permission'),
                onChanged: (v) => setState(() => r['isActive'] = v),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: BusyButton(
            label: tr('Save approval path'),
            onPressed: () async {
              if (!_rows.any((r) => r['isActive'] == true)) {
                showToast(context, tr('Keep at least one stage on.'), error: true);
                return;
              }
              final r = await runAction(
                context,
                () => ref.read(apiClientProvider).put('/api/admin/approval-stages', {
                  'stages': [
                    for (final (i, r) in _rows.indexed) {'id': r['id'], 'sortOrder': i + 1, 'isActive': r['isActive'], 'name': r['name']},
                  ],
                }),
                success: tr('Approval path saved'),
              );
              if (r != null) ref.invalidate(approvalStagesProvider);
            },
          ),
        ),
      ]),
    );
  }
}

class _WeightsCard extends ConsumerStatefulWidget {
  const _WeightsCard({required this.weights});
  final Map<String, dynamic> weights;
  @override
  ConsumerState<_WeightsCard> createState() => _WeightsCardState();
}

class _WeightsCardState extends ConsumerState<_WeightsCard> {
  static final _labels = {'skills': tr('Skills'), 'experience': tr('Experience'), 'education': tr('Education'), 'certifications': tr('Certifications')};
  late final Map<String, int> _w = {for (final k in _labels.keys) k: (widget.weights[k] as num?)?.toInt() ?? 0};

  int get _total => _w.values.fold(0, (a, b) => a + b);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final ok = _total == 100;
    return SectionCard(
      title: tr('Screening weights'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('How much each criterion counts in the advisory score. The weights must add up to 100.'), style: t.bodySmall),
        const SizedBox(height: 8),
        for (final k in _labels.keys)
          Row(children: [
            SizedBox(width: 130, child: Text(tr(_labels[k]!))),
            Expanded(
              child: Slider(
                value: _w[k]!.toDouble(),
                max: 100,
                divisions: 20,
                label: tr('{0}', [_w[k]]),
                onChanged: (v) => setState(() => _w[k] = v.round()),
              ),
            ),
            SizedBox(width: 44, child: Text(tr('{0}', [_w[k]]), textAlign: TextAlign.right, style: t.titleSmall)),
          ]),
        const SizedBox(height: 8),
        Row(children: [
          Icon(ok ? Icons.check_circle : Icons.info_outline, size: 18, color: ok ? AppColors.success : AppColors.warning),
          const SizedBox(width: 8),
          Expanded(child: Text(ok ? tr('Total is 100.') : tr('Total is {0}. Adjust to 100 to save.', [_total]), style: t.bodySmall)),
          BusyButton(
            label: tr('Save weights'),
            onPressed: !ok
                ? null
                : () async {
                    final r = await runAction(context, () => ref.read(apiClientProvider).put('/api/admin/screening-weights', _w), success: tr('Weights saved'));
                    if (r != null) ref.invalidate(screeningWeightsProvider);
                  },
          ),
        ]),
      ]),
    );
  }
}

// ---------------------------------------------------------------- audit log

typedef AuditFilter = ({String action, DateTime? from, DateTime? to, int page});

final auditLogsProvider = FutureProvider.autoDispose.family<Paged<AuditLog>, AuditFilter>((ref, f) async => Paged.fromJson(
    await ref.read(apiClientProvider).getMap('/api/admin/audit-logs', query: {
      'action': f.action,
      'from': f.from?.toUtc().toIso8601String(),
      'to': f.to?.add(const Duration(days: 1)).toUtc().toIso8601String(),
      'page': f.page,
      'pageSize': 50,
    }),
    AuditLog.new));

class AuditLogScreen extends ConsumerStatefulWidget {
  const AuditLogScreen({super.key});
  @override
  ConsumerState<AuditLogScreen> createState() => _AuditLogScreenState();
}

class _AuditLogScreenState extends ConsumerState<AuditLogScreen> {
  String _action = '';
  DateTime? _from;
  DateTime? _to;
  int _page = 1;

  @override
  Widget build(BuildContext context) {
    final filter = (action: _action, from: _from, to: _to, page: _page);
    final t = Theme.of(context).textTheme;
    return PageBody(maxWidth: 1300, children: [
      PageHeader(title: tr('Audit log'), subtitle: tr('Security and data changes, newest first. Entries cannot be edited or deleted from the app.')),
      Wrap(spacing: 10, runSpacing: 10, children: [
        SizedBox(
          width: 240,
          child: TextField(
            decoration: InputDecoration(prefixIcon: Icon(Icons.search), hintText: tr('Action, e.g. auth.login')),
            onSubmitted: (v) => setState(() {
              _action = v.trim();
              _page = 1;
            }),
          ),
        ),
        SizedBox(width: 180, child: DateField(label: tr('From'), value: _from, onChanged: (d) => setState(() => _from = d))),
        SizedBox(width: 180, child: DateField(label: tr('To'), value: _to, onChanged: (d) => setState(() => _to = d))),
      ]),
      const SizedBox(height: 16),
      AsyncBody<Paged<AuditLog>>(
        value: ref.watch(auditLogsProvider(filter)),
        onRetry: () => ref.invalidate(auditLogsProvider(filter)),
        builder: (p) => p.items.isEmpty
            ? EmptyState(icon: Icons.history, title: tr('No entries match'))
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Card(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      headingTextStyle: t.labelLarge,
                      dataTextStyle: t.bodySmall?.copyWith(color: t.bodyMedium?.color),
                      columns: [
                        DataColumn(label: Text(tr('When'))),
                        DataColumn(label: Text(tr('User'))),
                        DataColumn(label: Text(tr('Action'))),
                        DataColumn(label: Text(tr('Record'))),
                        DataColumn(label: Text(tr('Details'))),
                        DataColumn(label: Text(tr('IP address'))),
                      ],
                      rows: [
                        for (final a in p.items)
                          DataRow(cells: [
                            DataCell(Text(Fmt.dateTime(a.createdAt.toLocal()))),
                            DataCell(Text(a.userEmail ?? tr('System'))),
                            DataCell(Text(a.action)),
                            DataCell(Text('${a.entityType ?? ''} ${a.entityId ?? ''}'.trim())),
                            DataCell(ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 320),
                              child: Tooltip(message: a.details ?? '', child: Text(a.details ?? '', overflow: TextOverflow.ellipsis)),
                            )),
                            DataCell(Text(a.ipAddress ?? '')),
                          ]),
                      ],
                    ),
                  ),
                ),
                Pager(page: p.page, totalPages: p.totalPages, total: p.totalCount, onPage: (v) => setState(() => _page = v)),
              ]),
      ),
    ]);
  }
}
