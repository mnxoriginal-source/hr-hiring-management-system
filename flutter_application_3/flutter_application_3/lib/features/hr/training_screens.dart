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

typedef PlanFilter = ({String? status, String search, int page});

final trainingPlansProvider = FutureProvider.autoDispose.family<Paged<TrainingPlan>, PlanFilter>((ref, f) async => Paged.fromJson(
    await ref.read(apiClientProvider).getMap('/api/training/plans', query: {'status': f.status, 'search': f.search, 'page': f.page}),
    TrainingPlan.new));

final trainingProgramsProvider = FutureProvider.autoDispose.family<List<TrainingProgram>, bool>((ref, includeInactive) async =>
    (await ref.read(apiClientProvider).getList('/api/training/programs', query: {'includeInactive': includeInactive})).map(TrainingProgram.new).toList());

final trainingPlanProvider = FutureProvider.autoDispose.family<TrainingPlan, int>(
    (ref, id) async => TrainingPlan(await ref.read(apiClientProvider).getMap('/api/training/plans/$id')));

class TrainingScreen extends ConsumerStatefulWidget {
  const TrainingScreen({super.key});
  @override
  ConsumerState<TrainingScreen> createState() => _TrainingScreenState();
}

class _TrainingScreenState extends ConsumerState<TrainingScreen> {
  int _tab = 0;
  String? _status;
  String _search = '';
  int _page = 1;

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider).user!;
    return PageBody(children: [
      PageHeader(
        title: 'Training',
        subtitle: 'Plans for new hires, built from the training each hiring request requires.',
        actions: [
          if (user.isHr && _tab == 0)
            FilledButton.icon(onPressed: () => context.go('/hr/training/plans/new'), icon: const Icon(Icons.add, size: 18), label: const Text('New plan')),
          if (user.isHr && _tab == 1)
            FilledButton.icon(
              onPressed: () async {
                if (await ProgramDialog.show(context) == true) ref.invalidate(trainingProgramsProvider);
              },
              icon: const Icon(Icons.add, size: 18),
              label: const Text('New program'),
            ),
        ],
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: SegmentedButton<int>(
          segments: const [ButtonSegment(value: 0, label: Text('Plans')), ButtonSegment(value: 1, label: Text('Program catalog'))],
          selected: {_tab},
          onSelectionChanged: (s) => setState(() => _tab = s.first),
        ),
      ),
      const SizedBox(height: 16),
      if (_tab == 0) _plans(context) else _programs(context, user),
    ]);
  }

  Widget _plans(BuildContext context) {
    final filter = (status: _status, search: _search, page: _page);
    final t = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 10, runSpacing: 10, children: [
        SizedBox(
          width: 260,
          child: TextField(
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Plan or trainee'),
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
            values: Enums.trainingPlanStatus,
            value: _status,
            allowEmpty: true,
            emptyLabel: 'All statuses',
            onChanged: (v) => setState(() {
              _status = v;
              _page = 1;
            }),
          ),
        ),
      ]),
      const SizedBox(height: 16),
      AsyncBody<Paged<TrainingPlan>>(
        value: ref.watch(trainingPlansProvider(filter)),
        onRetry: () => ref.invalidate(trainingPlansProvider(filter)),
        builder: (p) => p.items.isEmpty
            ? const EmptyState(icon: Icons.school_outlined, title: 'No training plans', message: 'Create one for a new hire from their application, or start a blank plan.')
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Card(
                  child: Column(children: [
                    for (final (i, plan) in p.items.indexed) ...[
                      if (i > 0) const Divider(height: 1),
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                        title: Text(plan.title, style: t.titleSmall),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${plan.traineeName}${plan.trainerName != null ? ', trainer ${plan.trainerName}' : ''}'),
                            const SizedBox(height: 6),
                            Row(children: [
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(value: plan.progressPercent / 100, minHeight: 6, color: AppColors.teal),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text('${plan.progressPercent}%', style: t.labelMedium),
                            ]),
                          ]),
                        ),
                        trailing: StatusChip(plan.status),
                        onTap: () => context.go('/hr/training/plans/${plan.id}'),
                      ),
                    ],
                  ]),
                ),
                Pager(page: p.page, totalPages: p.totalPages, total: p.totalCount, onPage: (v) => setState(() => _page = v)),
              ]),
      ),
    ]);
  }

  Widget _programs(BuildContext context, UserInfo user) {
    final t = Theme.of(context).textTheme;
    return AsyncBody<List<TrainingProgram>>(
      value: ref.watch(trainingProgramsProvider(true)),
      onRetry: () => ref.invalidate(trainingProgramsProvider(true)),
      builder: (list) => list.isEmpty
          ? const EmptyState(icon: Icons.menu_book_outlined, title: 'The catalog is empty', message: 'Add the courses and certifications new hires usually take.')
          : Card(
              child: Column(children: [
                for (final (i, p) in list.indexed) ...[
                  if (i > 0) const Divider(height: 1),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
                    leading: Icon(p.isCertification ? Icons.workspace_premium_outlined : Icons.menu_book_outlined),
                    title: Text(p.title, style: t.titleSmall),
                    subtitle: Text([
                      if (p.provider != null) p.provider!,
                      if (p.durationHours != null) '${p.durationHours} hours',
                      if (p.isCertification) 'certification',
                    ].join(', ')),
                    trailing: p.isActive ? null : const StatusChip('Inactive', label: 'Inactive'),
                    onTap: user.isHr
                        ? () async {
                            if (await ProgramDialog.show(context, program: p) == true) ref.invalidate(trainingProgramsProvider);
                          }
                        : null,
                  ),
                ],
              ]),
            ),
    );
  }
}

class ProgramDialog extends ConsumerStatefulWidget {
  const ProgramDialog({super.key, this.program});
  final TrainingProgram? program;
  static Future<bool?> show(BuildContext context, {TrainingProgram? program}) =>
      showDialog<bool>(context: context, builder: (_) => ProgramDialog(program: program));
  @override
  ConsumerState<ProgramDialog> createState() => _ProgramDialogState();
}

class _ProgramDialogState extends ConsumerState<ProgramDialog> {
  late final _title = TextEditingController(text: widget.program?.title);
  late final _provider = TextEditingController(text: widget.program?.provider);
  late final _hours = TextEditingController(text: widget.program?.durationHours?.toString());
  late final _description = TextEditingController(text: widget.program?.description);
  late bool _cert = widget.program?.isCertification ?? false;
  late bool _active = widget.program?.isActive ?? true;

  @override
  void dispose() {
    for (final c in [_title, _provider, _hours, _description]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.program == null ? 'New training program' : 'Edit training program'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: _title, decoration: const InputDecoration(labelText: 'Title')),
              const Gap(),
              FieldRow([
                TextField(controller: _provider, decoration: const InputDecoration(labelText: 'Provider')),
                TextField(controller: _hours, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Hours')),
              ]),
              const Gap(),
              TextField(controller: _description, maxLines: 3, decoration: const InputDecoration(labelText: 'Description')),
              SwitchListTile(contentPadding: EdgeInsets.zero, value: _cert, title: const Text('Leads to a certification'), onChanged: (v) => setState(() => _cert = v)),
              SwitchListTile(contentPadding: EdgeInsets.zero, value: _active, title: const Text('Available for new plans'), onChanged: (v) => setState(() => _active = v)),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          BusyButton(
            label: 'Save',
            onPressed: () async {
              if (_title.text.trim().length < 2) {
                showToast(context, 'Enter a title.', error: true);
                return;
              }
              final body = {
                'title': _title.text.trim(),
                'provider': emptyToNull(_provider.text),
                'durationHours': int.tryParse(_hours.text.trim()),
                'description': emptyToNull(_description.text),
                'isCertification': _cert,
                'isActive': _active,
              };
              final api = ref.read(apiClientProvider);
              final r = await runAction(
                context,
                () => widget.program == null ? api.post('/api/training/programs', body) : api.put('/api/training/programs/${widget.program!.id}', body),
                success: 'Program saved',
              );
              if (r != null && context.mounted) Navigator.pop(context, true);
            },
          ),
        ],
      );
}

// ---------------------------------------------------------------- plan form

class TrainingPlanFormScreen extends ConsumerStatefulWidget {
  const TrainingPlanFormScreen({super.key, this.id, this.applicationId, this.hiringRequestId});
  final int? id;
  final int? applicationId;
  final int? hiringRequestId;
  @override
  ConsumerState<TrainingPlanFormScreen> createState() => _TrainingPlanFormScreenState();
}

class _TrainingPlanFormScreenState extends ConsumerState<TrainingPlanFormScreen> {
  final _form = GlobalKey<FormState>();
  final _c = {for (final k in ['title', 'description', 'objectives', 'traineeName', 'trainerName', 'notes']) k: TextEditingController()};
  int? _applicationId;
  int? _hiringRequestId;
  String? _context;
  DateTime? _start;
  DateTime? _end;
  List<Map<String, dynamic>> _items = []; // {trainingProgramId?, title?}
  bool _loaded = false;
  Object? _loadError;
  ApiException? _error;

  @override
  void initState() {
    super.initState();
    _applicationId = widget.applicationId;
    _hiringRequestId = widget.hiringRequestId;
    _load();
  }

  Future<void> _load() async {
    final api = ref.read(apiClientProvider);
    try {
      if (widget.id != null) {
        final p = TrainingPlan(await api.getMap('/api/training/plans/${widget.id}'));
        _c['title']!.text = p.title;
        _c['description']!.text = p.description ?? '';
        _c['objectives']!.text = p.objectives ?? '';
        _c['traineeName']!.text = p.traineeName;
        _c['trainerName']!.text = p.trainerName ?? '';
        _c['notes']!.text = p.notes ?? '';
        _applicationId = p.applicationId;
        _hiringRequestId = p.hiringRequestId;
        _context = p.hiringRequestTitle;
        _start = p.startDate;
        _end = p.endDate;
        _items = [for (final i in p.items) {'trainingProgramId': i.trainingProgramId, 'title': i.title}];
      } else if (widget.applicationId != null) {
        // Start from the hire: their name, and the training the approved request asked for.
        final a = ApplicationDetail(await api.getMap('/api/applications/${widget.applicationId}'));
        _c['traineeName']!.text = a.candidate.fullName;
        _c['title']!.text = 'Onboarding for ${a.candidate.fullName}';
        final job = Job(await api.getMap('/api/jobs/${a.jobId}'));
        _hiringRequestId = job.hiringRequestId;
        _context = '${a.jobTitle}, ${a.departmentName}';
        if (job.hiringRequestId != null) {
          final r = HiringRequest(await api.getMap('/api/hiring-requests/${job.hiringRequestId}'));
          _items = [for (final t in r.trainingRequirements) {'trainingProgramId': null, 'title': t.title}];
        }
      }
      if (mounted) setState(() => _loaded = true);
    } catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _error = null);
    if (!_form.currentState!.validate()) return;
    if (_end != null && _start != null && _end!.isBefore(_start!)) {
      showToast(context, 'The end date must be after the start date.', error: true);
      return;
    }
    final api = ref.read(apiClientProvider);
    final body = {
      'title': _c['title']!.text.trim(),
      'description': emptyToNull(_c['description']!.text),
      'objectives': emptyToNull(_c['objectives']!.text),
      'hiringRequestId': _hiringRequestId,
      'applicationId': _applicationId,
      'traineeName': emptyToNull(_c['traineeName']!.text),
      'trainerName': emptyToNull(_c['trainerName']!.text),
      'startDate': isoDay(_start),
      'endDate': isoDay(_end),
      'notes': emptyToNull(_c['notes']!.text),
      'items': _items,
    };
    try {
      final saved = widget.id == null ? await api.postMap('/api/training/plans', body) : await api.putMap('/api/training/plans/${widget.id}', body);
      ref.invalidate(trainingPlansProvider);
      final id = (saved['id'] as num).toInt();
      ref.invalidate(trainingPlanProvider(id));
      if (!mounted) return;
      showToast(context, 'Training plan saved');
      context.go('/hr/training/plans/$id');
    } on ApiException catch (e) {
      setState(() => _error = e);
      _form.currentState!.validate();
      if (mounted) showToast(context, e.message, error: true);
    }
  }

  Widget _text(String key, String label, {int maxLines = 1, bool required = false}) => TextFormField(
        controller: _c[key],
        maxLines: maxLines,
        minLines: maxLines > 1 ? 2 : 1,
        decoration: InputDecoration(labelText: label, alignLabelWithHint: maxLines > 1),
        validator: (v) => (required ? requiredValidator(v) : null) ?? _error?.fieldError(key),
      );

  Future<void> _addItem() async {
    final programs = await ref.read(trainingProgramsProvider(false).future);
    if (!mounted) return;
    final free = TextEditingController();
    final picked = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Add training item'),
        content: SizedBox(
          width: 460,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (programs.isNotEmpty) ...[
              Text('From the catalog', style: Theme.of(d).textTheme.titleSmall),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 240),
                child: ListView(shrinkWrap: true, children: [
                  for (final p in programs)
                    ListTile(
                      dense: true,
                      title: Text(p.title),
                      subtitle: p.provider == null ? null : Text(p.provider!),
                      onTap: () => Navigator.pop(d, {'trainingProgramId': p.id, 'title': p.title}),
                    ),
                ]),
              ),
              const Divider(),
            ],
            TextField(controller: free, decoration: const InputDecoration(labelText: 'Or describe a task', hintText: 'For example, shadow a senior engineer for a week')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (free.text.trim().isNotEmpty) Navigator.pop(d, {'trainingProgramId': null, 'title': free.text.trim()});
            },
            child: const Text('Add task'),
          ),
        ],
      ),
    );
    if (picked != null) setState(() => _items = [..._items, picked]);
  }

  @override
  Widget build(BuildContext context) {
    if (_loadError != null) return ErrorState(error: _loadError!);
    if (!_loaded) return const LoadingState();
    return PageBody(maxWidth: 820, children: [
      PageHeader(title: widget.id == null ? 'New training plan' : 'Edit training plan', subtitle: _context),
      Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionCard(
            title: 'Plan',
            child: Column(children: [
              _text('title', 'Title', required: true),
              const Gap(),
              FieldRow([_text('traineeName', 'Trainee', required: _applicationId == null), _text('trainerName', 'Trainer or mentor')]),
              const Gap(),
              FieldRow([
                DateField(label: 'Start', value: _start, onChanged: (d) => setState(() => _start = d)),
                DateField(label: 'End', value: _end, onChanged: (d) => setState(() => _end = d)),
              ]),
              const Gap(),
              _text('objectives', 'Objectives', maxLines: 3),
              const Gap(),
              _text('description', 'Description', maxLines: 3),
              const Gap(),
              _text('notes', 'Notes', maxLines: 2),
            ]),
          ),
          const SizedBox(height: 16),
          SectionCard(
            title: 'Items',
            trailing: TextButton.icon(onPressed: _addItem, icon: const Icon(Icons.add, size: 18), label: const Text('Add item')),
            child: _items.isEmpty
                ? Text('No items yet. Progress is measured by completed items.', style: Theme.of(context).textTheme.bodySmall)
                : ReorderableListView(
                    shrinkWrap: true,
                    buildDefaultDragHandles: true,
                    physics: const NeverScrollableScrollPhysics(),
                    onReorderItem: (o, n) => setState(() {
                      final it = _items.removeAt(o);
                      _items.insert(n, it);
                    }),
                    children: [
                      for (final (i, it) in _items.indexed)
                        ListTile(
                          key: ValueKey('$i-${it['title']}'),
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(it['trainingProgramId'] != null ? Icons.menu_book_outlined : Icons.task_alt_outlined),
                          title: Text(it['title'] as String? ?? ''),
                          subtitle: Text(it['trainingProgramId'] != null ? 'From the catalog' : 'Task'),
                          trailing: IconButton(
                            tooltip: 'Remove',
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () => setState(() => _items = [..._items]..removeAt(i)),
                          ),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: 20),
          Wrap(alignment: WrapAlignment.end, spacing: 10, children: [
            TextButton(onPressed: () => context.pop(), child: const Text('Cancel')),
            BusyButton(label: 'Save plan', onPressed: _save),
          ]),
        ]),
      ),
    ]);
  }
}

// ---------------------------------------------------------------- plan detail

class TrainingPlanDetailScreen extends ConsumerWidget {
  const TrainingPlanDetailScreen({super.key, required this.id});
  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).user!;
    final api = ref.read(apiClientProvider);
    final t = Theme.of(context).textTheme;
    void refresh() {
      ref.invalidate(trainingPlanProvider(id));
      ref.invalidate(trainingPlansProvider);
    }

    Future<void> setStatus(String s) async {
      if (await runAction(context, () => api.post('/api/training/plans/$id/status', {'status': s}), success: 'Plan is now ${Fmt.enumLabel(s).toLowerCase()}') != null) {
        refresh();
      }
    }

    return AsyncBody<TrainingPlan>(
      value: ref.watch(trainingPlanProvider(id)),
      onRetry: () => ref.invalidate(trainingPlanProvider(id)),
      builder: (p) {
        final open = p.status == 'Planned' || p.status == 'InProgress';
        return PageBody(maxWidth: 900, onRefresh: () async => refresh(), children: [
          PageHeader(
            title: p.title,
            subtitle: 'For ${p.traineeName}${p.hiringRequestTitle != null ? ', from the request "${p.hiringRequestTitle}"' : ''}',
            actions: [
              StatusChip(p.status),
              if (user.isHr && open)
                OutlinedButton.icon(onPressed: () => context.go('/hr/training/plans/$id/edit'), icon: const Icon(Icons.edit_outlined, size: 18), label: const Text('Edit')),
              if (user.isHr && p.status == 'Planned') BusyButton(label: 'Start plan', onPressed: () => setStatus('InProgress')),
              if (user.isHr && p.status == 'InProgress') BusyButton(label: 'Mark completed', onPressed: () => setStatus('Completed')),
              if (user.isHr && open)
                TextButton(
                  onPressed: () async {
                    if (await confirmAction(context, title: 'Cancel this plan?', message: 'Progress so far is kept for reference.', confirmLabel: 'Cancel plan', destructive: true)) {
                      await setStatus('Cancelled');
                    }
                  },
                  child: const Text('Cancel plan'),
                ),
            ],
          ),
          SectionCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(5),
                    child: LinearProgressIndicator(value: p.progressPercent / 100, minHeight: 10, color: AppColors.teal),
                  ),
                ),
                const SizedBox(width: 14),
                Text('${p.progressPercent}% complete', style: t.titleSmall),
              ]),
              const SizedBox(height: 14),
              InfoRow('Trainer', p.trainerName ?? ''),
              InfoRow('Dates', '${Fmt.date(p.startDate)} to ${Fmt.date(p.endDate)}'),
              if (p.objectives != null) InfoRow('Objectives', p.objectives!),
              if (p.description != null) InfoRow('Description', p.description!),
              if (p.notes != null) InfoRow('Notes', p.notes!),
              if (p.applicationId != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(onPressed: () => context.go('/hr/applications/${p.applicationId}'), child: const Text('Open the hire\'s application')),
                ),
            ]),
          ),
          const SizedBox(height: 16),
          SectionCard(
            title: 'Items',
            child: p.items.isEmpty
                ? Text('This plan has no items.', style: t.bodySmall)
                : Column(children: [
                    for (final it in p.items)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: it.isCompleted,
                        title: Text(it.title),
                        subtitle: Text([
                          if (it.programTitle != null && it.programTitle != it.title) it.programTitle!,
                          if (it.completedAt != null) 'Completed ${Fmt.date(it.completedAt)}',
                          if (it.certificateReference != null) 'Certificate ${it.certificateReference}',
                        ].join(', ')),
                        onChanged: !user.isHr || p.status == 'Cancelled' || p.status == 'Completed'
                            ? null
                            : (v) async {
                                String? cert;
                                if (v == true && it.trainingProgramId != null) {
                                  cert = await _certPrompt(context);
                                  if (!context.mounted) return;
                                }
                                if (await runAction(context,
                                        () => api.post('/api/training/plans/$id/items/${it.id}', {'isCompleted': v == true, 'certificateReference': emptyToNull(cert ?? '')})) !=
                                    null) {
                                  refresh();
                                }
                              },
                      ),
                  ]),
          ),
        ]);
      },
    );
  }
}

Future<String?> _certPrompt(BuildContext context) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Mark as completed'),
      content: SizedBox(width: 400, child: TextField(controller: c, decoration: const InputDecoration(labelText: 'Certificate reference (optional)'))),
      actions: [FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Done'))],
    ),
  );
}
