import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/admin/admin_screens.dart';
import '../../features/auth/auth_screens.dart';
import '../../features/auth/session_controller.dart';
import '../../features/candidate/candidate_screens.dart';
import '../../features/candidate/profile_screen.dart';
import '../../features/hr/application_detail_screen.dart';
import '../../features/hr/applications_screens.dart';
import '../../features/hr/hiring_request_screens.dart';
import '../../features/hr/hr_home_screen.dart';
import '../../features/hr/interview_screens.dart';
import '../../features/hr/job_screens.dart';
import '../../features/hr/reports_screen.dart';
import '../../features/hr/training_screens.dart';
import '../../features/notifications/notifications_screen.dart';
import '../../features/public/job_board_screens.dart';
import '../providers.dart';
import '../widgets/app_shell.dart';

/// Bridges Riverpod session changes to GoRouter's refresh mechanism.
class _SessionListenable extends ChangeNotifier {
  _SessionListenable(Ref ref) {
    ref.listen<SessionState>(sessionProvider, (_, _) => notifyListeners());
  }
}

String homeFor(SessionState s) {
  final u = s.user;
  if (u == null) return '/login';
  if (u.isAdmin) return '/admin';
  if (u.isHr) return '/hr';
  return '/candidate';
}

const _publicPaths = ['/login', '/register', '/forgot-password', '/reset-password', '/jobs'];

/// Navigation guard. NOTE: this only decides which screens to show; the backend
/// independently authorizes every request (a forged route reveals nothing).
String? guard(SessionState s, Uri uri) {
  final path = uri.path;
  if (s.status == SessionStatus.unknown) return path == '/splash' ? null : '/splash?from=${Uri.encodeComponent(uri.toString())}';

  final isPublic = _publicPaths.any((p) => path == p || path.startsWith('$p/'));
  if (!s.isSignedIn) {
    if (isPublic) return null;
    final from = path == '/splash' ? uri.queryParameters['from'] : uri.toString();
    return from == null || from == '/' || from.startsWith('/splash') ? '/login' : '/login?from=${Uri.encodeComponent(from)}';
  }

  final user = s.user!;
  if (user.mustChangePassword) return path == '/change-password' ? null : '/change-password';
  if (path == '/splash') {
    final from = uri.queryParameters['from'];
    return from != null && from.startsWith('/') && !from.startsWith('/splash') && !from.startsWith('/login') ? from : homeFor(s);
  }
  if (path == '/' || path == '/login' || path == '/register' || path == '/forgot-password') return homeFor(s);

  if (path.startsWith('/admin') && !user.isAdmin) return homeFor(s);
  if (path.startsWith('/hr') && !user.isHr) return homeFor(s);
  if (path.startsWith('/candidate') && !user.isCandidate) return homeFor(s);
  return null;
}

int _id(GoRouterState s, [String name = 'id']) => int.tryParse(s.pathParameters[name] ?? '') ?? 0;

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _SessionListenable(ref);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) => guard(ref.read(sessionProvider), state.uri),
    errorBuilder: (context, state) => const NotFoundScreen(),
    routes: [
      GoRoute(path: '/', redirect: (_, _) => '/splash'),
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
      GoRoute(path: '/login', builder: (_, s) => LoginScreen(from: s.uri.queryParameters['from'])),
      GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
      GoRoute(path: '/forgot-password', builder: (_, _) => const ForgotPasswordScreen()),
      GoRoute(
        path: '/reset-password',
        builder: (_, s) => ResetPasswordScreen(email: s.uri.queryParameters['email'] ?? '', token: s.uri.queryParameters['token'] ?? ''),
      ),
      GoRoute(path: '/change-password', builder: (_, _) => const ChangePasswordScreen()),
      ShellRoute(
        builder: (context, state, child) => AppShell(location: state.uri.path, child: child),
        routes: [
          GoRoute(path: '/jobs', builder: (_, _) => const JobBoardScreen(), routes: [
            GoRoute(path: ':id', builder: (_, s) => JobDetailScreen(id: _id(s))),
          ]),
          GoRoute(path: '/notifications', builder: (_, _) => const NotificationsScreen()),

          // ---------------------------------------------------------- candidate
          GoRoute(path: '/candidate', builder: (_, _) => const CandidateHomeScreen(), routes: [
            GoRoute(path: 'applications', builder: (_, _) => const MyApplicationsScreen(), routes: [
              GoRoute(path: ':id', builder: (_, s) => MyApplicationDetailScreen(id: _id(s))),
            ]),
            GoRoute(path: 'interviews', builder: (_, _) => const CandidateInterviewsScreen()),
            GoRoute(path: 'profile', builder: (_, _) => const ProfileScreen()),
            GoRoute(path: 'saved', builder: (_, _) => const SavedJobsScreen()),
            GoRoute(path: 'training', builder: (_, _) => const CandidateTrainingScreen()),
          ]),

          // ---------------------------------------------------------- HR
          GoRoute(path: '/hr', builder: (_, _) => const HrHomeScreen(), routes: [
            GoRoute(path: 'hiring-requests', builder: (_, _) => const HiringRequestsScreen(), routes: [
              GoRoute(path: 'new', builder: (_, _) => const HiringRequestFormScreen()),
              GoRoute(path: ':id', builder: (_, s) => HiringRequestDetailScreen(id: _id(s)), routes: [
                GoRoute(path: 'edit', builder: (_, s) => HiringRequestFormScreen(id: _id(s))),
              ]),
            ]),
            GoRoute(path: 'jobs', builder: (_, _) => const JobsManageScreen(), routes: [
              GoRoute(
                path: 'new',
                builder: (_, s) => JobFormScreen(requestId: int.tryParse(s.uri.queryParameters['requestId'] ?? '')),
              ),
              GoRoute(path: ':id', builder: (_, s) => JobManageScreen(id: _id(s)), routes: [
                GoRoute(path: 'edit', builder: (_, s) => JobFormScreen(id: _id(s))),
              ]),
            ]),
            GoRoute(path: 'applications', builder: (_, s) => ApplicationsScreen(jobId: int.tryParse(s.uri.queryParameters['jobId'] ?? '')), routes: [
              GoRoute(path: ':id', builder: (_, s) => ApplicationDetailScreen(id: _id(s))),
            ]),
            GoRoute(path: 'interviews', builder: (_, _) => const InterviewsScreen(), routes: [
              GoRoute(path: ':id', builder: (_, s) => InterviewDetailScreen(id: _id(s))),
            ]),
            GoRoute(path: 'training', builder: (_, _) => const TrainingScreen(), routes: [
              GoRoute(
                path: 'plans/new',
                builder: (_, s) => TrainingPlanFormScreen(
                  applicationId: int.tryParse(s.uri.queryParameters['applicationId'] ?? ''),
                  hiringRequestId: int.tryParse(s.uri.queryParameters['hiringRequestId'] ?? ''),
                ),
              ),
              GoRoute(path: 'plans/:id', builder: (_, s) => TrainingPlanDetailScreen(id: _id(s))),
              GoRoute(path: 'plans/:id/edit', builder: (_, s) => TrainingPlanFormScreen(id: _id(s))),
            ]),
            GoRoute(path: 'reports', builder: (_, _) => const ReportsScreen()),
          ]),

          // ---------------------------------------------------------- admin
          GoRoute(path: '/admin', builder: (_, _) => const AdminHomeScreen(), routes: [
            GoRoute(path: 'users', builder: (_, _) => const HrUsersScreen()),
            GoRoute(path: 'departments', builder: (_, _) => const DepartmentsScreen()),
            GoRoute(path: 'settings', builder: (_, _) => const SettingsScreen()),
            GoRoute(path: 'audit', builder: (_, _) => const AuditLogScreen()),
            GoRoute(path: 'reports', builder: (_, _) => const ReportsScreen()),
          ]),
        ],
      ),
    ],
  );
});
