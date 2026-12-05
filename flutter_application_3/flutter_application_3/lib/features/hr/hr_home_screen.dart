import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/charts.dart';
import '../../core/widgets/common.dart';
import '../../models/models.dart';

final hrDashboardProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) => ref.read(apiClientProvider).getMap('/api/dashboard/hr'));

List<ChartPoint> chartPoints(dynamic list) => (list as List).map((e) => ChartPoint(Map<String, dynamic>.from(e))).toList();

class HrHomeScreen extends ConsumerWidget {
  const HrHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(hrDashboardProvider);
    final user = ref.watch(sessionProvider).user!;
    final t = Theme.of(context).textTheme;
    return PageBody(
      onRefresh: () => ref.refresh(hrDashboardProvider.future),
      children: [
        PageHeader(
          title: 'Good to see you, ${user.fullName.split(' ').first}',
          subtitle: 'What needs your attention across hiring today.',
          actions: [
            OutlinedButton.icon(onPressed: () => context.go('/hr/hiring-requests/new'), icon: const Icon(Icons.add, size: 18), label: const Text('New hiring request')),
            FilledButton.icon(onPressed: () => context.go('/hr/applications'), icon: const Icon(Icons.people_alt_outlined, size: 18), label: const Text('Review applicants')),
          ],
        ),
        AsyncBody<Map<String, dynamic>>(
          value: data,
          onRetry: () => ref.invalidate(hrDashboardProvider),
          builder: (d) {
            final avg = (d['averageDaysToHire'] as num?)?.toDouble();
            final upcoming = (d['upcomingInterviews'] as List).map((e) => Interview(Map<String, dynamic>.from(e))).toList();
            final recent = (d['recentApplications'] as List).map((e) => ApplicationItem(Map<String, dynamic>.from(e))).toList();
            final awaiting = (d['hiringRequestsAwaitingMyReview'] as num).toInt();
            final evals = (d['pendingMyEvaluations'] as num).toInt();

            final todo = <Widget>[
              if (awaiting > 0)
                _TodoRow(
                  icon: Icons.assignment_late_outlined,
                  text: '$awaiting hiring ${awaiting == 1 ? 'request is' : 'requests are'} waiting for your review',
                  onTap: () => context.go('/hr/hiring-requests?awaiting=1'),
                ),
              if (evals > 0)
                _TodoRow(
                  icon: Icons.rate_review_outlined,
                  text: '$evals interview ${evals == 1 ? 'scorecard needs' : 'scorecards need'} your evaluation',
                  onTap: () => context.go('/hr/interviews'),
                ),
            ];

            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (todo.isNotEmpty) ...[
                SectionCard(title: 'Your to-do', child: Column(children: todo)),
                const SizedBox(height: 16),
              ],
              ResponsiveGrid(minItemWidth: 170, children: [
                StatTile(label: 'Active applications', value: '${d['activeApplications']}', icon: Icons.people_alt_outlined, emphasis: true,
                    onTap: () => context.go('/hr/applications')),
                StatTile(label: 'New this week', value: '${d['newApplicationsLast7Days']}', icon: Icons.fiber_new_outlined),
                StatTile(label: 'Open vacancies', value: '${d['openJobs']}', icon: Icons.work_outline, onTap: () => context.go('/hr/jobs')),
                StatTile(label: 'Upcoming interviews', value: '${d['upcomingInterviewCount']}', icon: Icons.event_outlined,
                    onTap: () => context.go('/hr/interviews')),
                StatTile(label: 'Offers awaiting reply', value: '${d['offersAwaitingResponse']}', icon: Icons.mark_email_unread_outlined),
                StatTile(
                    label: 'Average time to hire',
                    value: avg == null ? '—' : (avg < 1 ? 'Under 1 day' : '${avg.toStringAsFixed(avg < 10 ? 1 : 0)} days'),
                    icon: Icons.timer_outlined,
                    hint: 'Last 180 days'),
              ]),
              const SizedBox(height: 16),
              _Pair(
                SectionCard(title: 'Applications per month', child: ColumnChart(points: chartPoints(d['applicationsPerMonth']), valueLabel: 'applications')),
                SectionCard(
                  title: 'Active applications by stage',
                  child: BarList(points: chartPoints(d['applicationsByStage']), hideZero: true, labelFor: Fmt.enumLabel),
                ),
              ),
              const SizedBox(height: 16),
              _Pair(
                SectionCard(
                  title: 'Upcoming interviews',
                  trailing: TextButton(onPressed: () => context.go('/hr/interviews'), child: const Text('See all')),
                  child: upcoming.isEmpty
                      ? Text('No interviews scheduled.', style: t.bodySmall)
                      : Column(children: [
                          for (final i in upcoming)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Avatar(i.candidateName),
                              title: Text(i.candidateName),
                              subtitle: Text('${Fmt.enumLabel(i.type)} for ${i.jobTitle}\n${Fmt.dateTime(i.start)}'),
                              isThreeLine: true,
                              onTap: () => context.go('/hr/interviews/${i.id}'),
                            ),
                        ]),
                ),
                SectionCard(
                  title: 'Busiest open vacancies',
                  child: BarList(points: chartPoints(d['applicationsPerJob'])),
                ),
              ),
              const SizedBox(height: 16),
              SectionCard(
                title: 'Latest applications',
                trailing: TextButton(onPressed: () => context.go('/hr/applications'), child: const Text('See all')),
                child: recent.isEmpty
                    ? Text('No applications yet.', style: t.bodySmall)
                    : Column(children: [
                        for (final a in recent)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Avatar(a.candidateName),
                            title: Text(a.candidateName),
                            subtitle: Text('${a.jobTitle}, ${Fmt.relative(a.appliedAt)}'),
                            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                              if (a.screeningScore != null) ...[ScoreRing(score: a.screeningScore!, size: 34), const SizedBox(width: 10)],
                              StatusChip(a.stage),
                            ]),
                            onTap: () => context.go('/hr/applications/${a.id}'),
                          ),
                      ]),
              ),
            ]);
          },
        ),
      ],
    );
  }
}

class _Pair extends StatelessWidget {
  const _Pair(this.a, this.b);
  final Widget a;
  final Widget b;
  @override
  Widget build(BuildContext context) => Breakpoints.isWide(context)
      ? IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: a), const SizedBox(width: 16), Expanded(child: b)]))
      : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, const SizedBox(height: 16), b]);
}

class _TodoRow extends StatelessWidget {
  const _TodoRow({required this.icon, required this.text, required this.onTap});
  final IconData icon;
  final String text;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
        title: Text(text),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      );
}
