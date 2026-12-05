import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/file_saver.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/forms.dart';
import '../../models/models.dart';
import '../candidate/profile_screen.dart' show CvDetailsDialog;
import 'applications_screens.dart' show applicationsProvider;

final applicationDetailProvider = FutureProvider.autoDispose.family<ApplicationDetail, int>(
    (ref, id) async => ApplicationDetail(await ref.read(apiClientProvider).getMap('/api/applications/$id')));

final hrDirectoryProvider = FutureProvider.autoDispose<List<LookupUser>>(
    (ref) async => (await ref.read(apiClientProvider).getList('/api/users/hr-directory')).map(LookupUser.new).toList());

class ApplicationDetailScreen extends ConsumerWidget {
  const ApplicationDetailScreen({super.key, required this.id});
  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncBody<ApplicationDetail>(
        value: ref.watch(applicationDetailProvider(id)),
        onRetry: () => ref.invalidate(applicationDetailProvider(id)),
        builder: (a) => _Body(a: a),
      );
}

class _Body extends ConsumerWidget {
  const _Body({required this.a});
  final ApplicationDetail a;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).user!;
    final api = ref.read(apiClientProvider);
    final t = Theme.of(context).textTheme;
    final c = a.candidate;
    void refresh() {
      ref.invalidate(applicationDetailProvider(a.id));
      ref.invalidate(applicationsProvider);
    }

    final moves = a.allowedTransitions.where((s) => s != 'Offer' && s != 'Withdrawn').toList();
    final canOffer = user.isHr &&
        a.enabledStages.contains('Offer') &&
        !const {'Hired', 'Rejected', 'Withdrawn', 'Offer'}.contains(a.stage) &&
        pipelineOrder.indexOf(a.stage) >= pipelineOrder.indexOf('Shortlisted');
    final closed = const {'Hired', 'Rejected', 'Withdrawn'}.contains(a.stage);

    final candidateCard = SectionCard(
      title: 'Candidate',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (c.headline != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(c.headline!, style: t.titleSmall)),
        InfoRow('Email', c.email),
        InfoRow('Phone', c.phone ?? ''),
        InfoRow('Location', [c.city, c.country].whereType<String>().join(', ')),
        if (c.linkedInUrl != null) InfoRow('LinkedIn', c.linkedInUrl!),
        if (c.portfolioUrl != null) InfoRow('Portfolio', c.portfolioUrl!),
        if (c.summary != null) ...[const SizedBox(height: 8), Text(c.summary!)],
        if (c.skills.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final s in c.skills) TagChip(s)]),
        ],
        for (final (label, items, fmt) in [
          ('Experience', c.experiences, (Map<String, dynamic> e) => '${e['title']} at ${e['company']}'),
          ('Education', c.educations, (Map<String, dynamic> e) => '${e['degree']}, ${e['institution']}'),
          ('Certifications', c.certifications, (Map<String, dynamic> e) => '${e['name']}${e['issuer'] != null ? ', ${e['issuer']}' : ''}'),
        ])
          if (items.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(label, style: t.titleSmall),
            for (final e in items) Padding(padding: const EdgeInsets.only(top: 4), child: Text(fmt(e), style: t.bodyMedium)),
          ],
        if (a.coverLetter != null) ...[
          const SizedBox(height: 12),
          Text('Cover letter', style: t.titleSmall),
          const SizedBox(height: 4),
          Text(a.coverLetter!),
        ],
      ]),
    );

    final cvCard = SectionCard(
      title: 'CV',
      child: a.cv == null
          ? Text('No CV is attached to this application.', style: t.bodySmall)
          : Row(children: [
              const Icon(Icons.description_outlined),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(a.cv!.fileName, style: t.titleSmall, overflow: TextOverflow.ellipsis),
                  Text('${Fmt.fileSize(a.cv!.sizeBytes)}, ${Fmt.enumLabel(a.cv!.parseStatus).toLowerCase()}', style: t.bodySmall),
                ]),
              ),
              TextButton(onPressed: () => showDialog(context: context, builder: (_) => CvDetailsDialog(cvId: a.cv!.id)), child: const Text('Extracted data')),
              IconButton(
                tooltip: 'Download original',
                icon: const Icon(Icons.download_outlined),
                onPressed: () => runAction(context, () async {
                  final f = await api.download('/api/cvs/${a.cv!.id}/download');
                  await saveBytes(f.bytes, f.fileName, f.contentType);
                }),
              ),
            ]),
    );

    final screeningCard = SectionCard(
      title: 'Screening',
      trailing: user.isHr && a.cv != null
          ? TextButton(
              onPressed: () async {
                if (await runAction(context, () => api.post('/api/applications/${a.id}/screening'), success: 'Screening updated') != null) refresh();
              },
              child: Text(a.latestScreening == null ? 'Run screening' : 'Run again'),
            )
          : null,
      child: a.latestScreening == null
          ? Text(a.cv == null ? 'Screening needs a CV.' : 'Not screened yet.', style: t.bodySmall)
          : ScreeningExplanation(s: a.latestScreening!, canReview: user.isHr, onReviewed: refresh),
    );

    final stageCard = SectionCard(
      title: 'Stage',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [StatusChip(a.stage), const Spacer(), Text('Applied ${Fmt.date(a.appliedAt)}', style: t.bodySmall)]),
        if (user.isHr && !closed) ...[
          const SizedBox(height: 14),
          if (moves.isNotEmpty)
            FilledButton.icon(
              icon: const Icon(Icons.swap_horiz, size: 18),
              label: const Text('Move to another stage'),
              onPressed: () async {
                if (await MoveStageDialog.show(context, a, moves) == true) refresh();
              },
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.event_outlined, size: 18),
            label: const Text('Schedule interview'),
            onPressed: () async {
              final id = await ScheduleInterviewDialog.show(context, a);
              if (id != null) refresh();
            },
          ),
          if (canOffer) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.local_offer_outlined, size: 18),
              label: Text(a.offer == null ? 'Send offer' : 'Send a new offer'),
              onPressed: () async {
                if (await OfferDialog.show(context, a) == true) refresh();
              },
            ),
          ],
        ],
        if (a.stage == 'Hired' && user.isHr) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            icon: const Icon(Icons.school_outlined, size: 18),
            label: const Text('Create training plan'),
            onPressed: () => context.go('/hr/training/plans/new?applicationId=${a.id}'),
          ),
        ],
      ]),
    );

    final offerCard = a.offer == null
        ? null
        : SectionCard(
            title: 'Offer',
            trailing: StatusChip(a.offer!.status),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              InfoRow('Salary', a.offer!.salaryAmount == null ? '' : '${a.offer!.currency ?? ''} ${a.offer!.salaryAmount!.toStringAsFixed(0)}'.trim()),
              InfoRow('Start date', Fmt.date(a.offer!.startDate)),
              InfoRow('Sent', Fmt.dateTime(a.offer!.createdAt)),
              if (a.offer!.respondedAt != null) InfoRow('Answered', Fmt.dateTime(a.offer!.respondedAt)),
              if (a.offer!.candidateResponseNote != null) InfoRow('Candidate note', a.offer!.candidateResponseNote!),
              if (a.offer!.status == 'Accepted' && a.stage == 'Offer')
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('The candidate accepted. Move them to Hired when the paperwork is done.', style: t.bodySmall?.copyWith(color: AppColors.success)),
                ),
            ]),
          );

    final interviewsCard = SectionCard(
      title: 'Interviews',
      child: a.interviews.isEmpty
          ? Text('None scheduled.', style: t.bodySmall)
          : Column(children: [
              for (final i in a.interviews)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${Fmt.enumLabel(i.type)} interview, round ${i.round}'),
                  subtitle: Text('${Fmt.dateTime(i.start)}${i.averageScore != null ? '\nAverage score ${i.averageScore!.toStringAsFixed(1)} of 5' : ''}'),
                  isThreeLine: i.averageScore != null,
                  trailing: StatusChip(i.status),
                  onTap: () => context.go('/hr/interviews/${i.id}'),
                ),
            ]),
    );

    final historyCard = SectionCard(
      title: 'History',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final h in a.history.reversed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.circle, size: 10, color: statusColor(h.toStage)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(h.fromStage == null ? 'Applied' : '${Fmt.enumLabel(h.fromStage!)} to ${Fmt.enumLabel(h.toStage)}', style: t.titleSmall),
                  Text('${h.changedByName ?? 'Candidate'}, ${Fmt.dateTime(h.changedAt)}', style: t.bodySmall),
                  if (h.reason != null) Text('Reason: ${h.reason}', style: t.bodySmall),
                  if (h.internalNote != null) Text('Internal note: ${h.internalNote}', style: t.bodySmall),
                  if (h.candidateMessage != null) Text('Told the candidate: ${h.candidateMessage}', style: t.bodySmall),
                ]),
              ),
            ]),
          ),
      ]),
    );

    final left = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      screeningCard,
      const SizedBox(height: 16),
      candidateCard,
      const SizedBox(height: 16),
      historyCard,
    ]);
    final right = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      stageCard,
      const SizedBox(height: 16),
      cvCard,
      if (offerCard != null) ...[const SizedBox(height: 16), offerCard],
      const SizedBox(height: 16),
      interviewsCard,
    ]);

    return PageBody(
      onRefresh: () async => refresh(),
      children: [
        PageHeader(
          title: c.fullName,
          subtitle: 'Applied for ${a.jobTitle}, ${a.departmentName}',
          actions: [OutlinedButton(onPressed: () => context.go('/hr/jobs/${a.jobId}'), child: const Text('Open vacancy'))],
        ),
        Breakpoints.isWide(context)
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 3, child: left),
                const SizedBox(width: 16),
                Expanded(flex: 2, child: right),
              ])
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [right, const SizedBox(height: 16), left]),
      ],
    );
  }
}

/// Shows how the advisory score was reached: each criterion, its weight and the reason.
class ScreeningExplanation extends ConsumerWidget {
  const ScreeningExplanation({super.key, required this.s, required this.canReview, required this.onReviewed});
  final Screening s;
  final bool canReview;
  final VoidCallback onReviewed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        ScoreRing(score: s.overallScore, size: 72),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Advisory match score', style: t.titleSmall),
            Text('Rule-based (${s.engineVersion}). It ranks and explains; it never rejects or moves anyone.', style: t.bodySmall),
            const SizedBox(height: 4),
            Text('Run ${Fmt.dateTime(s.createdAt)}${s.runByName != null ? ' by ${s.runByName}' : ' automatically'}', style: t.bodySmall),
          ]),
        ),
      ]),
      const SizedBox(height: 16),
      for (final c in s.criteria)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text(c.name, style: t.labelLarge)),
              Text('${c.score.toStringAsFixed(0)} / 100, weight ${c.weight}%', style: t.bodySmall),
            ]),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: (c.score / 100).clamp(0, 1), minHeight: 6),
            ),
            const SizedBox(height: 4),
            Text(c.explanation, style: t.bodySmall),
          ]),
        ),
      if (s.matchedSkills.isNotEmpty || s.missingSkills.isNotEmpty) ...[
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final m in s.matchedSkills) TagChip(m, highlighted: true),
          for (final m in s.missingSkills) TagChip(m, muted: true),
        ]),
        const SizedBox(height: 4),
        Text('Highlighted skills were found in the CV; struck-through skills were not.', style: t.bodySmall),
      ],
      const SizedBox(height: 12),
      if (s.reviewed)
        Text('Reviewed by ${s.reviewedByName ?? 'HR'}${s.reviewNote != null ? ': "${s.reviewNote}"' : ''}', style: t.bodySmall?.copyWith(color: AppColors.success))
      else if (canReview)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.fact_check_outlined, size: 18),
            label: const Text('Mark as reviewed'),
            onPressed: () async {
              final note = await _ask(context, 'Mark screening as reviewed', 'Note (optional)');
              if (note == null || !context.mounted) return;
              if (await runAction(context, () => ref.read(apiClientProvider).post('/api/applications/screening/${s.id}/review', {'note': emptyToNull(note)}),
                      success: 'Screening marked as reviewed') !=
                  null) {
                onReviewed();
              }
            },
          ),
        ),
    ]);
  }
}

Future<String?> _ask(BuildContext context, String title, String label) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: SizedBox(width: 420, child: TextField(controller: c, maxLines: 3, decoration: InputDecoration(labelText: label))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Save')),
      ],
    ),
  );
}

class MoveStageDialog extends ConsumerStatefulWidget {
  const MoveStageDialog({super.key, required this.app, required this.moves});
  final ApplicationDetail app;
  final List<String> moves;
  static Future<bool?> show(BuildContext context, ApplicationDetail a, List<String> moves) =>
      showDialog<bool>(context: context, builder: (_) => MoveStageDialog(app: a, moves: moves));
  @override
  ConsumerState<MoveStageDialog> createState() => _MoveStageDialogState();
}

class _MoveStageDialogState extends ConsumerState<MoveStageDialog> {
  late String _to = widget.moves.first;
  final _note = TextEditingController();
  final _reason = TextEditingController();
  final _message = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    _reason.dispose();
    _message.dispose();
    super.dispose();
  }

  bool get _backwards => pipelineOrder.indexOf(_to) < pipelineOrder.indexOf(widget.app.stage);

  @override
  Widget build(BuildContext context) {
    final rejecting = _to == 'Rejected';
    return AlertDialog(
      title: const Text('Move applicant'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            DropdownButtonFormField<String>(
              initialValue: _to,
              decoration: const InputDecoration(labelText: 'New stage'),
              items: [for (final s in widget.moves) DropdownMenuItem(value: s, child: Text(Fmt.enumLabel(s)))],
              onChanged: (v) => setState(() => _to = v!),
            ),
            const Gap(),
            if (rejecting) ...[
              TextField(controller: _reason, decoration: const InputDecoration(labelText: 'Reason (required, kept internal)')),
              const Gap(),
            ],
            TextField(
              controller: _note,
              maxLines: 2,
              decoration: InputDecoration(labelText: _backwards ? 'Why is it moving back? (required)' : 'Internal note (optional)'),
            ),
            const Gap(),
            TextField(
              controller: _message,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Message to the candidate (optional)', helperText: 'Shown in their application timeline and notification.'),
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        BusyButton(
          label: rejecting ? 'Mark as not selected' : 'Move',
          destructive: rejecting,
          onPressed: () async {
            if (rejecting && _reason.text.trim().isEmpty) {
              showToast(context, 'Add the reason for not selecting this candidate.', error: true);
              return;
            }
            if (_backwards && _note.text.trim().isEmpty) {
              showToast(context, 'Explain why the application moves back.', error: true);
              return;
            }
            final r = await runAction(
              context,
              () => ref.read(apiClientProvider).post('/api/applications/${widget.app.id}/stage', {
                'toStage': _to,
                'internalNote': emptyToNull(_note.text),
                'reason': emptyToNull(_reason.text),
                'candidateMessage': emptyToNull(_message.text),
              }),
              success: 'Moved to ${Fmt.enumLabel(_to)}',
            );
            if (r != null && context.mounted) Navigator.pop(context, true);
          },
        ),
      ],
    );
  }
}

class OfferDialog extends ConsumerStatefulWidget {
  const OfferDialog({super.key, required this.app});
  final ApplicationDetail app;
  static Future<bool?> show(BuildContext context, ApplicationDetail a) => showDialog<bool>(context: context, builder: (_) => OfferDialog(app: a));
  @override
  ConsumerState<OfferDialog> createState() => _OfferDialogState();
}

class _OfferDialogState extends ConsumerState<OfferDialog> {
  final _salary = TextEditingController();
  final _currency = TextEditingController();
  final _message = TextEditingController();
  DateTime? _start;

  @override
  void dispose() {
    _salary.dispose();
    _currency.dispose();
    _message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Send offer'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              FieldRow([
                TextField(controller: _salary, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Salary')),
                TextField(controller: _currency, decoration: const InputDecoration(labelText: 'Currency', hintText: 'USD')),
              ]),
              const Gap(),
              DateField(label: 'Start date', value: _start, firstDate: DateTime.now(), onChanged: (d) => setState(() => _start = d)),
              const Gap(),
              TextField(controller: _message, maxLines: 4, decoration: const InputDecoration(labelText: 'Message to the candidate', alignLabelWithHint: true)),
              const Gap(),
              Text('The candidate is moved to the Offer stage and can accept or decline in their portal.', style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          BusyButton(
            label: 'Send offer',
            icon: Icons.send_outlined,
            onPressed: () async {
              if (optionalMoney(_salary.text) != null) {
                showToast(context, 'Enter a valid salary or leave it empty.', error: true);
                return;
              }
              final r = await runAction(
                context,
                () => ref.read(apiClientProvider).post('/api/applications/${widget.app.id}/offer', {
                  'salaryAmount': parseMoney(_salary.text),
                  'currency': emptyToNull(_currency.text.toUpperCase()),
                  'startDate': isoDay(_start),
                  'message': emptyToNull(_message.text),
                }),
                success: 'Offer sent',
              );
              if (r != null && context.mounted) Navigator.pop(context, true);
            },
          ),
        ],
      );
}

class ScheduleInterviewDialog extends ConsumerStatefulWidget {
  const ScheduleInterviewDialog({super.key, required this.app});
  final ApplicationDetail app;
  static Future<int?> show(BuildContext context, ApplicationDetail a) => showDialog<int>(context: context, builder: (_) => ScheduleInterviewDialog(app: a));
  @override
  ConsumerState<ScheduleInterviewDialog> createState() => _ScheduleInterviewDialogState();
}

class _ScheduleInterviewDialogState extends ConsumerState<ScheduleInterviewDialog> {
  String _type = 'Hr';
  String _mode = 'Online';
  DateTime? _day;
  TimeOfDay _time = const TimeOfDay(hour: 10, minute: 0);
  final _duration = TextEditingController(text: '60');
  final _link = TextEditingController();
  final _location = TextEditingController();
  final _instructions = TextEditingController();
  final _notes = TextEditingController();
  final Set<int> _interviewers = {};
  bool _moveStage = true;

  @override
  void dispose() {
    for (final c in [_duration, _link, _location, _instructions, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final directory = ref.watch(hrDirectoryProvider);
    final t = Theme.of(context).textTheme;
    final round = widget.app.interviews.where((i) => i.type == _type && i.status != 'Cancelled').length + 1;
    return AlertDialog(
      title: const Text('Schedule interview'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            FieldRow([
              EnumDropdown(label: 'Type', values: Enums.interviewType, value: _type, onChanged: (v) => setState(() => _type = v!)),
              EnumDropdown(label: 'Format', values: Enums.interviewMode, value: _mode, onChanged: (v) => setState(() => _mode = v!)),
            ]),
            const Gap(),
            FieldRow([
              DateField(label: 'Date', value: _day, firstDate: DateTime.now(), clearable: false, onChanged: (d) => setState(() => _day = d)),
              InkWell(
                onTap: () async {
                  final tm = await showTimePicker(context: context, initialTime: _time);
                  if (tm != null) setState(() => _time = tm);
                },
                child: InputDecorator(decoration: const InputDecoration(labelText: 'Start time (your local time)'), child: Text(_time.format(context))),
              ),
              TextField(controller: _duration, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Minutes')),
            ]),
            const Gap(),
            if (_mode == 'Online') TextField(controller: _link, decoration: const InputDecoration(labelText: 'Meeting link', hintText: 'https://')),
            if (_mode == 'InPerson') TextField(controller: _location, decoration: const InputDecoration(labelText: 'Location')),
            if (_mode != 'Phone') const Gap(),
            TextField(controller: _instructions, maxLines: 2, decoration: const InputDecoration(labelText: 'Instructions for the candidate')),
            const Gap(),
            TextField(controller: _notes, maxLines: 2, decoration: const InputDecoration(labelText: 'Internal notes (not shown to the candidate)')),
            const Gap(18),
            Text('Interviewers', style: t.titleSmall),
            const SizedBox(height: 6),
            AsyncBody<List<LookupUser>>(
              value: directory,
              builder: (users) => Wrap(spacing: 8, runSpacing: 8, children: [
                for (final u in users)
                  FilterChip(
                    label: Text(u.fullName),
                    selected: _interviewers.contains(u.id),
                    onSelected: (v) => setState(() => v ? _interviewers.add(u.id) : _interviewers.remove(u.id)),
                  ),
              ]),
            ),
            if (_type != 'Other')
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _moveStage,
                title: Text('Move the applicant to ${Fmt.enumLabel('${_type == 'Hr' ? 'Hr' : _type}Interview')}'),
                subtitle: const Text('Only when that stage is enabled and ahead of the current one.'),
                onChanged: (v) => setState(() => _moveStage = v ?? true),
              ),
            Text('This will be round $round.', style: t.bodySmall),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        BusyButton(
          label: 'Schedule',
          onPressed: () async {
            if (_day == null) {
              showToast(context, 'Choose a date.', error: true);
              return;
            }
            if (_interviewers.isEmpty) {
              showToast(context, 'Choose at least one interviewer.', error: true);
              return;
            }
            final local = DateTime(_day!.year, _day!.month, _day!.day, _time.hour, _time.minute);
            final r = await runAction(
              context,
              () => ref.read(apiClientProvider).postMap('/api/interviews', {
                'applicationId': widget.app.id,
                'type': _type,
                'round': round,
                'scheduledStartUtc': local.toUtc().toIso8601String(),
                'durationMinutes': int.tryParse(_duration.text.trim()) ?? 60,
                // The start is sent in UTC; apps show it in each viewer's local time. Dart has no portable
                // IANA zone name, so emails state the time in UTC rather than guessing a zone.
                'timeZoneId': 'UTC',
                'mode': _mode,
                'meetingLink': _mode == 'Online' ? emptyToNull(_link.text) : null,
                'location': _mode == 'InPerson' ? emptyToNull(_location.text) : null,
                'instructions': emptyToNull(_instructions.text),
                'internalNotes': emptyToNull(_notes.text),
                'interviewerIds': _interviewers.toList(),
                'moveApplicationStage': _moveStage && _type != 'Other',
              }),
              success: 'Interview scheduled',
            );
            if (r != null && context.mounted) Navigator.pop(context, (r['id'] as num).toInt());
          },
        ),
      ],
    );
  }
}
