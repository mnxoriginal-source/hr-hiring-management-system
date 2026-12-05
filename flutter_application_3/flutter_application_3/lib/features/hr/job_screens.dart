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

typedef ManageJobFilter = ({String? status, String search, int page});

final manageJobsProvider = FutureProvider.autoDispose.family<Paged<JobSummary>, ManageJobFilter>((ref, f) async => Paged.fromJson(
    await ref.read(apiClientProvider).getMap('/api/jobs/manage', query: {'status': f.status, 'search': f.search, 'page': f.page}),
    JobSummary.new));

final manageJobProvider =
    FutureProvider.autoDispose.family<Job, int>((ref, id) async => Job(await ref.read(apiClientProvider).getMap('/api/jobs/$id')));

final jobPipelineProvider = FutureProvider.autoDispose.family<List<PipelineColumn>, int>((ref, id) async {
  final m = await ref.read(apiClientProvider).getMap('/api/jobs/$id/pipeline');
  return (m['columns'] as List).map((e) => PipelineColumn(Map<String, dynamic>.from(e))).toList();
});

/// Stages that every vacancy keeps (mirrors PipelineRules.Mandatory on the server).
const mandatoryStages = {'Applied', 'Hired', 'Rejected', 'Withdrawn'};

// ---------------------------------------------------------------- list

class JobsManageScreen extends ConsumerStatefulWidget {
  const JobsManageScreen({super.key});
  @override
  ConsumerState<JobsManageScreen> createState() => _JobsManageScreenState();
}

class _JobsManageScreenState extends ConsumerState<JobsManageScreen> {
  String? _status;
  String _search = '';
  int _page = 1;

  @override
  Widget build(BuildContext context) {
    final filter = (status: _status, search: _search, page: _page);
    final data = ref.watch(manageJobsProvider(filter));
    final user = ref.watch(sessionProvider).user!;
    return PageBody(
      onRefresh: () => ref.refresh(manageJobsProvider(filter).future),
      children: [
        PageHeader(
          title: 'Vacancies',
          subtitle: 'Every vacancy comes from an approved hiring request.',
          actions: [
            if (user.isHr)
              OutlinedButton.icon(
                onPressed: () => context.go('/hr/hiring-requests?status=Approved'),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Open a vacancy from a request'),
              ),
          ],
        ),
        Wrap(spacing: 10, runSpacing: 10, children: [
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
              values: Enums.jobStatus,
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
        AsyncBody<Paged<JobSummary>>(
          value: data,
          onRetry: () => ref.invalidate(manageJobsProvider(filter)),
          builder: (p) => p.items.isEmpty
              ? const EmptyState(
                  icon: Icons.work_outline,
                  title: 'No vacancies yet',
                  message: 'Open an approved hiring request and choose "Create vacancy".',
                )
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Card(
                    child: Column(children: [
                      for (final (i, j) in p.items.indexed) ...[
                        if (i > 0) const Divider(height: 1),
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                          title: Text(j.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text('${j.departmentName}, ${j.location}\n'
                              '${j.applicationCount} ${j.applicationCount == 1 ? 'application' : 'applications'}, '
                              '${j.openings} ${j.openings == 1 ? 'opening' : 'openings'}'
                              '${j.applicationDeadline != null ? ', closes ${Fmt.date(j.applicationDeadline)}' : ''}'),
                          isThreeLine: true,
                          trailing: StatusChip(j.status),
                          onTap: () => context.go('/hr/jobs/${j.id}'),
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

class JobFormScreen extends ConsumerStatefulWidget {
  const JobFormScreen({super.key, this.id, this.requestId});
  final int? id;
  final int? requestId;
  @override
  ConsumerState<JobFormScreen> createState() => _JobFormScreenState();
}

class _JobFormScreenState extends ConsumerState<JobFormScreen> {
  final _form = GlobalKey<FormState>();
  final _c = <String, TextEditingController>{
    for (final k in ['title', 'location', 'description', 'responsibilities', 'qualifications', 'openings', 'minExperienceYears', 'salaryMin', 'salaryMax', 'currency', 'certifications'])
      k: TextEditingController(),
  };
  int? _requestId;
  String? _requestTitle;
  int? _departmentId;
  String _employmentType = 'FullTime';
  String _workMode = 'OnSite';
  String _education = 'Bachelor';
  DateTime? _deadline;
  List<Map<String, dynamic>> _skills = [];
  bool _loaded = false;
  Object? _loadError;
  ApiException? _error;

  @override
  void initState() {
    super.initState();
    _c['openings']!.text = '1';
    _c['minExperienceYears']!.text = '0';
    _load();
  }

  Future<void> _load() async {
    final api = ref.read(apiClientProvider);
    try {
      if (widget.id != null) {
        final j = Job(await api.getMap('/api/jobs/${widget.id}'));
        _requestId = j.hiringRequestId;
        _requestTitle = j.hiringRequestTitle;
        _fill(j.title, j.departmentId, j.location, j.description, j.responsibilities, j.qualifications, j.minExperienceYears, j.educationLevel,
            j.employmentType, j.workMode, j.salaryMin, j.salaryMax, j.currency, j.skills);
        _c['openings']!.text = '${j.openings}';
        _c['certifications']!.text = j.requiredCertifications.join(', ');
        _deadline = j.applicationDeadline;
      } else if (widget.requestId != null) {
        // Pre-fill from the approved request; HR can still adjust the public wording.
        final r = HiringRequest(await api.getMap('/api/hiring-requests/${widget.requestId}'));
        if (!r.canCreateJob) throw ApiException(statusCode: 409, message: 'This request is not approved or has no remaining positions.');
        _requestId = r.id;
        _requestTitle = r.title;
        _fill(r.title, r.departmentId, r.location, r.description, r.responsibilities, r.qualifications, r.minExperienceYears, r.educationLevel,
            r.employmentType, r.workMode, r.salaryMin, r.salaryMax, r.currency, r.skills);
        _c['openings']!.text = '${r.remainingHeadcount}';
        _c['certifications']!.text = r.trainingRequirements.where((t) => t.type == 'Certification').map((t) => t.title).join(', ');
      }
      if (mounted) setState(() => _loaded = true);
    } catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  void _fill(String title, int dept, String location, String description, String? resp, String? qual, int exp, String edu, String emp,
      String mode, double? sMin, double? sMax, String? currency, List<Skill> skills) {
    _c['title']!.text = title;
    _c['location']!.text = location;
    _c['description']!.text = description;
    _c['responsibilities']!.text = resp ?? '';
    _c['qualifications']!.text = qual ?? '';
    _c['minExperienceYears']!.text = '$exp';
    _c['salaryMin']!.text = sMin?.toStringAsFixed(0) ?? '';
    _c['salaryMax']!.text = sMax?.toStringAsFixed(0) ?? '';
    _c['currency']!.text = currency ?? '';
    _departmentId = dept;
    _education = edu;
    _employmentType = emp;
    _workMode = mode;
    _skills = [for (final s in skills) {'name': s.name, 'isRequired': s.isRequired}];
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save({bool publish = false}) async {
    setState(() => _error = null);
    if (!_form.currentState!.validate()) return;
    final api = ref.read(apiClientProvider);
    final body = {
      'hiringRequestId': _requestId ?? 0,
      'title': _c['title']!.text.trim(),
      'departmentId': _departmentId,
      'description': _c['description']!.text.trim(),
      'responsibilities': emptyToNull(_c['responsibilities']!.text),
      'qualifications': emptyToNull(_c['qualifications']!.text),
      'minExperienceYears': int.parse(_c['minExperienceYears']!.text.trim()),
      'educationLevel': _education,
      'employmentType': _employmentType,
      'workMode': _workMode,
      'location': _c['location']!.text.trim(),
      'salaryMin': parseMoney(_c['salaryMin']!.text),
      'salaryMax': parseMoney(_c['salaryMax']!.text),
      'currency': emptyToNull(_c['currency']!.text.toUpperCase()),
      'openings': int.parse(_c['openings']!.text.trim()),
      'applicationDeadline': isoDay(_deadline),
      'skills': _skills,
      'requiredCertifications': _c['certifications']!.text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList(),
    };
    try {
      final saved = widget.id == null ? await api.postMap('/api/jobs', body) : await api.putMap('/api/jobs/${widget.id}', body);
      final id = (saved['id'] as num).toInt();
      if (publish) await api.post('/api/jobs/$id/publish');
      ref.invalidate(manageJobsProvider);
      ref.invalidate(manageJobProvider(id));
      if (!mounted) return;
      showToast(context, publish ? 'Vacancy published' : 'Vacancy saved');
      context.go('/hr/jobs/$id');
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
    if (_loadError != null) return ErrorState(error: _loadError!);
    if (widget.id == null && widget.requestId == null) {
      return const EmptyState(
        icon: Icons.assignment_outlined,
        title: 'Start from an approved hiring request',
        message: 'Open the request and choose "Create vacancy" so the vacancy is linked to its approval.',
      );
    }
    if (!_loaded) return const LoadingState();
    final depts = ref.watch(departmentsProvider).value ?? const <Department>[];
    return PageBody(maxWidth: 880, children: [
      PageHeader(
        title: widget.id == null ? 'New vacancy' : 'Edit vacancy',
        subtitle: _requestTitle == null ? null : 'Linked to the approved request "$_requestTitle". Candidates see everything on this page.',
      ),
      Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionCard(
            title: 'Vacancy',
            child: Column(children: [
              _text('title', 'Job title', required: true),
              const Gap(),
              FieldRow([
                DropdownButtonFormField<int>(
                  initialValue: _departmentId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Department'),
                  items: [for (final d in depts) DropdownMenuItem(value: d.id, child: Text(d.name))],
                  validator: (v) => v == null ? 'Choose a department' : null,
                  onChanged: (v) => setState(() => _departmentId = v),
                ),
                _text('openings', 'Openings', type: TextInputType.number, validator: (v) => positiveInt(v, min: 1, max: 500)),
              ]),
              const Gap(),
              FieldRow([
                EnumDropdown(label: 'Employment type', values: Enums.employmentType, value: _employmentType, onChanged: (v) => setState(() => _employmentType = v!)),
                EnumDropdown(label: 'Work mode', values: Enums.workMode, value: _workMode, onChanged: (v) => setState(() => _workMode = v!)),
              ]),
              const Gap(),
              FieldRow([
                _text('location', 'Location', required: true),
                DateField(label: 'Application deadline', value: _deadline, firstDate: DateTime.now(), onChanged: (d) => setState(() => _deadline = d)),
              ]),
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
            title: 'Screening criteria',
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Screening compares each CV with these criteria and explains the score. It never rejects anyone on its own.',
                  style: Theme.of(context).textTheme.bodySmall),
              const Gap(),
              FieldRow([
                _text('minExperienceYears', 'Minimum years of experience', type: TextInputType.number, validator: (v) => positiveInt(v, max: 50)),
                EnumDropdown(label: 'Minimum education', values: Enums.educationLevel, value: _education, onChanged: (v) => setState(() => _education = v!)),
              ]),
              const Gap(),
              _text('certifications', 'Required certifications', hint: 'Separate with commas'),
              const Gap(18),
              SkillsEditor(skills: _skills, onChanged: (v) => setState(() => _skills = v)),
            ]),
          ),
          const SizedBox(height: 16),
          SectionCard(
            title: 'Salary',
            child: FieldRow([
              _text('salaryMin', 'From', type: TextInputType.number, validator: optionalMoney),
              _text('salaryMax', 'To', type: TextInputType.number, validator: optionalMoney),
              _text('currency', 'Currency', hint: 'USD', validator: (v) => (v ?? '').trim().isEmpty || v!.trim().length == 3 ? null : 'Use a 3-letter code'),
            ]),
          ),
          const SizedBox(height: 20),
          Wrap(alignment: WrapAlignment.end, spacing: 10, runSpacing: 10, children: [
            TextButton(onPressed: () => context.pop(), child: const Text('Cancel')),
            BusyButton(label: widget.id == null ? 'Save as draft' : 'Save changes', outlined: true, onPressed: () => _save()),
            if (widget.id == null) BusyButton(label: 'Save and publish', icon: Icons.public, onPressed: () => _save(publish: true)),
          ]),
        ]),
      ),
    ]);
  }
}

// ---------------------------------------------------------------- manage detail

class JobManageScreen extends ConsumerWidget {
  const JobManageScreen({super.key, required this.id});
  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(manageJobProvider(id));
    final user = ref.watch(sessionProvider).user!;
    final api = ref.read(apiClientProvider);
    void refresh() {
      ref.invalidate(manageJobProvider(id));
      ref.invalidate(jobPipelineProvider(id));
      ref.invalidate(manageJobsProvider);
    }

    Future<void> act(String path, String done) async {
      if (await runAction(context, () => api.post('/api/jobs/$id/$path'), success: done) != null) refresh();
    }

    return AsyncBody<Job>(
      value: data,
      onRetry: () => ref.invalidate(manageJobProvider(id)),
      builder: (j) => PageBody(
        maxWidth: 1400,
        onRefresh: () async => refresh(),
        children: [
          PageHeader(
            title: j.title,
            subtitle: '${j.departmentName}, ${j.location}. ${j.applicationCount ?? 0} applications, ${j.hiredCount ?? 0} of ${j.openings} hired.',
            actions: [
              StatusChip(j.status),
              if (user.isHr && j.status != 'Archived' && j.status != 'Closed')
                OutlinedButton.icon(onPressed: () => context.go('/hr/jobs/$id/edit'), icon: const Icon(Icons.edit_outlined, size: 18), label: const Text('Edit')),
              if (user.isHr && (j.status == 'Draft' || j.status == 'Unpublished'))
                BusyButton(label: 'Publish', icon: Icons.public, onPressed: () => act('publish', 'Vacancy published')),
              if (user.isHr && j.status == 'Published')
                BusyButton(label: 'Unpublish', outlined: true, onPressed: () => act('unpublish', 'Vacancy hidden from the job board')),
              if (user.isHr && (j.status == 'Published' || j.status == 'Unpublished'))
                BusyButton(
                  label: 'Close',
                  outlined: true,
                  onPressed: () async {
                    if (await confirmAction(context,
                        title: 'Close this vacancy?',
                        message: 'It stops accepting applications. Applicants already in the pipeline stay where they are.',
                        confirmLabel: 'Close vacancy')) {
                      await act('close', 'Vacancy closed');
                    }
                  },
                ),
              if (j.status == 'Closed' || j.status == 'Draft')
                BusyButton(
                  label: 'Archive',
                  outlined: true,
                  onPressed: () async {
                    if (await confirmAction(context,
                        title: 'Archive this vacancy?',
                        message: 'Archived vacancies are kept for reports but hidden from working lists.',
                        confirmLabel: 'Archive')) {
                      await act('archive', 'Vacancy archived');
                    }
                  },
                ),
            ],
          ),
          Wrap(spacing: 10, runSpacing: 10, children: [
            OutlinedButton.icon(
                onPressed: () => context.go('/hr/applications?jobId=$id'), icon: const Icon(Icons.list_alt, size: 18), label: const Text('Applicant list')),
            if (j.hiringRequestId != null)
              OutlinedButton.icon(
                  onPressed: () => context.go('/hr/hiring-requests/${j.hiringRequestId}'),
                  icon: const Icon(Icons.assignment_outlined, size: 18),
                  label: const Text('Hiring request')),
            if (user.isHr)
              OutlinedButton.icon(
                onPressed: () async {
                  if (await PipelineConfigDialog.show(context, j) == true) refresh();
                },
                icon: const Icon(Icons.tune, size: 18),
                label: const Text('Configure stages'),
              ),
          ]),
          const SizedBox(height: 16),
          PipelineBoard(jobId: id),
        ],
      ),
    );
  }
}

/// Kanban of the vacancy's applicants, one column per enabled stage.
class PipelineBoard extends ConsumerWidget {
  const PipelineBoard({super.key, required this.jobId});
  final int jobId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(jobPipelineProvider(jobId));
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return AsyncBody<List<PipelineColumn>>(
      value: data,
      onRetry: () => ref.invalidate(jobPipelineProvider(jobId)),
      builder: (cols) => SizedBox(
        height: 520,
        child: Scrollbar(
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: cols.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, i) {
              final c = cols[i];
              return Container(
                width: 250,
                decoration: BoxDecoration(color: scheme.surfaceContainerLow, borderRadius: BorderRadius.circular(14), border: Border.all(color: scheme.outline)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                    child: Row(children: [
                      Container(width: 8, height: 8, decoration: BoxDecoration(color: statusColor(c.stage), shape: BoxShape.circle)),
                      const SizedBox(width: 8),
                      Expanded(child: Text(Fmt.enumLabel(c.stage), style: t.titleSmall)),
                      Text('${c.count}', style: t.labelMedium),
                    ]),
                  ),
                  Expanded(
                    child: c.cards.isEmpty
                        ? Center(child: Text('Empty', style: t.bodySmall))
                        : ListView(padding: const EdgeInsets.fromLTRB(8, 0, 8, 8), children: [
                            for (final card in c.cards)
                              Card(
                                margin: const EdgeInsets.only(bottom: 8),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: () => context.go('/hr/applications/${card.applicationId}'),
                                  child: Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Row(children: [
                                      Avatar(card.candidateName, size: 30),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                          Text(card.candidateName, style: t.labelLarge, overflow: TextOverflow.ellipsis),
                                          Text('In stage ${Fmt.relative(card.stageChangedAt)}', style: t.bodySmall),
                                          if (card.interviewCount > 0) Text('${card.interviewCount} interview${card.interviewCount == 1 ? '' : 's'}', style: t.bodySmall),
                                        ]),
                                      ),
                                      if (card.screeningScore != null)
                                        Tooltip(message: 'Screening score (advisory)', child: ScoreRing(score: card.screeningScore!, size: 32)),
                                    ]),
                                  ),
                                ),
                              ),
                          ]),
                  ),
                ]),
              );
            },
          ),
        ),
      ),
    );
  }
}

class PipelineConfigDialog extends ConsumerStatefulWidget {
  const PipelineConfigDialog({super.key, required this.job});
  final Job job;
  static Future<bool?> show(BuildContext context, Job job) => showDialog<bool>(context: context, builder: (_) => PipelineConfigDialog(job: job));
  @override
  ConsumerState<PipelineConfigDialog> createState() => _PipelineConfigDialogState();
}

class _PipelineConfigDialogState extends ConsumerState<PipelineConfigDialog> {
  late final Set<String> _enabled = {...widget.job.pipelineStages};

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Pipeline stages'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Turn off stages this vacancy does not use. Received, hired, not selected and withdrawn are always kept. '
                'A stage that still holds applicants cannot be turned off.',
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            for (final s in pipelineOrder)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: mandatoryStages.contains(s) || _enabled.contains(s),
                title: Text(Fmt.enumLabel(s)),
                subtitle: mandatoryStages.contains(s) ? const Text('Always on') : null,
                onChanged: mandatoryStages.contains(s) ? null : (v) => setState(() => v == true ? _enabled.add(s) : _enabled.remove(s)),
              ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        BusyButton(
          label: 'Save stages',
          onPressed: () async {
            final r = await runAction(
              context,
              () => ref.read(apiClientProvider).put('/api/jobs/${widget.job.id}/pipeline', {
                'stages': [for (final s in pipelineOrder) if (_enabled.contains(s) || mandatoryStages.contains(s)) s],
              }),
              success: 'Stages updated',
            );
            if (r != null && context.mounted) Navigator.pop(context, true);
          },
        ),
      ],
    );
  }
}

Color stageAccent(String s) => s == 'Hired' ? AppColors.success : statusColor(s);
