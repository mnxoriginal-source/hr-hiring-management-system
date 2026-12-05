import '../../core/i18n/tr.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_exception.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../models/models.dart';

final departmentsProvider = FutureProvider<List<Department>>((ref) async =>
    (await ref.read(apiClientProvider).getList('/api/departments')).map(Department.new).toList());

class JobFilter {
  const JobFilter({this.search = '', this.departmentId, this.workMode, this.employmentType, this.page = 1});
  final String search;
  final int? departmentId;
  final String? workMode;
  final String? employmentType;
  final int page;

  JobFilter copyWith({String? search, int? Function()? departmentId, String? Function()? workMode, String? Function()? employmentType, int? page}) =>
      JobFilter(
        search: search ?? this.search,
        departmentId: departmentId != null ? departmentId() : this.departmentId,
        workMode: workMode != null ? workMode() : this.workMode,
        employmentType: employmentType != null ? employmentType() : this.employmentType,
        page: page ?? 1,
      );

  Map<String, dynamic> get query => {
        'search': search,
        'departmentId': departmentId,
        'workMode': workMode,
        'employmentType': employmentType,
        'page': page,
        'pageSize': 12,
      };

  @override
  bool operator ==(Object other) =>
      other is JobFilter &&
      other.search == search &&
      other.departmentId == departmentId &&
      other.workMode == workMode &&
      other.employmentType == employmentType &&
      other.page == page;

  @override
  int get hashCode => Object.hash(search, departmentId, workMode, employmentType, page);
}

final publicJobsProvider = FutureProvider.autoDispose.family<Paged<JobSummary>, JobFilter>((ref, f) async {
  ref.watch(sessionProvider.select((s) => s.user?.id)); // re-fetch "saved" flags after sign-in
  return Paged.fromJson(await ref.read(apiClientProvider).getMap('/api/jobs', query: f.query), JobSummary.new);
});

final jobDetailProvider = FutureProvider.autoDispose.family<Job, int>((ref, id) async {
  ref.watch(sessionProvider.select((s) => s.user?.id));
  return Job(await ref.read(apiClientProvider).getMap('/api/jobs/$id'));
});

class JobBoardScreen extends ConsumerStatefulWidget {
  const JobBoardScreen({super.key});
  @override
  ConsumerState<JobBoardScreen> createState() => _JobBoardScreenState();
}

class _JobBoardScreenState extends ConsumerState<JobBoardScreen> {
  JobFilter _filter = const JobFilter();
  final _search = TextEditingController();
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final jobs = ref.watch(publicJobsProvider(_filter));
    final depts = ref.watch(departmentsProvider).value ?? const [];
    final signedIn = ref.watch(sessionProvider).isSignedIn;
    final t = Theme.of(context).textTheme;

    return PageBody(
      onRefresh: () => ref.refresh(publicJobsProvider(_filter).future),
      children: [
        Text(tr('Open vacancies'), style: t.displaySmall),
        const SizedBox(height: 8),
        Text(
          signedIn ? tr('Apply with the CV on your profile and follow each application from your dashboard.') : tr('Browse freely. Create an account when you are ready to apply.'),
          style: t.bodyLarge?.copyWith(color: t.bodySmall?.color),
        ),
        const SizedBox(height: 24),
        Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(
            width: 340,
            child: TextField(
              controller: _search,
              decoration: InputDecoration(prefixIcon: Icon(Icons.search), hintText: tr('Job title, skill or keyword')),
              onChanged: (v) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 350), () => setState(() => _filter = _filter.copyWith(search: v)));
              },
            ),
          ),
          _Dropdown<int>(
            hint: tr('All departments'),
            value: _filter.departmentId,
            items: {for (final d in depts) d.id: d.name},
            onChanged: (v) => setState(() => _filter = _filter.copyWith(departmentId: () => v)),
          ),
          _Dropdown<String>(
            hint: tr('Any work mode'),
            value: _filter.workMode,
            items: const {'OnSite': 'On-site', 'Remote': 'Remote', 'Hybrid': 'Hybrid'},
            onChanged: (v) => setState(() => _filter = _filter.copyWith(workMode: () => v)),
          ),
          _Dropdown<String>(
            hint: tr('Any contract'),
            value: _filter.employmentType,
            items: const {
              'FullTime': 'Full time',
              'PartTime': 'Part time',
              'Contract': 'Contract',
              'Temporary': 'Temporary',
              'Internship': 'Internship'
            },
            onChanged: (v) => setState(() => _filter = _filter.copyWith(employmentType: () => v)),
          ),
        ]),
        const SizedBox(height: 20),
        AsyncBody<Paged<JobSummary>>(
          value: jobs,
          onRetry: () => ref.invalidate(publicJobsProvider(_filter)),
          builder: (page) {
            if (page.items.isEmpty) {
              return EmptyState(
                icon: Icons.work_off_outlined,
                title: tr('No vacancies match these filters'),
                message: tr('Clear a filter or try a broader keyword.'),
              );
            }
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(page.totalCount == 1 ? tr('1 vacancy') : tr('{0} vacancies', [page.totalCount]), style: t.labelMedium),
              const SizedBox(height: 12),
              ResponsiveGrid(minItemWidth: 340, children: [for (final j in page.items) JobCard(job: j)]),
              Pager(
                page: page.page,
                totalPages: page.totalPages,
                total: page.totalCount,
                onPage: (p) => setState(() => _filter = _filter.copyWith(page: p)),
              ),
            ]);
          },
        ),
      ],
    );
  }
}

class _Dropdown<T> extends StatelessWidget {
  const _Dropdown({required this.hint, required this.value, required this.items, required this.onChanged});
  final String hint;
  final T? value;
  final Map<T, String> items;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 190,
        child: DropdownButtonFormField<T?>(
          initialValue: value,
          isExpanded: true,
          decoration: const InputDecoration(),
          items: [
            DropdownMenuItem<T?>(value: null, child: Text(hint)),
            for (final e in items.entries) DropdownMenuItem<T?>(value: e.key, child: Text(tr(e.value), overflow: TextOverflow.ellipsis)),
          ],
          onChanged: onChanged,
        ),
      );
}

/// Vacancy summary card used on the job board, saved jobs and dashboards.
class JobCard extends ConsumerWidget {
  const JobCard({super.key, required this.job, this.onChanged});
  final JobSummary job;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final isCandidate = ref.watch(sessionProvider).user?.isCandidate == true;
    final deadline = job.applicationDeadline;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.go('/jobs/${job.id}'),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(job.title, style: t.titleLarge),
                  const SizedBox(height: 4),
                  Text(tr('{0}, {1}', [job.departmentName, job.location]), style: t.bodySmall),
                ]),
              ),
              if (isCandidate)
                IconButton(
                  tooltip: job.isSaved ? tr('Remove from saved') : tr('Save for later'),
                  icon: Icon(job.isSaved ? Icons.bookmark : Icons.bookmark_outline, color: job.isSaved ? AppColors.blue : null),
                  onPressed: () async {
                    final api = ref.read(apiClientProvider);
                    await runAction(context, () => job.isSaved ? api.delete('/api/jobs/${job.id}/save') : api.post('/api/jobs/${job.id}/save'),
                        success: job.isSaved ? tr('Removed from saved jobs') : tr('Saved'));
                    ref.invalidate(publicJobsProvider);
                    onChanged?.call();
                  },
                ),
            ]),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 6, children: [
              _Meta(Icons.schedule_outlined, Fmt.enumLabel(job.employmentType)),
              _Meta(Icons.place_outlined, Fmt.enumLabel(job.workMode)),
              _Meta(Icons.payments_outlined, Fmt.salary(job.salaryMin, job.salaryMax, job.currency)),
            ]),
            if (job.skills.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(spacing: 6, runSpacing: 6, children: [for (final s in job.skills.take(5)) TagChip(s)]),
            ],
            const SizedBox(height: 14),
            Text(
              !job.isAcceptingApplications
                  ? tr('Not accepting applications')
                  : deadline == null
                      ? tr('Open until filled')
                      : tr('Apply by {0}', [Fmt.date(deadline)]),
              style: t.labelMedium?.copyWith(color: job.isAcceptingApplications ? AppColors.teal : AppColors.slate),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta(this.icon, this.text);
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 15, color: AppColors.slate),
        const SizedBox(width: 4),
        Text(tr(text), style: Theme.of(context).textTheme.bodySmall),
      ]);
}

class JobDetailScreen extends ConsumerWidget {
  const JobDetailScreen({super.key, required this.id});
  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final job = ref.watch(jobDetailProvider(id));
    final user = ref.watch(sessionProvider).user;
    final t = Theme.of(context).textTheme;
    return PageBody(
      maxWidth: 1000,
      onRefresh: () => ref.refresh(jobDetailProvider(id).future),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(onPressed: () => context.go('/jobs'), icon: const Icon(Icons.arrow_back, size: 18), label: Text(tr('All vacancies'))),
        ),
        const SizedBox(height: 8),
        AsyncBody<Job>(
          value: job,
          onRetry: () => ref.invalidate(jobDetailProvider(id)),
          builder: (j) {
            final applyPanel = _ApplyPanel(job: j, user: user);
            final details = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SectionCard(title: tr('About the role'), child: Text(j.description, style: t.bodyLarge)),
              if (j.responsibilities != null) ...[
                const SizedBox(height: 16),
                SectionCard(title: tr('Responsibilities'), child: Text(j.responsibilities!, style: t.bodyLarge)),
              ],
              if (j.qualifications != null) ...[
                const SizedBox(height: 16),
                SectionCard(title: tr('Qualifications'), child: Text(j.qualifications!, style: t.bodyLarge)),
              ],
              const SizedBox(height: 16),
              SectionCard(
                title: tr('Skills'),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Wrap(spacing: 6, runSpacing: 6, children: [for (final s in j.skills.where((s) => s.isRequired)) TagChip(s.name)]),
                  if (j.skills.any((s) => !s.isRequired)) ...[
                    const SizedBox(height: 12),
                    Text(tr('Nice to have'), style: t.labelMedium),
                    const SizedBox(height: 6),
                    Wrap(spacing: 6, runSpacing: 6, children: [for (final s in j.skills.where((s) => !s.isRequired)) TagChip(s.name, muted: false)]),
                  ],
                  if (j.requiredCertifications.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(tr('Certifications'), style: t.labelMedium),
                    const SizedBox(height: 6),
                    Wrap(spacing: 6, runSpacing: 6, children: [for (final c in j.requiredCertifications) TagChip(c)]),
                  ],
                ]),
              ),
            ]);
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(j.title, style: t.displaySmall),
              const SizedBox(height: 8),
              Text(tr('{0}, {1}', [j.departmentName, j.location]), style: t.bodyLarge?.copyWith(color: t.bodySmall?.color)),
              const SizedBox(height: 24),
              if (Breakpoints.isWide(context))
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: details),
                  const SizedBox(width: 20),
                  SizedBox(width: 320, child: applyPanel),
                ])
              else ...[applyPanel, const SizedBox(height: 16), details],
            ]);
          },
        ),
      ],
    );
  }
}

class _ApplyPanel extends ConsumerWidget {
  const _ApplyPanel({required this.job, required this.user});
  final Job job;
  final UserInfo? user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    Widget action;
    if (user == null) {
      action = FilledButton(
        onPressed: job.isAcceptingApplications ? () => context.go('/login?from=${Uri.encodeComponent('/jobs/${job.id}')}') : null,
        child: Text(tr('Sign in to apply')),
      );
    } else if (!user!.isCandidate) {
      action = OutlinedButton(onPressed: () => context.go('/hr/jobs/${job.id}'), child: Text(tr('Open in vacancy management')));
    } else if (job.myApplicationId != null) {
      action = FilledButton.tonal(
        onPressed: () => context.go('/candidate/applications/${job.myApplicationId}'),
        child: Text(tr('View my application')),
      );
    } else {
      action = FilledButton(
        onPressed: job.isAcceptingApplications ? () => ApplyDialog.show(context, ref, job) : null,
        child: Text(tr('Apply for this job')),
      );
    }
    return SectionCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        InfoRow('Contract', Fmt.enumLabel(job.employmentType)),
        InfoRow(tr('Work mode'), Fmt.enumLabel(job.workMode)),
        InfoRow(tr('Experience'), job.minExperienceYears == 0 ? tr('Any') : tr('{0}+ years', [job.minExperienceYears])),
        InfoRow(tr('Education'), Fmt.enumLabel(job.educationLevel)),
        InfoRow(tr('Salary'), Fmt.salary(job.salaryMin, job.salaryMax, job.currency)),
        InfoRow(tr('Openings'), '${job.openings}'),
        InfoRow(tr('Deadline'), job.applicationDeadline == null ? tr('Open until filled') : Fmt.date(job.applicationDeadline)),
        const SizedBox(height: 16),
        action,
        if (!job.isAcceptingApplications) ...[
          const SizedBox(height: 8),
          Text(tr('This vacancy is no longer accepting applications.'), style: t.bodySmall, textAlign: TextAlign.center),
        ],
      ]),
    );
  }
}

/// Confirms the CV and optional cover letter, then submits the application.
class ApplyDialog extends ConsumerStatefulWidget {
  const ApplyDialog({super.key, required this.job});
  final Job job;

  static Future<void> show(BuildContext context, WidgetRef ref, Job job) async {
    final applied = await showDialog<int>(context: context, builder: (_) => ApplyDialog(job: job));
    if (applied != null && context.mounted) {
      ref.invalidate(jobDetailProvider(job.id));
      showToast(context, tr('Application submitted'));
      context.go('/candidate/applications/$applied');
    }
  }

  @override
  ConsumerState<ApplyDialog> createState() => _ApplyDialogState();
}

final myCvsProvider = FutureProvider.autoDispose<List<CvDocument>>((ref) async =>
    (await ref.read(apiClientProvider).getList('/api/candidates/me/cvs')).map(CvDocument.new).toList());

class _ApplyDialogState extends ConsumerState<ApplyDialog> {
  final _cover = TextEditingController();
  int? _cvId;
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await ref.read(apiClientProvider).postMap('/api/applications', {
        'jobId': widget.job.id,
        'cvDocumentId': _cvId,
        'coverLetter': _cover.text.trim().isEmpty ? null : _cover.text.trim(),
      });
      if (mounted) Navigator.pop(context, (r['id'] as num).toInt());
    } catch (e) {
      setState(() => _error = errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cvs = ref.watch(myCvsProvider);
    final t = Theme.of(context).textTheme;
    return AlertDialog(
      title: Text(tr('Apply for {0}', [widget.job.title])),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Text(tr('CV to send'), style: t.titleSmall),
            const SizedBox(height: 8),
            cvs.when(
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => Text(errorMessage(e)),
              data: (list) {
                if (list.isEmpty) {
                  return Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: AppColors.warning.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
                    child: Row(children: [
                      Expanded(child: Text(tr('You have no CV yet. You can apply now and attach one later, or upload it first.'))),
                      TextButton(onPressed: () => context.go('/candidate/profile'), child: Text(tr('Upload CV'))),
                    ]),
                  );
                }
                _cvId ??= (list.where((c) => c.isCurrent).firstOrNull ?? list.first).id;
                return RadioGroup<int>(
                  groupValue: _cvId,
                  onChanged: (v) => setState(() => _cvId = v),
                  child: Column(children: [
                    for (final cv in list)
                      RadioListTile<int>(
                        value: cv.id,
                        contentPadding: EdgeInsets.zero,
                        title: Text(cv.fileName, overflow: TextOverflow.ellipsis),
                        subtitle: Text(tr(cv.isCurrent ? '{0}, uploaded {1} (current)' : '{0}, uploaded {1}', [Fmt.fileSize(cv.sizeBytes), Fmt.date(cv.uploadedAt)])),
                      ),
                  ]),
                );
              },
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _cover,
              maxLines: 5,
              maxLength: 4000,
              decoration: InputDecoration(labelText: tr('Cover letter (optional)'), alignLabelWithHint: true),
            ),
            if (_error != null) Text(_error!, style: const TextStyle(color: AppColors.danger)),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: Text(tr('Cancel'))),
        FilledButton(onPressed: _busy ? null : _submit, child: Text(tr('Submit application'))),
      ],
    );
  }
}
