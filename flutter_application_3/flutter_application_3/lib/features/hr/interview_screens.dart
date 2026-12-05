import '../../core/i18n/tr.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/forms.dart';
import '../../models/models.dart';
import 'application_detail_screen.dart' show applicationDetailProvider;

typedef InterviewFilter = ({bool upcoming, bool mine, String? status, int page});

final interviewsProvider = FutureProvider.autoDispose.family<Paged<Interview>, InterviewFilter>((ref, f) async => Paged.fromJson(
    await ref.read(apiClientProvider).getMap('/api/interviews', query: {
      'upcoming': f.upcoming ? true : null,
      'assignedToMe': f.mine,
      'status': f.status,
      'page': f.page,
    }),
    Interview.new));

final interviewProvider =
    FutureProvider.autoDispose.family<Interview, int>((ref, id) async => Interview(await ref.read(apiClientProvider).getMap('/api/interviews/$id')));

class InterviewsScreen extends ConsumerStatefulWidget {
  const InterviewsScreen({super.key});
  @override
  ConsumerState<InterviewsScreen> createState() => _InterviewsScreenState();
}

class _InterviewsScreenState extends ConsumerState<InterviewsScreen> {
  bool _upcoming = true;
  bool _mine = false;
  String? _status;
  int _page = 1;

  @override
  Widget build(BuildContext context) {
    final filter = (upcoming: _upcoming, mine: _mine, status: _status, page: _page);
    final data = ref.watch(interviewsProvider(filter));
    final t = Theme.of(context).textTheme;
    return PageBody(
      onRefresh: () => ref.refresh(interviewsProvider(filter).future),
      children: [
        PageHeader(title: tr('Interviews'), subtitle: tr('Times are shown in your local time.')),
        Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SegmentedButton<bool>(
            segments: [ButtonSegment(value: true, label: Text(tr('Upcoming'))), ButtonSegment(value: false, label: Text(tr('All')))],
            selected: {_upcoming},
            onSelectionChanged: (s) => setState(() {
              _upcoming = s.first;
              _page = 1;
            }),
          ),
          FilterChip(
              label: Text(tr('I am an interviewer')),
              selected: _mine,
              onSelected: (v) => setState(() {
                    _mine = v;
                    _page = 1;
                  })),
          SizedBox(
            width: 190,
            child: EnumDropdown(
                label: tr('Status'),
                values: Enums.interviewStatus,
                value: _status,
                allowEmpty: true,
                emptyLabel: tr('Any status'),
                onChanged: (v) => setState(() {
                      _status = v;
                      _page = 1;
                    })),
          ),
        ]),
        const SizedBox(height: 16),
        AsyncBody<Paged<Interview>>(
          value: data,
          onRetry: () => ref.invalidate(interviewsProvider(filter)),
          builder: (p) => p.items.isEmpty
              ? EmptyState(icon: Icons.event_outlined, title: tr('No interviews here'), message: tr('Schedule interviews from an applicant\'s page.'))
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Card(
                    child: Column(children: [
                      for (final (idx, i) in p.items.indexed) ...[
                        if (idx > 0) const Divider(height: 1),
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                          leading: _DateBadge(i.start.toLocal()),
                          title: Text(tr('{0}, {1} interview', [i.candidateName, Fmt.enumLabel(i.type).toLowerCase()]), style: t.titleSmall),
                          subtitle: Text(tr('{0}\n{1}, {2} min, {3}', [i.jobTitle, Fmt.time(i.start.toLocal()), i.durationMinutes, Fmt.enumLabel(i.mode).toLowerCase()])),
                          isThreeLine: true,
                          trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                            StatusChip(i.status),
                            if (i.canEvaluate) ...[
                              const SizedBox(height: 4),
                              Text(tr('Scorecard due'), style: t.labelMedium?.copyWith(color: AppColors.blue)),
                            ],
                          ]),
                          onTap: () => context.go('/hr/interviews/${i.id}'),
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

class _DateBadge extends StatelessWidget {
  const _DateBadge(this.d);
  final DateTime d;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      width: 48,
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(color: AppColors.blue.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(Fmt.dayLabel(d).split(' ').first, style: t.labelSmall),
        Text(tr('{0}', [d.day]), style: t.titleMedium?.copyWith(color: AppColors.blue, fontWeight: FontWeight.w800)),
      ]),
    );
  }
}

class InterviewDetailScreen extends ConsumerWidget {
  const InterviewDetailScreen({super.key, required this.id});
  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).user!;
    final api = ref.read(apiClientProvider);
    final t = Theme.of(context).textTheme;
    return AsyncBody<Interview>(
      value: ref.watch(interviewProvider(id)),
      onRetry: () => ref.invalidate(interviewProvider(id)),
      builder: (i) {
        void refresh() {
          ref.invalidate(interviewProvider(id));
          ref.invalidate(interviewsProvider);
          ref.invalidate(applicationDetailProvider(i.applicationId));
        }

        final scheduled = i.status == 'Scheduled';
        final details = SectionCard(
          title: tr('Details'),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            InfoRow(tr('When'), tr('{0} (your time)', [Fmt.dateTime(i.start.toLocal())])),
            InfoRow(tr('Duration'), tr('{0} minutes', [i.durationMinutes])),
            InfoRow(tr('Format'), Fmt.enumLabel(i.mode)),
            if (i.meetingLink != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  SizedBox(width: 150, child: Text(tr('Meeting link'), style: t.bodySmall)),
                  Expanded(
                    child: InkWell(
                      onTap: () => launchUrl(Uri.parse(i.meetingLink!), mode: LaunchMode.externalApplication),
                      child: Text(i.meetingLink!, style: t.bodyMedium?.copyWith(color: AppColors.blue, decoration: TextDecoration.underline)),
                    ),
                  ),
                ]),
              ),
            if (i.location != null) InfoRow(tr('Location'), i.location!),
            InfoRow(tr('Round'), '${i.round}'),
            if (i.rescheduleCount > 0) InfoRow('Rescheduled', i.rescheduleCount == 1 ? tr('1 time') : tr('{0} times', [i.rescheduleCount])),
            if (i.cancelReason != null) InfoRow(tr('Cancelled because'), i.cancelReason!),
            if (i.instructions != null) InfoRow(tr('Candidate instructions'), i.instructions!),
            if (i.internalNotes != null) InfoRow(tr('Internal notes'), i.internalNotes!),
            const SizedBox(height: 8),
            Text(tr('Interviewers'), style: t.titleSmall),
            for (final p in i.interviewers)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Avatar(p.fullName, size: 28),
                title: Text(p.fullName),
                trailing: p.hasSubmitted
                    ? const Icon(Icons.check_circle, color: AppColors.success, size: 20)
                    : Text(tr('Scorecard pending'), style: t.bodySmall),
              ),
          ]),
        );

        final scorecards = SectionCard(
          title: tr('Scorecards'),
          trailing: i.averageScore == null ? null : Text(tr('Average {0} of 5', [i.averageScore!.toStringAsFixed(1)]), style: t.labelLarge),
          child: i.evaluations.isEmpty
              ? Text(tr('No scorecards submitted yet.'), style: t.bodySmall)
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final e in i.evaluations) ...[
                    Row(children: [
                      Expanded(child: Text(e.interviewerName, style: t.titleSmall)),
                      StatusChip(e.recommendation, label: Fmt.enumLabel(e.recommendation)),
                    ]),
                    const SizedBox(height: 6),
                    Wrap(spacing: 16, runSpacing: 4, children: [
                      for (final (l, v) in [
                        ('Technical', e.technicalScore),
                        ('Communication', e.communicationScore),
                        ('Problem solving', e.problemSolvingScore),
                        ('Experience', e.experienceScore),
                        ('Job fit', e.jobSuitabilityScore),
                      ])
                        Text(tr('{0} {1}/5', [tr(l), v]), style: t.bodySmall),
                    ]),
                    if (e.strengths != null) Text(tr('Strengths: {0}', [e.strengths]), style: t.bodySmall),
                    if (e.concerns != null) Text(tr('Concerns: {0}', [e.concerns]), style: t.bodySmall),
                    if (e.comments != null) Text(e.comments!, style: t.bodySmall),
                    const Divider(height: 24),
                  ],
                ]),
        );

        return PageBody(
          onRefresh: () async => refresh(),
          children: [
            PageHeader(
              title: tr('{0} interview with {1}', [Fmt.enumLabel(i.type), i.candidateName]),
              subtitle: i.jobTitle,
              actions: [
                StatusChip(i.status),
                OutlinedButton(onPressed: () => context.go('/hr/applications/${i.applicationId}'), child: Text(tr('Open application'))),
                if (i.canEvaluate)
                  FilledButton.icon(
                    icon: const Icon(Icons.rate_review_outlined, size: 18),
                    label: Text(tr('Submit scorecard')),
                    onPressed: () async {
                      if (await EvaluationDialog.show(context, i) == true) refresh();
                    },
                  ),
                if (user.isHr && scheduled) ...[
                  OutlinedButton(
                    onPressed: () async {
                      if (await RescheduleDialog.show(context, i) == true) refresh();
                    },
                    child: Text(tr('Reschedule')),
                  ),
                  BusyButton(
                    label: tr('Mark completed'),
                    outlined: true,
                    onPressed: () async {
                      if (await runAction(context, () => api.post('/api/interviews/${i.id}/complete'), success: tr('Interview marked completed')) != null) refresh();
                    },
                  ),
                  TextButton(
                    onPressed: () async {
                      final reason = await _reasonPrompt(context);
                      if (reason == null || !context.mounted) return;
                      if (await runAction(context, () => api.post('/api/interviews/${i.id}/cancel', {'reason': reason}), success: tr('Interview cancelled')) != null) {
                        refresh();
                      }
                    },
                    child: Text(tr('Cancel interview')),
                  ),
                ],
              ],
            ),
            Breakpoints.isWide(context)
                ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: details),
                    const SizedBox(width: 16),
                    Expanded(child: scorecards),
                  ])
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [details, const SizedBox(height: 16), scorecards]),
          ],
        );
      },
    );
  }
}

Future<String?> _reasonPrompt(BuildContext context) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(tr('Cancel interview')),
      content: SizedBox(
        width: 420,
        child: TextField(controller: c, maxLines: 3, decoration: InputDecoration(labelText: tr('Reason (shared with the candidate)'))),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: Text(tr('Keep interview'))),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
          onPressed: () {
            if (c.text.trim().length >= 3) Navigator.pop(d, c.text.trim());
          },
          child: Text(tr('Cancel interview')),
        ),
      ],
    ),
  );
}

class RescheduleDialog extends ConsumerStatefulWidget {
  const RescheduleDialog({super.key, required this.interview});
  final Interview interview;
  static Future<bool?> show(BuildContext context, Interview i) => showDialog<bool>(context: context, builder: (_) => RescheduleDialog(interview: i));
  @override
  ConsumerState<RescheduleDialog> createState() => _RescheduleDialogState();
}

class _RescheduleDialogState extends ConsumerState<RescheduleDialog> {
  late DateTime _day = widget.interview.start.toLocal();
  late TimeOfDay _time = TimeOfDay.fromDateTime(widget.interview.start.toLocal());
  late final _duration = TextEditingController(text: tr('{0}', [widget.interview.durationMinutes]));
  late final _link = TextEditingController(text: widget.interview.meetingLink ?? '');
  late final _location = TextEditingController(text: widget.interview.location ?? '');
  final _reason = TextEditingController();

  @override
  void dispose() {
    for (final c in [_duration, _link, _location, _reason]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(tr('Reschedule interview')),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              FieldRow([
                DateField(label: tr('Date'), value: _day, firstDate: DateTime.now(), clearable: false, onChanged: (d) => setState(() => _day = d ?? _day)),
                InkWell(
                  onTap: () async {
                    final tm = await showTimePicker(context: context, initialTime: _time);
                    if (tm != null) setState(() => _time = tm);
                  },
                  child: InputDecorator(decoration: InputDecoration(labelText: tr('Start time')), child: Text(_time.format(context))),
                ),
              ]),
              const Gap(),
              TextField(controller: _duration, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr('Minutes'))),
              const Gap(),
              if (widget.interview.mode == 'Online') TextField(controller: _link, decoration: InputDecoration(labelText: tr('Meeting link'))),
              if (widget.interview.mode == 'InPerson') TextField(controller: _location, decoration: InputDecoration(labelText: tr('Location'))),
              const Gap(),
              TextField(controller: _reason, decoration: InputDecoration(labelText: tr('Reason (optional, shared with the candidate)'))),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Cancel'))),
          BusyButton(
            label: tr('Reschedule'),
            onPressed: () async {
              final local = DateTime(_day.year, _day.month, _day.day, _time.hour, _time.minute);
              final r = await runAction(
                context,
                () => ref.read(apiClientProvider).put('/api/interviews/${widget.interview.id}', {
                  'scheduledStartUtc': local.toUtc().toIso8601String(),
                  'durationMinutes': int.tryParse(_duration.text.trim()) ?? widget.interview.durationMinutes,
                  'meetingLink': widget.interview.mode == 'Online' ? emptyToNull(_link.text) : null,
                  'location': widget.interview.mode == 'InPerson' ? emptyToNull(_location.text) : null,
                  'reason': emptyToNull(_reason.text),
                }),
                success: tr('Interview rescheduled'),
              );
              if (r != null && context.mounted) Navigator.pop(context, true);
            },
          ),
        ],
      );
}

class EvaluationDialog extends ConsumerStatefulWidget {
  const EvaluationDialog({super.key, required this.interview});
  final Interview interview;
  static Future<bool?> show(BuildContext context, Interview i) => showDialog<bool>(context: context, builder: (_) => EvaluationDialog(interview: i));
  @override
  ConsumerState<EvaluationDialog> createState() => _EvaluationDialogState();
}

class _EvaluationDialogState extends ConsumerState<EvaluationDialog> {
  final _scores = <String, int>{
    'technicalScore': 3,
    'communicationScore': 3,
    'problemSolvingScore': 3,
    'experienceScore': 3,
    'jobSuitabilityScore': 3,
  };
  static const _labels = {
    'technicalScore': 'Technical skills',
    'communicationScore': 'Communication',
    'problemSolvingScore': 'Problem solving',
    'experienceScore': 'Relevant experience',
    'jobSuitabilityScore': 'Fit for the role',
  };
  String? _recommendation;
  final _strengths = TextEditingController();
  final _concerns = TextEditingController();
  final _comments = TextEditingController();

  @override
  void dispose() {
    _strengths.dispose();
    _concerns.dispose();
    _comments.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return AlertDialog(
      title: Text(tr('Scorecard')),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('Score each area from 1 (weak) to 5 (excellent).'), style: t.bodySmall),
            const SizedBox(height: 8),
            for (final k in _scores.keys)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  Expanded(child: Text(tr(_labels[k]!), style: t.bodyMedium)),
                  SegmentedButton<int>(
                    showSelectedIcon: false,
                    style: const ButtonStyle(visualDensity: VisualDensity.compact),
                    segments: [for (var v = 1; v <= 5; v++) ButtonSegment(value: v, label: Text(tr('{0}', [v])))],
                    selected: {_scores[k]!},
                    onSelectionChanged: (s) => setState(() => _scores[k] = s.first),
                  ),
                ]),
              ),
            const Gap(),
            EnumDropdown(label: tr('Recommendation'), values: Enums.recommendation, value: _recommendation, onChanged: (v) => setState(() => _recommendation = v)),
            const Gap(),
            TextField(controller: _strengths, maxLines: 2, decoration: InputDecoration(labelText: tr('Strengths'))),
            const Gap(),
            TextField(controller: _concerns, maxLines: 2, decoration: InputDecoration(labelText: tr('Concerns'))),
            const Gap(),
            TextField(controller: _comments, maxLines: 3, decoration: InputDecoration(labelText: tr('Other comments'))),
            const Gap(),
            Text(tr('Scorecards are internal. Candidates never see them.'), style: t.bodySmall),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Cancel'))),
        BusyButton(
          label: tr('Submit scorecard'),
          onPressed: () async {
            if (_recommendation == null) {
              showToast(context, tr('Choose a recommendation.'), error: true);
              return;
            }
            final r = await runAction(
              context,
              () => ref.read(apiClientProvider).post('/api/interviews/${widget.interview.id}/evaluation', {
                ..._scores,
                'recommendation': _recommendation,
                'strengths': emptyToNull(_strengths.text),
                'concerns': emptyToNull(_concerns.text),
                'comments': emptyToNull(_comments.text),
              }),
              success: tr('Scorecard submitted'),
            );
            if (r != null && context.mounted) Navigator.pop(context, true);
          },
        ),
      ],
    );
  }
}
