import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_exception.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/forms.dart';
import '../../models/models.dart';
import '../auth/auth_screens.dart' show requiredValidator;
import '../public/job_board_screens.dart' show departmentsProvider;

typedef HiringRequestFilter = ({String? status, bool awaiting, bool mine, String search, int page});

final hiringRequestsProvider = FutureProvider.autoDispose.family<Paged<HiringRequestItem>, HiringRequestFilter>((ref, f) async =>
    Paged.fromJson(
        await ref.read(apiClientProvider).getMap('/api/hiring-requests', query: {
          'status': f.status,
          'awaitingMyReview': f.awaiting,
          'mine': f.mine,
          'search': f.search,
          'page': f.page,
        }),
        HiringRequestItem.new));

final hiringRequestProvider = FutureProvider.autoDispose.family<HiringRequest, int>(
    (ref, id) async => HiringRequest(await ref.read(apiClientProvider).getMap('/api/hiring-requests/$id')));

// ---------------------------------------------------------------- list

class HiringRequestsScreen extends ConsumerStatefulWidget {
  const HiringRequestsScreen({super.key});
  @override
  ConsumerState<HiringRequestsScreen> createState() => _HiringRequestsScreenState();
}

class _HiringRequestsScreenState extends ConsumerState<HiringRequestsScreen> {
  String? _status;
  bool _awaiting = false;
  bool _mine = false;
  String _search = '';
  int _page = 1;
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_init) {
      _init = true;
      final q = GoRouterState.of(context).uri.queryParameters;
      _awaiting = q['awaiting'] == '1';
      if (Enums.hiringRequestStatus.contains(q['status'])) _status = q['status'];
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider).user!;
    final filter = (status: _status, awaiting: _awaiting, mine: _mine, search: _search, page: _page);
    final data = ref.watch(hiringRequestsProvider(filter));
    final canReviewAny = Permissions.all.any(user.has);
    return PageBody(
      onRefresh: () => ref.refresh(hiringRequestsProvider(filter).future),
      children: [
        PageHeader(
          title: 'Hiring requests',
          subtitle: 'Each request passes OD review, training review and final approval before a vacancy can be opened.',
          actions: [
            if (user.isHr)
              FilledButton.icon(
                  onPressed: () => context.go('/hr/hiring-requests/new'), icon: const Icon(Icons.add, size: 18), label: const Text('New hiring request')),
          ],
        ),
        Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(
            width: 260,
            child: TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search by title'),
              onSubmitted: (v) => setState(() {
                _search = v.trim();
                _page = 1;
              }),
            ),
          ),
          SizedBox(
            width: 200,
            child: EnumDropdown(
                label: 'Status',
                values: Enums.hiringRequestStatus,
                value: _status,
                allowEmpty: true,
                emptyLabel: 'All statuses',
                onChanged: (v) => setState(() {
                      _status = v;
                      _page = 1;
                    })),
          ),
          if (canReviewAny)
            FilterChip(
                label: const Text('Waiting for my review'),
                selected: _awaiting,
                onSelected: (v) => setState(() {
                      _awaiting = v;
                      _page = 1;
                    })),
          if (user.isHr)
            FilterChip(
                label: const Text('Created by me'),
                selected: _mine,
                onSelected: (v) => setState(() {
                      _mine = v;
                      _page = 1;
                    })),
        ]),
        const SizedBox(height: 16),
        AsyncBody<Paged<HiringRequestItem>>(
          value: data,
          onRetry: () => ref.invalidate(hiringRequestsProvider(filter)),
          builder: (p) => p.items.isEmpty
              ? EmptyState(
                  icon: Icons.assignment_outlined,
                  title: _awaiting ? 'Nothing is waiting for your review' : 'No hiring requests found',
                  message: user.isHr && !_awaiting ? 'Start one to ask for approval to hire.' : null,
                )
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Card(
                    child: Column(children: [
                      for (final (i, r) in p.items.indexed) ...[
                        if (i > 0) const Divider(height: 1),
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                          title: Text(r.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text(
                              '${r.departmentName}, ${r.headcount} ${r.headcount == 1 ? 'position' : 'positions'}, ${Fmt.enumLabel(r.priority).toLowerCase()} priority\n'
                              'Raised by ${r.createdByName} ${Fmt.relative(r.createdAt)}'),
                          isThreeLine: true,
                          trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                            StatusChip(r.status),
                            if (r.currentStageName != null && r.status == 'InReview') ...[
                              const SizedBox(height: 4),
                              Text('At ${r.currentStageName}', style: Theme.of(context).textTheme.bodySmall),
                            ],
                            if (r.canReview) ...[
                              const SizedBox(height: 4),
                              Text('Your review', style: Theme.of(context).textTheme.labelMedium?.copyWith(color: AppColors.blue)),
                            ],
                          ]),
                          onTap: () => context.go('/hr/hiring-requests/${r.id}'),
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

// ---------------------------------------------------------------- form

class HiringRequestFormScreen extends ConsumerStatefulWidget {
  const HiringRequestFormScreen({super.key, this.id});
  final int? id;
  @override
  ConsumerState<HiringRequestFormScreen> createState() => _HiringRequestFormScreenState();
}

class _HiringRequestFormScreenState extends ConsumerState<HiringRequestFormScreen> {
  final _form = GlobalKey<FormState>();
  final _c = <String, TextEditingController>{
    for (final k in ['title', 'location', 'description', 'responsibilities', 'qualifications', 'reason', 'headcount', 'minExperienceYears', 'salaryMin', 'salaryMax', 'currency'])
      k: TextEditingController(),
  };
  int? _departmentId;
  String _employmentType = 'FullTime';
  String _workMode = 'OnSite';
  String _education = 'Bachelor';
  String _priority = 'Medium';
  DateTime? _expected;
  List<Map<String, dynamic>> _skills = [];
  bool _loaded = false;
  ApiException? _error;

  @override
  void initState() {
    super.initState();
    _c['headcount']!.text = '1';
    _c['minExperienceYears']!.text = '0';
    if (widget.id == null) {
      _loaded = true;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final r = HiringRequest(await ref.read(apiClientProvider).getMap('/api/hiring-requests/${widget.id}'));
      _c['title']!.text = r.title;
      _c['location']!.text = r.location;
      _c['description']!.text = r.description;
      _c['responsibilities']!.text = r.responsibilities ?? '';
      _c['qualifications']!.text = r.qualifications ?? '';
      _c['reason']!.text = r.reason;
      _c['headcount']!.text = '${r.headcount}';
      _c['minExperienceYears']!.text = '${r.minExperienceYears}';
      _c['salaryMin']!.text = r.salaryMin?.toStringAsFixed(0) ?? '';
      _c['salaryMax']!.text = r.salaryMax?.toStringAsFixed(0) ?? '';
      _c['currency']!.text = r.currency ?? '';
      setState(() {
        _departmentId = r.departmentId;
        _employmentType = r.employmentType;
        _workMode = r.workMode;
        _education = r.educationLevel;
        _priority = r.priority;
        _expected = r.expectedHireDate;
        _skills = [for (final s in r.skills) {'name': s.name, 'isRequired': s.isRequired}];
        _loaded = true;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e is ApiException ? e : null);
      if (mounted) showToast(context, errorMessage(e), error: true);
    }
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> _body() => {
        'title': _c['title']!.text.trim(),
        'departmentId': _departmentId,
        'headcount': int.parse(_c['headcount']!.text.trim()),
        'employmentType': _employmentType,
        'workMode': _workMode,
        'location': _c['location']!.text.trim(),
        'description': _c['description']!.text.trim(),
        'responsibilities': emptyToNull(_c['responsibilities']!.text),
        'qualifications': emptyToNull(_c['qualifications']!.text),
        'minExperienceYears': int.parse(_c['minExperienceYears']!.text.trim()),
        'educationLevel': _education,
        'salaryMin': parseMoney(_c['salaryMin']!.text),
        'salaryMax': parseMoney(_c['salaryMax']!.text),
        'currency': emptyToNull(_c['currency']!.text.toUpperCase()),
        'priority': _priority,
        'reason': _c['reason']!.text.trim(),
        'expectedHireDate': isoDay(_expected),
        'skills': _skills,
      };

  Future<void> _save({required bool submit}) async {
    setState(() => _error = null);
    if (!_form.currentState!.validate()) return;
    final api = ref.read(apiClientProvider);
    try {
      final saved = widget.id == null
          ? await api.postMap('/api/hiring-requests', _body())
          : await api.putMap('/api/hiring-requests/${widget.id}', _body());
      final id = (saved['id'] as num).toInt();
      if (submit) await api.post('/api/hiring-requests/$id/submit');
      ref.invalidate(hiringRequestsProvider);
      ref.invalidate(hiringRequestProvider(id));
      if (!mounted) return;
      showToast(context, submit ? 'Submitted for OD review' : 'Draft saved');
      context.go('/hr/hiring-requests/$id');
    } on ApiException catch (e) {
      setState(() => _error = e);
      _form.currentState!.validate();
      if (mounted) showToast(context, e.message, error: true);
    }
  }

  Widget _text(String key, String label, {int maxLines = 1, bool required = false, String? hint, String? Function(String?)? validator, TextInputType? type}) =>
      TextFormField(
        controller: _c[key],
        maxLines: maxLines,
        minLines: maxLines > 1 ? 3 : 1,
        keyboardType: type,
        decoration: InputDecoration(labelText: label, hintText: hint, alignLabelWithHint: maxLines > 1),
        validator: (v) => (required ? requiredValidator(v) : null) ?? validator?.call(v) ?? _error?.fieldError(key),
      );

  @override
  Widget build(BuildContext context) {
    final depts = ref.watch(departmentsProvider).value ?? const <Department>[];
    if (!_loaded) return const LoadingState();
    return PageBody(maxWidth: 880, children: [
      PageHeader(
        title: widget.id == null ? 'New hiring request' : 'Edit hiring request',
        subtitle: 'Describe the role and why it is needed. Reviewers see exactly what you write here.',
      ),
      Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionCard(
            title: 'The role',
            child: Column(children: [
              _text('title', 'Job title', required: true),
              const Gap(),
              FieldRow([
                DropdownButtonFormField<int>(
                  initialValue: _departmentId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Department'),
                  items: [for (final d in depts.where((d) => d.isActive || d.id == _departmentId)) DropdownMenuItem(value: d.id, child: Text(d.name))],
                  validator: (v) => v == null ? 'Choose a department' : null,
                  onChanged: (v) => setState(() => _departmentId = v),
                ),
                _text('headcount', 'Positions to fill', type: TextInputType.number, validator: (v) => positiveInt(v, min: 1, max: 500)),
              ]),
              const Gap(),
              FieldRow([
                EnumDropdown(label: 'Employment type', values: Enums.employmentType, value: _employmentType, onChanged: (v) => setState(() => _employmentType = v!)),
                EnumDropdown(label: 'Work mode', values: Enums.workMode, value: _workMode, onChanged: (v) => setState(() => _workMode = v!)),
              ]),
              const Gap(),
              _text('location', 'Location', required: true, hint: 'City, or "Remote"'),
              const Gap(),
              _text('description', 'Description', maxLines: 6, required: true),
              const Gap(),
              _text('responsibilities', 'Responsibilities', maxLines: 4),
              const Gap(),
              _text('qualifications', 'Qualifications', maxLines: 4),
            ]),
          ),
          const SizedBox(height: 16),
          SectionCard(
            title: 'Requirements',
            child: Column(children: [
              FieldRow([
                _text('minExperienceYears', 'Minimum years of experience', type: TextInputType.number, validator: (v) => positiveInt(v, max: 50)),
                EnumDropdown(label: 'Minimum education', values: Enums.educationLevel, value: _education, onChanged: (v) => setState(() => _education = v!)),
              ]),
              const Gap(18),
              SkillsEditor(skills: _skills, onChanged: (v) => setState(() => _skills = v)),
            ]),
          ),
          const SizedBox(height: 16),
          SectionCard(
            title: 'Budget and timing',
            child: Column(children: [
              FieldRow([
                _text('salaryMin', 'Salary from', type: TextInputType.number, validator: optionalMoney),
                _text('salaryMax', 'Salary to', type: TextInputType.number, validator: (v) {
                  final e = optionalMoney(v);
                  if (e != null) return e;
                  final lo = parseMoney(_c['salaryMin']!.text), hi = parseMoney(v ?? '');
                  return lo != null && hi != null && hi < lo ? 'Must be at least the starting salary' : null;
                }),
                _text('currency', 'Currency', hint: 'USD', validator: (v) => (v ?? '').trim().isEmpty || v!.trim().length == 3 ? null : 'Use a 3-letter code'),
              ]),
              const Gap(),
              FieldRow([
                EnumDropdown(label: 'Priority', values: Enums.priority, value: _priority, onChanged: (v) => setState(() => _priority = v!)),
                DateField(label: 'Expected hire date', value: _expected, firstDate: DateTime.now(), onChanged: (d) => setState(() => _expected = d)),
              ]),
              const Gap(),
              _text('reason', 'Business reason', maxLines: 3, required: true, hint: 'Why is this hire needed now?'),
            ]),
          ),
          const SizedBox(height: 20),
          Wrap(alignment: WrapAlignment.end, spacing: 10, runSpacing: 10, children: [
            TextButton(onPressed: () => context.pop(), child: const Text('Cancel')),
            BusyButton(label: 'Save draft', outlined: true, onPressed: () => _save(submit: false)),
            BusyButton(label: 'Save and submit for review', icon: Icons.send_outlined, onPressed: () => _save(submit: true)),
          ]),
        ]),
      ),
    ]);
  }
}

// ---------------------------------------------------------------- detail

class HiringRequestDetailScreen extends ConsumerWidget {
  const HiringRequestDetailScreen({super.key, required this.id});
  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(hiringRequestProvider(id));
    return AsyncBody<HiringRequest>(
      value: data,
      onRetry: () => ref.invalidate(hiringRequestProvider(id)),
      builder: (r) => _Detail(r: r),
    );
  }
}

class _Detail extends ConsumerWidget {
  const _Detail({required this.r});
  final HiringRequest r;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.read(apiClientProvider);
    final user = ref.watch(sessionProvider).user!;
    void refresh() {
      ref.invalidate(hiringRequestProvider(r.id));
      ref.invalidate(hiringRequestsProvider);
    }

    final main = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionCard(
        title: 'Role',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          InfoRow('Department', r.departmentName),
          InfoRow('Positions', '${r.headcount}${r.status == 'Approved' ? ' (${r.remainingHeadcount} not yet assigned to a vacancy)' : ''}'),
          InfoRow('Employment', '${Fmt.enumLabel(r.employmentType)}, ${Fmt.enumLabel(r.workMode).toLowerCase()}'),
          InfoRow('Location', r.location),
          InfoRow('Experience', '${r.minExperienceYears}+ years'),
          InfoRow('Education', Fmt.enumLabel(r.educationLevel)),
          InfoRow('Salary', Fmt.salary(r.salaryMin, r.salaryMax, r.currency)),
          InfoRow('Priority', Fmt.enumLabel(r.priority)),
          InfoRow('Expected hire', Fmt.date(r.expectedHireDate)),
          const SizedBox(height: 12),
          Text('Description', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 6),
          Text(r.description),
          if (r.responsibilities != null) ...[
            const SizedBox(height: 12),
            Text('Responsibilities', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 6),
            Text(r.responsibilities!),
          ],
          if (r.qualifications != null) ...[
            const SizedBox(height: 12),
            Text('Qualifications', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 6),
            Text(r.qualifications!),
          ],
          const SizedBox(height: 12),
          Text('Business reason', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 6),
          Text(r.reason),
          if (r.skills.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Skills', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final s in r.skills) TagChip(s.isRequired ? s.name : '${s.name} (nice to have)', highlighted: s.isRequired),
            ]),
          ],
        ]),
      ),
      if (r.trainingRequirements.isNotEmpty) ...[
        const SizedBox(height: 16),
        SectionCard(
          title: 'Training requirements',
          child: Column(children: [
            for (final t in r.trainingRequirements)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(t.type == 'Certification' ? Icons.workspace_premium_outlined : Icons.school_outlined),
                title: Text(t.title),
                subtitle: Text([
                  Fmt.enumLabel(t.type),
                  if (t.durationHours != null) '${t.durationHours} hours',
                  t.isMandatory ? 'mandatory' : 'optional',
                  if (t.description != null) '\n${t.description}',
                ].join(', ').replaceAll(', \n', '\n')),
              ),
          ]),
        ),
      ],
      if (r.jobs.isNotEmpty) ...[
        const SizedBox(height: 16),
        SectionCard(
          title: 'Vacancies opened from this request',
          child: Column(children: [
            for (final j in r.jobs)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(j.title),
                subtitle: Text('${j.openings} ${j.openings == 1 ? 'opening' : 'openings'}, ${j.applicationCount} applications'),
                trailing: StatusChip(j.status),
                onTap: () => context.go('/hr/jobs/${j.id}'),
              ),
          ]),
        ),
      ],
    ]);

    final side = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionCard(title: 'Approval path', child: ApprovalTrack(request: r)),
      if (r.canReview) ...[
        const SizedBox(height: 16),
        SectionCard(
          title: 'Your review',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('This request is waiting at ${r.currentStageName}. Your decision is recorded with your name.',
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
            FilledButton.icon(
              icon: const Icon(Icons.rate_review_outlined, size: 18),
              label: const Text('Review request'),
              onPressed: () async {
                final ok = await ReviewDialog.show(context, ref, r);
                if (ok == true) refresh();
              },
            ),
          ]),
        ),
      ],
    ]);

    return PageBody(
      onRefresh: () async => refresh(),
      children: [
        PageHeader(
          title: r.title,
          subtitle: 'Raised by ${r.createdByName} on ${Fmt.date(r.createdAt)}',
          actions: [
            StatusChip(r.status),
            if (r.canEdit)
              OutlinedButton.icon(onPressed: () => context.go('/hr/hiring-requests/${r.id}/edit'), icon: const Icon(Icons.edit_outlined, size: 18), label: const Text('Edit')),
            if (r.canSubmit)
              BusyButton(
                label: r.status == 'ChangesRequested' ? 'Resubmit for review' : 'Submit for review',
                icon: Icons.send_outlined,
                onPressed: () async {
                  if (await runAction(context, () => api.post('/api/hiring-requests/${r.id}/submit'), success: 'Submitted for review') != null) refresh();
                },
              ),
            if (r.canCreateJob)
              FilledButton.icon(
                onPressed: () => context.go('/hr/jobs/new?requestId=${r.id}'),
                icon: const Icon(Icons.work_outline, size: 18),
                label: const Text('Create vacancy'),
              ),
            if (r.canCancel)
              TextButton(
                onPressed: () async {
                  final ok = await confirmAction(context,
                      title: 'Cancel this request?',
                      message: 'The request stops where it is and cannot be reopened. Approvals already given stay in the history.',
                      confirmLabel: 'Cancel request',
                      destructive: true);
                  if (ok && context.mounted) {
                    if (await runAction(context, () => api.post('/api/hiring-requests/${r.id}/cancel'), success: 'Request cancelled') != null) refresh();
                  }
                },
                child: const Text('Cancel request'),
              ),
          ],
        ),
        if (!user.isHr && !user.isAdmin) const SizedBox.shrink(),
        Breakpoints.isWide(context)
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 3, child: main),
                const SizedBox(width: 16),
                Expanded(flex: 2, child: side),
              ])
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [side, const SizedBox(height: 16), main]),
      ],
    );
  }
}

/// Vertical approval track: each configured stage, joined by the brand connector,
/// with the latest decision and comments under it.
class ApprovalTrack extends StatelessWidget {
  const ApprovalTrack({super.key, required this.request});
  final HiringRequest request;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final stages = [...request.stages]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final submitted = request.submittedAt != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, s) in stages.indexed) ...[
        if (i > 0)
          Padding(
            padding: const EdgeInsets.only(left: 10, top: 2, bottom: 2),
            child: Align(alignment: Alignment.centerLeft, child: Container(width: 2, height: 16, color: Theme.of(context).colorScheme.outline)),
          ),
        Builder(builder: (_) {
          final history = request.approvals.where((a) => a.stageCode == s.code).toList();
          final last = history.isEmpty ? null : history.last;
          final isCurrent = request.status == 'InReview' && request.currentStageCode == s.code;
          final passed = last?.decision == 'Approved' && !isCurrent;
          final (Color color, IconData icon, String state) = switch ((passed, isCurrent, last?.decision)) {
            (true, _, _) => (AppColors.success, Icons.check_circle, 'Approved'),
            (_, true, _) => (AppColors.blue, Icons.radio_button_checked, 'Waiting for review'),
            (_, _, 'Rejected') => (AppColors.danger, Icons.cancel, 'Rejected'),
            (_, _, 'ChangesRequested') => (AppColors.warning, Icons.change_circle, 'Changes requested'),
            _ => (AppColors.slate, Icons.radio_button_unchecked, submitted ? 'Not reached' : 'Not started'),
          };
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.name, style: t.titleSmall),
                Text(state, style: t.bodySmall?.copyWith(color: color, fontWeight: FontWeight.w600)),
                for (final a in history) ...[
                  const SizedBox(height: 6),
                  Text('${Fmt.enumLabel(a.decision)} by ${a.reviewerName}, ${Fmt.dateTime(a.createdAt)}', style: t.bodySmall),
                  if (a.comments != null) Text('"${a.comments}"', style: t.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
                ],
              ]),
            ),
          ]);
        }),
      ],
      if (!submitted) ...[
        const SizedBox(height: 12),
        Text('Submit the request to start the approval path.', style: t.bodySmall),
      ],
    ]);
  }
}

class ReviewDialog extends ConsumerStatefulWidget {
  const ReviewDialog({super.key, required this.request});
  final HiringRequest request;

  static Future<bool?> show(BuildContext context, WidgetRef ref, HiringRequest r) =>
      showDialog<bool>(context: context, builder: (_) => ReviewDialog(request: r));

  @override
  ConsumerState<ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends ConsumerState<ReviewDialog> {
  String _decision = 'Approved';
  final _comments = TextEditingController();
  late List<Map<String, dynamic>> _training = [
    for (final t in widget.request.trainingRequirements)
      {'title': t.title, 'type': t.type, 'description': t.description, 'durationHours': t.durationHours, 'isMandatory': t.isMandatory},
  ];

  bool get _isTraining => widget.request.currentStageCode == 'TRAINING';

  @override
  void dispose() {
    _comments.dispose();
    super.dispose();
  }

  Future<void> _addTraining() async {
    final title = TextEditingController();
    final hours = TextEditingController();
    String type = 'Course';
    bool mandatory = true;
    final added = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('Add training requirement'),
          content: SizedBox(
            width: 420,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: title, decoration: const InputDecoration(labelText: 'Title')),
              const Gap(),
              EnumDropdown(label: 'Type', values: Enums.trainingRequirementType, value: type, onChanged: (v) => set(() => type = v!)),
              const Gap(),
              TextField(controller: hours, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Duration in hours (optional)')),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: mandatory,
                title: const Text('Mandatory'),
                onChanged: (v) => set(() => mandatory = v ?? true),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (title.text.trim().length < 2) return;
                Navigator.pop(c, {
                  'title': title.text.trim(),
                  'type': type,
                  'durationHours': int.tryParse(hours.text.trim()),
                  'isMandatory': mandatory,
                });
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
    if (added != null) setState(() => _training = [..._training, added]);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return AlertDialog(
      title: Text('Review at ${widget.request.currentStageName}'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'Approved', label: Text('Approve'), icon: Icon(Icons.check)),
                ButtonSegment(value: 'ChangesRequested', label: Text('Request changes')),
                ButtonSegment(value: 'Rejected', label: Text('Reject')),
              ],
              selected: {_decision},
              onSelectionChanged: (s) => setState(() => _decision = s.first),
            ),
            const Gap(),
            TextField(
              controller: _comments,
              maxLines: 4,
              decoration: InputDecoration(
                labelText: _decision == 'Approved' ? 'Comments (optional)' : 'Comments for the requester',
                alignLabelWithHint: true,
              ),
            ),
            if (_isTraining && _decision == 'Approved') ...[
              const Gap(18),
              Text('Training requirements', style: t.titleSmall),
              const SizedBox(height: 4),
              Text('What a new hire must complete. These replace any requirements already on the request.', style: t.bodySmall),
              const SizedBox(height: 8),
              for (final (i, tr) in _training.indexed)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr['title'] as String),
                  subtitle: Text('${Fmt.enumLabel(tr['type'] as String)}${tr['durationHours'] != null ? ', ${tr['durationHours']} hours' : ''}${tr['isMandatory'] == true ? ', mandatory' : ', optional'}'),
                  trailing: IconButton(
                    tooltip: 'Remove',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(() => _training = [..._training]..removeAt(i)),
                  ),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(onPressed: _addTraining, icon: const Icon(Icons.add, size: 18), label: const Text('Add requirement')),
              ),
            ],
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        BusyButton(
          label: switch (_decision) { 'Approved' => 'Approve', 'Rejected' => 'Reject', _ => 'Request changes' },
          destructive: _decision == 'Rejected',
          onPressed: () async {
            if (_decision != 'Approved' && _comments.text.trim().isEmpty) {
              showToast(context, 'Add a comment so the requester knows what to change.', error: true);
              return;
            }
            final res = await runAction(
              context,
              () => ref.read(apiClientProvider).post('/api/hiring-requests/${widget.request.id}/review', {
                'decision': _decision,
                'comments': emptyToNull(_comments.text),
                if (_isTraining && _decision == 'Approved') 'trainingRequirements': _training,
              }),
              success: 'Review recorded',
            );
            if (res != null && context.mounted) Navigator.pop(context, true);
          },
        ),
      ],
    );
  }
}
