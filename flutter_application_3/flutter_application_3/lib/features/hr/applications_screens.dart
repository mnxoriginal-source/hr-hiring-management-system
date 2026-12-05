import '../../core/i18n/tr.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../models/models.dart';

typedef ApplicationFilter = ({int? jobId, String? stage, String search, String sortBy, int page});

final applicationsProvider = FutureProvider.autoDispose.family<Paged<ApplicationItem>, ApplicationFilter>((ref, f) async => Paged.fromJson(
    await ref.read(apiClientProvider).getMap('/api/applications', query: {
      'jobId': f.jobId,
      'stage': f.stage,
      'search': f.search,
      'sortBy': f.sortBy,
      'desc': true,
      'page': f.page,
    }),
    ApplicationItem.new));

final jobOptionsProvider = FutureProvider.autoDispose<List<JobSummary>>((ref) async {
  final m = await ref.read(apiClientProvider).getMap('/api/jobs/manage', query: {'pageSize': 100});
  return Paged.fromJson(m, JobSummary.new).items;
});

class ApplicationsScreen extends ConsumerStatefulWidget {
  const ApplicationsScreen({super.key, this.jobId});
  final int? jobId;
  @override
  ConsumerState<ApplicationsScreen> createState() => _ApplicationsScreenState();
}

class _ApplicationsScreenState extends ConsumerState<ApplicationsScreen> {
  late int? _jobId = widget.jobId;
  String? _stage;
  String _search = '';
  String _sort = 'appliedAt';
  int _page = 1;

  @override
  Widget build(BuildContext context) {
    final filter = (jobId: _jobId, stage: _stage, search: _search, sortBy: _sort, page: _page);
    final data = ref.watch(applicationsProvider(filter));
    final jobs = ref.watch(jobOptionsProvider).value ?? const <JobSummary>[];
    final t = Theme.of(context).textTheme;
    final wide = Breakpoints.isWide(context);
    return PageBody(
      onRefresh: () => ref.refresh(applicationsProvider(filter).future),
      children: [
        PageHeader(
          title: tr('Applicants'),
          subtitle: tr('Screening scores are advisory. People decide every stage change.'),
        ),
        Wrap(spacing: 10, runSpacing: 10, children: [
          SizedBox(
            width: 240,
            child: TextField(
              decoration: InputDecoration(prefixIcon: Icon(Icons.search), hintText: tr('Name or email')),
              onSubmitted: (v) => setState(() {
                _search = v.trim();
                _page = 1;
              }),
            ),
          ),
          SizedBox(
            width: 260,
            child: DropdownButtonFormField<int?>(
              initialValue: _jobId,
              isExpanded: true,
              decoration: InputDecoration(labelText: tr('Vacancy')),
              items: [
                DropdownMenuItem<int?>(value: null, child: Text(tr('All vacancies'))),
                for (final j in jobs) DropdownMenuItem<int?>(value: j.id, child: Text(j.title, overflow: TextOverflow.ellipsis)),
                if (_jobId != null && !jobs.any((j) => j.id == _jobId)) DropdownMenuItem<int?>(value: _jobId, child: Text(tr('Vacancy #{0}', [_jobId]))),
              ],
              onChanged: (v) => setState(() {
                _jobId = v;
                _page = 1;
              }),
            ),
          ),
          SizedBox(
            width: 200,
            child: DropdownButtonFormField<String?>(
              initialValue: _stage,
              isExpanded: true,
              decoration: InputDecoration(labelText: tr('Stage')),
              items: [
                DropdownMenuItem<String?>(value: null, child: Text(tr('All stages'))),
                for (final s in pipelineOrder) DropdownMenuItem<String?>(value: s, child: Text(Fmt.enumLabel(s))),
              ],
              onChanged: (v) => setState(() {
                _stage = v;
                _page = 1;
              }),
            ),
          ),
          SizedBox(
            width: 200,
            child: DropdownButtonFormField<String>(
              initialValue: _sort,
              decoration: InputDecoration(labelText: tr('Sort by')),
              items: [
                DropdownMenuItem(value: 'appliedAt', child: Text(tr('Newest first'))),
                DropdownMenuItem(value: 'score', child: Text(tr('Screening score'))),
                DropdownMenuItem(value: 'updated', child: Text(tr('Recently moved'))),
              ],
              onChanged: (v) => setState(() => _sort = v!),
            ),
          ),
        ]),
        const SizedBox(height: 16),
        AsyncBody<Paged<ApplicationItem>>(
          value: data,
          onRetry: () => ref.invalidate(applicationsProvider(filter)),
          builder: (p) => p.items.isEmpty
              ? EmptyState(icon: Icons.people_alt_outlined, title: tr('No applicants match these filters'))
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Card(
                    child: Column(children: [
                      for (final (i, a) in p.items.indexed) ...[
                        if (i > 0) const Divider(height: 1),
                        InkWell(
                          onTap: () => context.go('/hr/applications/${a.id}'),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                            child: Row(children: [
                              Avatar(a.candidateName),
                              const SizedBox(width: 14),
                              Expanded(
                                flex: 3,
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(a.candidateName, style: t.titleSmall),
                                  Text(wide ? a.candidateEmail : a.jobTitle, style: t.bodySmall, overflow: TextOverflow.ellipsis),
                                ]),
                              ),
                              if (wide)
                                Expanded(
                                  flex: 3,
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text(a.jobTitle, style: t.bodyMedium, overflow: TextOverflow.ellipsis),
                                    Text('Applied ${Fmt.date(a.appliedAt)}${a.hasCv ? '' : ', no CV attached'}', style: t.bodySmall),
                                  ]),
                                ),
                              SizedBox(
                                width: 44,
                                child: a.screeningScore == null
                                    ? Text('—', textAlign: TextAlign.center, style: t.bodySmall)
                                    : Tooltip(message: tr('Screening score (advisory)'), child: ScoreRing(score: a.screeningScore!, size: 34)),
                              ),
                              const SizedBox(width: 12),
                              SizedBox(width: wide ? 170 : 120, child: Align(alignment: Alignment.centerRight, child: StatusChip(a.stage))),
                            ]),
                          ),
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
