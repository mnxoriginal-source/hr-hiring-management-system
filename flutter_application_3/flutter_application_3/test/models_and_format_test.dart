import 'package:flutter_application_3/core/utils/format.dart';
import 'package:flutter_application_3/core/widgets/forms.dart';
import 'package:flutter_application_3/features/auth/auth_screens.dart';
import 'package:flutter_application_3/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('models', () {
    test('paged results and nested models parse from the API JSON', () {
      final p = Paged.fromJson({
        'items': [
          {
            'id': 7,
            'title': 'Backend developer',
            'departmentName': 'Engineering',
            'status': 'Published',
            'skills': ['C#', 'SQL'],
            'salaryMin': 1000,
            'isSaved': true,
          }
        ],
        'page': 2,
        'pageSize': 10,
        'totalCount': 25,
      }, JobSummary.new);
      expect(p.items.single.id, 7);
      expect(p.items.single.skills, ['C#', 'SQL']);
      expect(p.items.single.salaryMin, 1000.0);
      expect(p.items.single.salaryMax, isNull);
      expect(p.items.single.isSaved, isTrue);
      expect(p.totalPages, 3);
      expect(p.hasMore, isTrue);
    });

    test('missing values fall back safely instead of throwing', () {
      const j = JobSummary({});
      expect(j.title, '');
      expect(j.skills, isEmpty);
      expect(j.applicationCount, 0);
      expect(j.applicationDeadline, isNull);
    });

    test('user permissions and initials', () {
      const u = UserInfo({
        'fullName': 'Sara Al Mansour',
        'role': 'HR',
        'permissions': [Permissions.reviewOD]
      });
      expect(u.isHr, isTrue);
      expect(u.has(Permissions.reviewOD), isTrue);
      expect(u.has(Permissions.finalApprove), isFalse);
      expect(u.initials, 'SM');
    });

    test('application detail exposes screening explanation', () {
      const a = ApplicationDetail({
        'stage': 'Shortlisted',
        'latestScreening': {
          'overallScore': 72.5,
          'criteria': [
            {'name': 'Skills', 'score': 80, 'weight': 50, 'explanation': 'Matched 4 of 5 required skills.'}
          ],
          'missingSkills': ['Docker'],
        },
        'allowedTransitions': ['HrInterview', 'Rejected'],
      });
      expect(a.latestScreening!.overallScore, 72.5);
      expect(a.latestScreening!.criteria.single.explanation, contains('4 of 5'));
      expect(a.allowedTransitions, contains('Rejected'));
      expect(a.offer, isNull);
    });
  });

  group('formatting', () {
    test('enum labels read as sentence case', () {
      expect(Fmt.enumLabel('InitialScreening'), 'Initial screening');
      expect(Fmt.enumLabel('Applied'), 'Applied');
    });

    test('file sizes', () {
      expect(Fmt.fileSize(512), contains('B'));
      expect(Fmt.fileSize(2 * 1024 * 1024), contains('MB'));
    });

    test('pipeline order puts terminal stages last', () {
      expect(pipelineOrder.first, 'Applied');
      expect(pipelineOrder.indexOf('Hired'), greaterThan(pipelineOrder.indexOf('Offer')));
    });
  });

  group('form helpers and validators', () {
    test('required and email', () {
      expect(requiredValidator(' '), isNotNull);
      expect(requiredValidator('x'), isNull);
      expect(emailValidator('not-an-email'), isNotNull);
      expect(emailValidator('a@b.co'), isNull);
    });

    test('password policy rejects weak passwords', () {
      expect(passwordValidator('short'), isNotNull);
      expect(passwordValidator('alllowercase1!'), isNotNull);
      expect(passwordValidator('Str0ng!Passw0rd'), isNull);
    });

    test('numbers and money', () {
      expect(positiveInt('3', min: 1, max: 5), isNull);
      expect(positiveInt('0', min: 1), isNotNull);
      expect(positiveInt('abc'), isNotNull);
      expect(optionalMoney(''), isNull);
      expect(optionalMoney('-4'), isNotNull);
      expect(parseMoney(' 1500 '), 1500);
      expect(emptyToNull('  '), isNull);
    });

    test('dates are sent as the chosen calendar day in UTC', () {
      expect(isoDay(DateTime(2027, 3, 9, 23, 30)), '2027-03-09T00:00:00.000Z');
      expect(isoDay(null), isNull);
    });
  });
}
