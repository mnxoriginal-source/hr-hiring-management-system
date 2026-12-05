import '../../core/i18n/tr.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/network/api_exception.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/common.dart';
import '../../models/models.dart';
import '../public/job_board_screens.dart';

final candidateDashboardProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) => ref.read(apiClientProvider).getMap('/api/dashboard/candidate'));

final myApplicationsProvider = FutureProvider.autoDispose<Paged<MyApplication>>((ref) async =>
    Paged.fromJson(await ref.read(apiClientProvider).getMap('/api/applications/mine', query: {'pageSize': 100}), MyApplication.new));

final myApplicationProvider = FutureProvider.autoDispose.family<MyApplication, int>(
    (ref, id) async => MyApplication(await ref.read(apiClientProvider).getMap('/api/applications/mine/$id')));

final myInterviewsProvider = FutureProvider.autoDispose<List<CandidateInterview>>((ref) async =>
    (await ref.read(apiClientProvider).getList('/api/interviews/mine')).map(CandidateInterview.new).toList());

final savedJobsProvider = FutureProvider.autoDispose<Paged<JobSummary>>((ref) async =>
    Paged.fromJson(await ref.read(apiClientProvider).getMap('/api/jobs/saved', query: {'pageSize': 100}), JobSummary.new));

final myTrainingProvider = FutureProvider.autoDispose<List<TrainingPlan>>((ref) async =>
    (await ref.read(apiClientProvider).getList('/api/training/mine')).map(TrainingPlan.new).toList());

// ---------------------------------------------------------------- progress tracker

/// Four public milestones joined by the brand's diagonal connector.
class ApplicationProgress extends StatelessWidget {
  const ApplicationProgress({super.key, required this.step, required this.status, this.closed = false});
  final int step;
  final String status;
  final bool closed;

  static final _labels = ['Received', tr('Review'), tr('Interviews'), 'Decision'];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final negative = status == 'Not selected' || status == 'Withdrawn';
    Color nodeColor(int i) {
      if (i > step) return Theme.of(context).colorScheme.outline;
      if (i == 3 && negative) return AppColors.slate;
      return i == step ? AppColors.blue : AppColors.teal;
    }

    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (var i = 0; i < 4; i++) ...[
        SizedBox(
          width: 72,
          child: Column(children: [
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: nodeColor(i),
                shape: BoxShape.circle,
                border: i == step && !closed ? Border.all(color: AppColors.blue.withValues(alpha: 0.25), width: 4) : null,
              ),
            ),
            const SizedBox(height: 6),
            Text(_labels[i], style: t.labelSmall?.copyWith(color: i <= step ? null : AppColors.slate), textAlign: TextAlign.center),
          ]),
        ),
        if (i < 3) Expanded(child: Padding(padding: const EdgeInsets.only(top: 6), child: ConnectorBar(active: i < step))),
      ],
    ]);
  }
}

// ---------------------------------------------------------------- home

class CandidateHomeScreen extends ConsumerWidget {
  const CandidateHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(candidateDashboardProvider);
    final name = ref.watch(sessionProvider).user?.fullName.split(' ').first ?? '';
    final t = Theme.of(context).textTheme;
    return PageBody(
      onRefresh: () => ref.refresh(candidateDashboardProvider.future),
      children: [
        PageHeader(title: tr('Hello, {0}', [name]), subtitle: tr('Here is where your applications stand today.')),
        AsyncBody<Map<String, dynamic>>(
          value: data,
          onRetry: () => ref.invalidate(candidateDashboardProvider),
          builder: (d) {
            final completion = (d['profileCompletion'] as num).toInt();
            final missing = (d['missingSections'] as List).cast<String>();
            final hasCv = d['hasCv'] == true;
            final interviews = (d['upcomingInterviews'] as List).map((e) => CandidateInterview(Map<String, dynamic>.from(e))).toList();
            final recent = (d['recentApplications'] as List).map((e) => MyApplication(Map<String, dynamic>.from(e))).toList();
            final jobs = (d['recommendedJobs'] as List).map((e) => JobSummary(Map<String, dynamic>.from(e))).toList();
            final offers = (d['offersAwaitingResponse'] as num).toInt();

            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (offers > 0) ...[
                _Banner(
                  icon: Icons.celebration_outlined,
                  color: AppColors.teal,
                  text: offers == 1 ? tr('You have a job offer waiting for your answer.') : tr('You have {0} job offers waiting for your answer.', [offers]),
                  action: tr('Review offer'),
                  onTap: () => context.go('/candidate/applications'),
                ),
                const SizedBox(height: 16),
              ],
              if (completion < 100 || !hasCv) ...[
                SectionCard(
                  child: Row(children: [
                    ScoreRing(score: completion.toDouble(), size: 72),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(tr('Your profile is {0}% complete', [completion]), style: t.titleMedium),
                        const SizedBox(height: 4),
                        Text(
                          !hasCv ? tr('Upload a CV so recruiters can review your experience.') : 'Still missing: ${missing.join(', ')}.',
                          style: t.bodyMedium?.copyWith(color: t.bodySmall?.color),
                        ),
                      ]),
                    ),
                    const SizedBox(width: 12),
                    FilledButton(onPressed: () => context.go('/candidate/profile'), child: Text(hasCv ? tr('Complete profile') : tr('Upload CV'))),
                  ]),
                ),
                const SizedBox(height: 16),
              ],
              ResponsiveGrid(minItemWidth: 180, children: [
                StatTile(label: tr('Active applications'), value: '${d['activeApplications']}', icon: Icons.description_outlined, emphasis: true,
                    onTap: () => context.go('/candidate/applications')),
                StatTile(label: tr('All applications'), value: '${d['totalApplications']}', icon: Icons.inventory_2_outlined),
                StatTile(label: tr('Upcoming interviews'), value: '${interviews.length}', icon: Icons.event_outlined,
                    onTap: () => context.go('/candidate/interviews')),
                StatTile(label: tr('Unread updates'), value: '${d['unreadNotifications']}', icon: Icons.notifications_none),
              ]),
              const SizedBox(height: 20),
              _twoColumns(
                context,
                SectionCard(
                  title: tr('Your applications'),
                  trailing: TextButton(onPressed: () => context.go('/candidate/applications'), child: Text(tr('See all'))),
                  child: recent.isEmpty
                      ? EmptyState(
                          icon: Icons.search,
                          title: tr('No applications yet'),
                          message: tr('Find a vacancy that fits you and apply in a few clicks.'),
                          action: FilledButton(onPressed: () => context.go('/jobs'), child: Text(tr('Find jobs'))),
                        )
                      : Column(children: [for (final a in recent) _ApplicationTile(app: a)]),
                ),
                SectionCard(
                  title: tr('Next interviews'),
                  child: interviews.isEmpty
                      ? Text(tr('Nothing scheduled. Invitations appear here and in your notifications.'), style: t.bodyMedium?.copyWith(color: t.bodySmall?.color))
                      : Column(children: [for (final i in interviews) _InterviewTile(i: i, compact: true)]),
                ),
              ),
              if (jobs.isNotEmpty) ...[
                const SizedBox(height: 24),
                Text(tr('Vacancies that match your skills'), style: t.titleLarge),
                const SizedBox(height: 12),
                ResponsiveGrid(minItemWidth: 320, children: [for (final j in jobs) JobCard(job: j)]),
              ],
            ]);
          },
        ),
      ],
    );
  }
}

Widget _twoColumns(BuildContext context, Widget a, Widget b) => Breakpoints.isWide(context)
    ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 3, child: a), const SizedBox(width: 16), Expanded(flex: 2, child: b)])
    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, const SizedBox(height: 16), b]);

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.color, required this.text, required this.action, required this.onTap});
  final IconData icon;
  final Color color;
  final String text;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(children: [
          Icon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(child: Text(tr(text), style: Theme.of(context).textTheme.titleSmall)),
          TextButton(onPressed: onTap, child: Text(action)),
        ]),
      );
}

class _ApplicationTile extends StatelessWidget {
  const _ApplicationTile({required this.app});
  final MyApplication app;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => context.go('/candidate/applications/${app.id}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(app.jobTitle, style: t.titleMedium),
                Text(tr('{0}, applied {1}', [app.departmentName, Fmt.date(app.appliedAt)]), style: t.bodySmall),
              ]),
            ),
            _PublicStatus(app.status),
          ]),
          const SizedBox(height: 14),
          ApplicationProgress(step: app.progressStep, status: app.status, closed: app.isClosed),
        ]),
      ),
    );
  }
}

class _PublicStatus extends StatelessWidget {
  const _PublicStatus(this.status);
  final String status;
  @override
  Widget build(BuildContext context) {
    final key = switch (status) {
      'Hired' => 'Hired',
      'Not selected' => 'Rejected',
      'Withdrawn' => 'Withdrawn',
      'Offer extended' => 'Offer',
      'Interviewing' => 'TechnicalInterview',
      _ => 'Pending',
    };
    return StatusChip(key, label: status);
  }
}

// ---------------------------------------------------------------- applications

class MyApplicationsScreen extends ConsumerWidget {
  const MyApplicationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final apps = ref.watch(myApplicationsProvider);
    return PageBody(
      maxWidth: 900,
      onRefresh: () => ref.refresh(myApplicationsProvider.future),
      children: [
        PageHeader(title: tr('My applications'), subtitle: tr('Every vacancy you applied to and where it stands.')),
        AsyncBody<Paged<MyApplication>>(
          value: apps,
          onRetry: () => ref.invalidate(myApplicationsProvider),
          builder: (page) => page.items.isEmpty
              ? EmptyState(
                  icon: Icons.description_outlined,
                  title: tr('You have not applied yet'),
                  message: tr('When you apply, you can follow each step here.'),
                  action: FilledButton(onPressed: () => context.go('/jobs'), child: Text(tr('Find jobs'))),
                )
              : Column(children: [
                  for (final a in page.items) ...[
                    Card(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4), child: _ApplicationTile(app: a))),
                    const SizedBox(height: 12),
                  ],
                ]),
        ),
      ],
    );
  }
}

class MyApplicationDetailScreen extends ConsumerWidget {
  const MyApplicationDetailScreen({super.key, required this.id});
  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(myApplicationProvider(id));
    final t = Theme.of(context).textTheme;
    return PageBody(
      maxWidth: 900,
      onRefresh: () => ref.refresh(myApplicationProvider(id).future),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
              onPressed: () => context.go('/candidate/applications'), icon: const Icon(Icons.arrow_back, size: 18), label: Text(tr('My applications'))),
        ),
        AsyncBody<MyApplication>(
          value: app,
          onRetry: () => ref.invalidate(myApplicationProvider(id)),
          builder: (a) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PageHeader(
              title: a.jobTitle,
              subtitle: tr('{0}, {1}', [a.departmentName, a.location]),
              actions: [
                OutlinedButton(onPressed: () => context.go('/jobs/${a.jobId}'), child: Text(tr('View vacancy'))),
                if (a.canWithdraw)
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
                    onPressed: () async {
                      if (!await confirmAction(context,
                          title: tr('Withdraw this application?'),
                          message: tr('The recruiting team will be told you are no longer interested. You cannot apply to this vacancy again.'),
                          confirmLabel: tr('Withdraw'),
                          destructive: true)) {
                        return;
                      }
                      if (!context.mounted) return;
                      await runAction(context, () => ref.read(apiClientProvider).post('/api/applications/mine/${a.id}/withdraw', {}),
                          success: tr('Application withdrawn'));
                      ref.invalidate(myApplicationProvider(id));
                      ref.invalidate(myApplicationsProvider);
                    },
                    child: Text(tr('Withdraw')),
                  ),
              ],
            ),
            SectionCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(child: Text(tr('Status'), style: t.titleMedium)),
                  _PublicStatus(a.status),
                ]),
                const SizedBox(height: 18),
                ApplicationProgress(step: a.progressStep, status: a.status, closed: a.isClosed),
              ]),
            ),
            if (a.offer != null) ...[const SizedBox(height: 16), _OfferCard(app: a)],
            const SizedBox(height: 16),
            _twoColumns(
              context,
              SectionCard(
                title: tr('Timeline'),
                child: Column(children: [
                  for (final e in a.timeline.reversed)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.radio_button_checked, color: AppColors.teal, size: 18),
                      title: Text(e.label),
                      subtitle: Text([Fmt.dateTime(e.at), if (e.message != null) e.message!].join('\n')),
                    ),
                ]),
              ),
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SectionCard(
                  title: tr('CV sent'),
                  child: a.cv == null
                      ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Text(tr('No CV is attached to this application.'), style: t.bodyMedium),
                          if (a.canAttachCv) ...[const SizedBox(height: 10), _AttachCvButton(applicationId: a.id)],
                        ])
                      : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Text(a.cv!.fileName, style: t.titleSmall),
                          Text(tr('Uploaded {0}', [Fmt.date(a.cv!.uploadedAt)]), style: t.bodySmall),
                          if (a.canAttachCv) ...[const SizedBox(height: 10), _AttachCvButton(applicationId: a.id, replace: true)],
                        ]),
                ),
                if (a.interviews.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  SectionCard(title: tr('Interviews'), child: Column(children: [for (final i in a.interviews) _InterviewTile(i: i, compact: true)])),
                ],
              ]),
            ),
          ]),
        ),
      ],
    );
  }
}

class _AttachCvButton extends ConsumerWidget {
  const _AttachCvButton({required this.applicationId, this.replace = false});
  final int applicationId;
  final bool replace;

  @override
  Widget build(BuildContext context, WidgetRef ref) => OutlinedButton(
        onPressed: () async {
          final cvs = await ref.read(myCvsProvider.future);
          if (!context.mounted) return;
          if (cvs.isEmpty) {
            context.go('/candidate/profile');
            return;
          }
          final chosen = await showDialog<int>(
            context: context,
            builder: (c) => SimpleDialog(
              title: Text(tr('Choose a CV')),
              children: [
                for (final cv in cvs)
                  SimpleDialogOption(onPressed: () => Navigator.pop(c, cv.id), child: Text(cv.isCurrent ? tr('{0} (current)', [cv.fileName]) : cv.fileName)),
              ],
            ),
          );
          if (chosen == null || !context.mounted) return;
          await runAction(context, () => ref.read(apiClientProvider).post('/api/applications/mine/$applicationId/cv', {'cvDocumentId': chosen}),
              success: tr('CV attached'));
          ref.invalidate(myApplicationProvider(applicationId));
        },
        child: Text(replace ? tr('Send a different CV') : tr('Attach a CV')),
      );
}

class _OfferCard extends ConsumerWidget {
  const _OfferCard({required this.app});
  final MyApplication app;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final o = app.offer!;
    final t = Theme.of(context).textTheme;
    final open = o.status == 'Sent' && app.status == 'Offer extended';
    Future<void> respond(bool accept) async {
      final note = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(accept ? tr('Accept this offer?') : tr('Decline this offer?')),
          content: SizedBox(
            width: 420,
            child: TextField(controller: note, maxLines: 3, decoration: InputDecoration(labelText: tr('Message to the recruiter (optional)'))),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Cancel'))),
            FilledButton(
              style: accept ? null : FilledButton.styleFrom(backgroundColor: AppColors.danger),
              onPressed: () => Navigator.pop(c, true),
              child: Text(accept ? tr('Accept offer') : tr('Decline offer')),
            ),
          ],
        ),
      );
      if (ok != true || !context.mounted) return;
      await runAction(
        context,
        () => ref.read(apiClientProvider).post('/api/applications/mine/${app.id}/offer-response', {'accept': accept, 'note': note.text.trim()}),
        success: accept ? tr('Offer accepted') : tr('Offer declined'),
      );
      ref.invalidate(myApplicationProvider(app.id));
      ref.invalidate(candidateDashboardProvider);
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.navy,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(tr('Job offer'), style: t.titleLarge?.copyWith(color: Colors.white))),
          StatusChip(o.status),
        ]),
        const SizedBox(height: 12),
        if (o.salaryAmount != null)
          Text('${o.salaryAmount!.toStringAsFixed(0)} ${o.currency ?? ''}', style: t.headlineMedium?.copyWith(color: AppColors.tealOnDark)),
        if (o.startDate != null) Text(tr('Start date: {0}', [Fmt.date(o.startDate)]), style: t.bodyMedium?.copyWith(color: Colors.white70)),
        if (o.message != null) ...[const SizedBox(height: 10), Text(o.message!, style: t.bodyMedium?.copyWith(color: Colors.white))],
        if (open) ...[
          const SizedBox(height: 18),
          Wrap(spacing: 10, runSpacing: 10, children: [
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.teal, foregroundColor: AppColors.navy),
              onPressed: () => respond(true),
              child: Text(tr('Accept offer')),
            ),
            OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white38)),
              onPressed: () => respond(false),
              child: Text(tr('Decline')),
            ),
          ]),
        ] else if (o.respondedAt != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(tr('You responded on {0}.', [Fmt.date(o.respondedAt)]), style: t.bodySmall?.copyWith(color: Colors.white60)),
          ),
      ]),
    );
  }
}

// ---------------------------------------------------------------- interviews

class _InterviewTile extends StatelessWidget {
  const _InterviewTile({required this.i, this.compact = false});
  final CandidateInterview i;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final where = i.mode == 'Online' ? 'Online' : (i.mode == 'Phone' ? tr('Phone call') : (i.location ?? tr('In person')));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 52,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(color: AppColors.blue.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10)),
          child: Column(children: [
            Text(tr('{0}', [i.start.day]), style: t.titleLarge?.copyWith(color: AppColors.blue)),
            Text(Fmt.dayLabel(i.start).split(' ').last, style: t.labelSmall),
          ]),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('{0} interview, round {1}', [Fmt.enumLabel(i.type), i.round]), style: t.titleSmall),
            Text(i.jobTitle, style: t.bodySmall),
            const SizedBox(height: 4),
            Text(tr('{0} (your time), {1} min, {2}', [Fmt.dateTime(i.start), i.durationMinutes, where]), style: t.bodySmall),
            if (!compact && i.instructions != null) ...[const SizedBox(height: 6), Text(i.instructions!, style: t.bodyMedium)],
            if (i.status != 'Scheduled') ...[const SizedBox(height: 6), StatusChip(i.status)],
            if (i.meetingLink != null && i.status == 'Scheduled') ...[
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                onPressed: () => launchUrl(Uri.parse(i.meetingLink!), mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.videocam_outlined, size: 18),
                label: Text(tr('Join meeting')),
              ),
            ],
          ]),
        ),
      ]),
    );
  }
}

class CandidateInterviewsScreen extends ConsumerWidget {
  const CandidateInterviewsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(myInterviewsProvider);
    return PageBody(
      maxWidth: 820,
      onRefresh: () => ref.refresh(myInterviewsProvider.future),
      children: [
        PageHeader(title: tr('Interviews'), subtitle: tr('Times are shown in your device time zone.')),
        AsyncBody<List<CandidateInterview>>(
          value: data,
          onRetry: () => ref.invalidate(myInterviewsProvider),
          builder: (list) {
            if (list.isEmpty) {
              return EmptyState(icon: Icons.event_available_outlined, title: tr('No interviews yet'), message: tr('When a recruiter invites you, the details appear here.'));
            }
            final upcoming = list.where((i) => i.status == 'Scheduled' && i.start.isAfter(DateTime.now().subtract(const Duration(hours: 2)))).toList();
            final past = list.where((i) => !upcoming.contains(i)).toList().reversed.toList();
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SectionCard(
                title: tr('Upcoming'),
                child: upcoming.isEmpty ? Text(tr('Nothing scheduled right now.')) : Column(children: [for (final i in upcoming) _InterviewTile(i: i)]),
              ),
              if (past.isNotEmpty) ...[
                const SizedBox(height: 16),
                SectionCard(title: tr('Past and cancelled'), child: Column(children: [for (final i in past) _InterviewTile(i: i, compact: true)])),
              ],
            ]);
          },
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- saved & training

class SavedJobsScreen extends ConsumerWidget {
  const SavedJobsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(savedJobsProvider);
    return PageBody(
      onRefresh: () => ref.refresh(savedJobsProvider.future),
      children: [
        PageHeader(title: tr('Saved jobs')),
        AsyncBody<Paged<JobSummary>>(
          value: data,
          onRetry: () => ref.invalidate(savedJobsProvider),
          builder: (p) => p.items.isEmpty
              ? EmptyState(
                  icon: Icons.bookmark_outline,
                  title: tr('No saved jobs'),
                  message: tr('Use the bookmark on a vacancy to keep it here.'),
                  action: FilledButton(onPressed: () => context.go('/jobs'), child: Text(tr('Find jobs'))),
                )
              : ResponsiveGrid(minItemWidth: 320, children: [
                  for (final j in p.items) JobCard(job: j, onChanged: () => ref.invalidate(savedJobsProvider)),
                ]),
        ),
      ],
    );
  }
}

class CandidateTrainingScreen extends ConsumerWidget {
  const CandidateTrainingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(myTrainingProvider);
    final t = Theme.of(context).textTheme;
    return PageBody(
      maxWidth: 860,
      onRefresh: () => ref.refresh(myTrainingProvider.future),
      children: [
        PageHeader(title: tr('Training'), subtitle: tr('Onboarding plans assigned to you after hiring.')),
        AsyncBody<List<TrainingPlan>>(
          value: data,
          onRetry: () => ref.invalidate(myTrainingProvider),
          builder: (plans) => plans.isEmpty
              ? EmptyState(icon: Icons.school_outlined, title: tr('No training assigned'), message: tr('Your onboarding plan appears here once HR creates it.'))
              : Column(children: [
                  for (final p in plans) ...[
                    SectionCard(
                      title: p.title,
                      trailing: StatusChip(p.status),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        if (p.objectives != null) Text(p.objectives!, style: t.bodyMedium),
                        const SizedBox(height: 12),
                        Row(children: [
                          Expanded(
                            child: LinearProgressIndicator(
                              value: p.progressPercent / 100,
                              minHeight: 8,
                              borderRadius: BorderRadius.circular(8),
                              color: AppColors.teal,
                              backgroundColor: Theme.of(context).colorScheme.outline,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(tr('{0}%', [p.progressPercent]), style: t.titleSmall),
                        ]),
                        const SizedBox(height: 8),
                        Text(
                          [
                            if (p.trainerName != null) tr('Trainer: {0}', [p.trainerName]),
                            if (p.startDate != null) tr('From {0}', [Fmt.date(p.startDate)]),
                            if (p.endDate != null) 'to ${Fmt.date(p.endDate)}',
                          ].join(', '),
                          style: t.bodySmall,
                        ),
                        const SizedBox(height: 8),
                        for (final item in p.items)
                          CheckboxListTile(
                            value: item.isCompleted,
                            onChanged: null,
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            title: Text(item.title),
                            subtitle: item.completedAt == null ? null : Text(tr('Completed {0}', [Fmt.date(item.completedAt)])),
                          ),
                      ]),
                    ),
                    const SizedBox(height: 16),
                  ],
                ]),
        ),
      ],
    );
  }
}

String describeError(Object e) => errorMessage(e);
