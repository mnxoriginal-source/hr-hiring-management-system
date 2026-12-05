import '../core/i18n/tr.dart';
import 'json_model.dart';

export 'json_model.dart';

// ---------------------------------------------------------------- identity

class Roles {
  static const admin = 'Admin';
  static const hr = 'HR';
  static const candidate = 'Candidate';
}

class Permissions {
  static const reviewOD = 'HiringRequests.ReviewOD';
  static const reviewTraining = 'HiringRequests.ReviewTraining';
  static const finalApprove = 'HiringRequests.FinalApprove';
  static const all = [reviewOD, reviewTraining, finalApprove];

  static String label(String p) => switch (p) {
        reviewOD => tr('OD review'),
        reviewTraining => tr('Training review'),
        finalApprove => tr('Final approval'),
        _ => p,
      };
}

class UserInfo extends JsonModel {
  const UserInfo(super.raw);
  int get id => i('id');
  String get fullName => s('fullName');
  String get email => s('email');
  String get role => s('role');
  List<String> get permissions => strs('permissions');
  bool get mustChangePassword => b('mustChangePassword');
  String? get position => sn('position');
  String? get departmentName => sn('departmentName');

  bool get isAdmin => role == Roles.admin;
  bool get isHr => role == Roles.hr;
  bool get isCandidate => role == Roles.candidate;
  bool has(String permission) => permissions.contains(permission);
  String get initials {
    final parts = fullName.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    return (parts.first[0] + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
  }
}

class AuthResult extends JsonModel {
  const AuthResult(super.raw);
  String get accessToken => s('accessToken');
  String get refreshToken => s('refreshToken');
  UserInfo get user => UserInfo(obj('user') ?? {});
}

// ---------------------------------------------------------------- admin

class Department extends JsonModel {
  const Department(super.raw);
  int get id => i('id');
  String get name => s('name');
  String? get description => sn('description');
  bool get isActive => b('isActive');
}

class HrUser extends JsonModel {
  const HrUser(super.raw);
  int get id => i('id');
  String get fullName => s('fullName');
  String get email => s('email');
  String? get phone => sn('phone');
  String? get position => sn('position');
  int? get departmentId => inN('departmentId');
  String? get departmentName => sn('departmentName');
  bool get isActive => b('isActive');
  bool get mustChangePassword => b('mustChangePassword');
  List<String> get permissions => strs('permissions');
  DateTime? get lastLoginAt => dt('lastLoginAt');
  DateTime get createdAt => dtReq('createdAt');
}

class LookupUser extends JsonModel {
  const LookupUser(super.raw);
  int get id => i('id');
  String get fullName => s('fullName');
  String get email => s('email');
  String? get position => sn('position');
}

class AuditLog extends JsonModel {
  const AuditLog(super.raw);
  int get id => i('id');
  String? get userEmail => sn('userEmail');
  String get action => s('action');
  String? get entityType => sn('entityType');
  String? get entityId => sn('entityId');
  String? get details => sn('details');
  String? get ipAddress => sn('ipAddress');
  DateTime get createdAt => dtReq('createdAt');
}

class ApprovalStage extends JsonModel {
  const ApprovalStage(super.raw);
  int get id => i('id');
  String get code => s('code');
  String get name => s('name');
  int get sortOrder => i('sortOrder');
  String get requiredPermission => s('requiredPermission');
  bool get isActive => b('isActive');
}

class AppNotification extends JsonModel {
  const AppNotification(super.raw);
  int get id => i('id');
  String get type => s('type');
  String get title => s('title');
  String get message => s('message');
  String? get link => sn('link');
  bool get isRead => b('isRead');
  DateTime get createdAt => dtReq('createdAt');
}

// ---------------------------------------------------------------- hiring requests

class Skill extends JsonModel {
  const Skill(super.raw);
  String get name => s('name');
  bool get isRequired => b('isRequired');
}

class HiringRequestItem extends JsonModel {
  const HiringRequestItem(super.raw);
  int get id => i('id');
  String get title => s('title');
  String get departmentName => s('departmentName');
  int get headcount => i('headcount');
  String get priority => s('priority');
  String get status => s('status');
  String? get currentStageName => sn('currentStageName');
  String get createdByName => s('createdByName');
  DateTime get createdAt => dtReq('createdAt');
  DateTime? get expectedHireDate => dt('expectedHireDate');
  bool get canReview => b('canReview');
}

class Approval extends JsonModel {
  const Approval(super.raw);
  String get stageCode => s('stageCode');
  String get stageName => s('stageName');
  String get reviewerName => s('reviewerName');
  String get decision => s('decision');
  String? get comments => sn('comments');
  DateTime get createdAt => dtReq('createdAt');
}

class TrainingRequirement extends JsonModel {
  const TrainingRequirement(super.raw);
  String get title => s('title');
  String get type => s('type');
  String? get description => sn('description');
  int? get durationHours => inN('durationHours');
  bool get isMandatory => b('isMandatory');
}

class HiringRequest extends JsonModel {
  const HiringRequest(super.raw);
  int get id => i('id');
  String get title => s('title');
  int get departmentId => i('departmentId');
  String get departmentName => s('departmentName');
  int get headcount => i('headcount');
  String get employmentType => s('employmentType');
  String get workMode => s('workMode');
  String get location => s('location');
  String get description => s('description');
  String? get responsibilities => sn('responsibilities');
  String? get qualifications => sn('qualifications');
  int get minExperienceYears => i('minExperienceYears');
  String get educationLevel => s('educationLevel');
  double? get salaryMin => dn('salaryMin');
  double? get salaryMax => dn('salaryMax');
  String? get currency => sn('currency');
  String get priority => s('priority');
  String get reason => s('reason');
  DateTime? get expectedHireDate => dt('expectedHireDate');
  String get status => s('status');
  String? get currentStageCode => sn('currentStageCode');
  String? get currentStageName => sn('currentStageName');
  String get createdByName => s('createdByName');
  DateTime get createdAt => dtReq('createdAt');
  DateTime? get submittedAt => dt('submittedAt');
  List<Skill> get skills => list('skills', Skill.new);
  List<Approval> get approvals => list('approvals', Approval.new);
  List<TrainingRequirement> get trainingRequirements => list('trainingRequirements', TrainingRequirement.new);
  List<JobSummary> get jobs => list('jobs', JobSummary.new);
  List<ApprovalStage> get stages => list('stages', ApprovalStage.new);
  int get remainingHeadcount => i('remainingHeadcount');
  bool get canEdit => b('canEdit');
  bool get canSubmit => b('canSubmit');
  bool get canReview => b('canReview');
  bool get canCancel => b('canCancel');
  bool get canCreateJob => b('canCreateJob');
}

// ---------------------------------------------------------------- jobs

class JobSummary extends JsonModel {
  const JobSummary(super.raw);
  int get id => i('id');
  String get title => s('title');
  String get departmentName => s('departmentName');
  String get location => s('location');
  String get employmentType => s('employmentType');
  String get workMode => s('workMode');
  String get status => s('status');
  DateTime? get applicationDeadline => dt('applicationDeadline');
  DateTime? get publishedAt => dt('publishedAt');
  int get openings => i('openings');
  int get applicationCount => i('applicationCount');
  bool get isAcceptingApplications => b('isAcceptingApplications');
  bool get isSaved => b('isSaved');
  double? get salaryMin => dn('salaryMin');
  double? get salaryMax => dn('salaryMax');
  String? get currency => sn('currency');
  List<String> get skills => strs('skills');
}

class Job extends JsonModel {
  const Job(super.raw);
  int get id => i('id');
  String get title => s('title');
  int get departmentId => i('departmentId');
  String get departmentName => s('departmentName');
  String get description => s('description');
  String? get responsibilities => sn('responsibilities');
  String? get qualifications => sn('qualifications');
  int get minExperienceYears => i('minExperienceYears');
  String get educationLevel => s('educationLevel');
  String get employmentType => s('employmentType');
  String get workMode => s('workMode');
  String get location => s('location');
  double? get salaryMin => dn('salaryMin');
  double? get salaryMax => dn('salaryMax');
  String? get currency => sn('currency');
  int get openings => i('openings');
  DateTime? get applicationDeadline => dt('applicationDeadline');
  String get status => s('status');
  DateTime? get publishedAt => dt('publishedAt');
  List<Skill> get skills => list('skills', Skill.new);
  List<String> get requiredCertifications => strs('requiredCertifications');
  bool get isAcceptingApplications => b('isAcceptingApplications');
  bool get isSaved => b('isSaved');
  int? get myApplicationId => inN('myApplicationId');
  int? get hiringRequestId => inN('hiringRequestId');
  String? get hiringRequestTitle => sn('hiringRequestTitle');
  List<String> get pipelineStages => strs('pipelineStages');
  int? get applicationCount => inN('applicationCount');
  int? get hiredCount => inN('hiredCount');
}

class PipelineCard extends JsonModel {
  const PipelineCard(super.raw);
  int get applicationId => i('applicationId');
  String get candidateName => s('candidateName');
  DateTime get appliedAt => dtReq('appliedAt');
  DateTime get stageChangedAt => dtReq('stageChangedAt');
  double? get screeningScore => dn('screeningScore');
  int get interviewCount => i('interviewCount');
}

class PipelineColumn extends JsonModel {
  const PipelineColumn(super.raw);
  String get stage => s('stage');
  int get count => i('count');
  List<PipelineCard> get cards => list('cards', PipelineCard.new);
}

// ---------------------------------------------------------------- candidates & CVs

class CvDocument extends JsonModel {
  const CvDocument(super.raw);
  int get id => i('id');
  String get fileName => s('fileName');
  int get sizeBytes => i('sizeBytes');
  DateTime get uploadedAt => dtReq('uploadedAt');
  bool get isCurrent => b('isCurrent');
  String get parseStatus => s('parseStatus');
  String? get parseError => sn('parseError');
}

class CvParsed extends JsonModel {
  const CvParsed(super.raw);
  List<String> get skills => strs('skills');
  String? get highestEducation => sn('highestEducation');
  List<String> get educationEntries => strs('educationEntries');
  double? get yearsOfExperience => dn('yearsOfExperience');
  List<String> get experienceEntries => strs('experienceEntries');
  List<String> get certifications => strs('certifications');
  List<String> get languages => strs('languages');
  List<String> get projects => strs('projects');
  List<String> get emails => strs('emails');
  List<String> get phones => strs('phones');
  List<String> get links => strs('links');
}

class CvDetails extends JsonModel {
  const CvDetails(super.raw);
  CvDocument get document => CvDocument(obj('document') ?? {});
  CvParsed? get parsed => obj('parsed') == null ? null : CvParsed(obj('parsed')!);
  String? get correctedByName => sn('correctedByName');
  String? get textPreview => sn('textPreview');
}

class CandidateProfile extends JsonModel {
  const CandidateProfile(super.raw);
  int get userId => i('userId');
  String get fullName => s('fullName');
  String get email => s('email');
  String? get phone => sn('phone');
  String? get address => sn('address');
  String? get city => sn('city');
  String? get country => sn('country');
  String? get headline => sn('headline');
  String? get summary => sn('summary');
  String? get linkedInUrl => sn('linkedInUrl');
  String? get portfolioUrl => sn('portfolioUrl');
  List<String> get skills => strs('skills');
  List<Map<String, dynamic>> get educations => list('educations', (m) => m);
  List<Map<String, dynamic>> get experiences => list('experiences', (m) => m);
  List<Map<String, dynamic>> get certifications => list('certifications', (m) => m);
  List<Map<String, dynamic>> get languages => list('languages', (m) => m);
  CvDocument? get currentCv => obj('currentCv') == null ? null : CvDocument(obj('currentCv')!);
  int get completionPercent => i('completionPercent');
  List<String> get missingSections => strs('missingSections');
}

// ---------------------------------------------------------------- applications

class ApplicationItem extends JsonModel {
  const ApplicationItem(super.raw);
  int get id => i('id');
  int get jobId => i('jobId');
  String get jobTitle => s('jobTitle');
  String get departmentName => s('departmentName');
  int get candidateId => i('candidateId');
  String get candidateName => s('candidateName');
  String get candidateEmail => s('candidateEmail');
  String get stage => s('stage');
  DateTime get appliedAt => dtReq('appliedAt');
  DateTime get stageChangedAt => dtReq('stageChangedAt');
  double? get screeningScore => dn('screeningScore');
  bool get hasCv => b('hasCv');
}

class StageHistory extends JsonModel {
  const StageHistory(super.raw);
  String? get fromStage => sn('fromStage');
  String get toStage => s('toStage');
  String? get changedByName => sn('changedByName');
  DateTime get changedAt => dtReq('changedAt');
  String? get internalNote => sn('internalNote');
  String? get reason => sn('reason');
  String? get candidateMessage => sn('candidateMessage');
}

class ScreeningCriterion extends JsonModel {
  const ScreeningCriterion(super.raw);
  String get name => s('name');
  double get score => d('score');
  int get weight => i('weight');
  String get explanation => s('explanation');
}

class Screening extends JsonModel {
  const Screening(super.raw);
  int get id => i('id');
  DateTime get createdAt => dtReq('createdAt');
  String? get runByName => sn('runByName');
  String get engineVersion => s('engineVersion');
  double get overallScore => d('overallScore');
  List<String> get matchedSkills => strs('matchedSkills');
  List<String> get missingSkills => strs('missingSkills');
  List<ScreeningCriterion> get criteria => list('criteria', ScreeningCriterion.new);
  bool get reviewed => b('reviewed');
  String? get reviewedByName => sn('reviewedByName');
  String? get reviewNote => sn('reviewNote');
}

class Offer extends JsonModel {
  const Offer(super.raw);
  int get id => i('id');
  double? get salaryAmount => dn('salaryAmount');
  String? get currency => sn('currency');
  DateTime? get startDate => dt('startDate');
  String? get message => sn('message');
  String get status => s('status');
  DateTime get createdAt => dtReq('createdAt');
  DateTime? get respondedAt => dt('respondedAt');
  String? get candidateResponseNote => sn('candidateResponseNote');
}

class ApplicationDetail extends JsonModel {
  const ApplicationDetail(super.raw);
  int get id => i('id');
  int get jobId => i('jobId');
  String get jobTitle => s('jobTitle');
  String get departmentName => s('departmentName');
  String get jobStatus => s('jobStatus');
  CandidateProfile get candidate => CandidateProfile(obj('candidate') ?? {});
  String get stage => s('stage');
  DateTime get appliedAt => dtReq('appliedAt');
  String? get coverLetter => sn('coverLetter');
  CvDocument? get cv => obj('cv') == null ? null : CvDocument(obj('cv')!);
  Screening? get latestScreening => obj('latestScreening') == null ? null : Screening(obj('latestScreening')!);
  List<StageHistory> get history => list('history', StageHistory.new);
  List<Interview> get interviews => list('interviews', Interview.new);
  Offer? get offer => obj('offer') == null ? null : Offer(obj('offer')!);
  List<String> get enabledStages => strs('enabledStages');
  List<String> get allowedTransitions => strs('allowedTransitions');
}

class TimelineEntry extends JsonModel {
  const TimelineEntry(super.raw);
  String get label => s('label');
  DateTime get at => dtReq('at');
  String? get message => sn('message');
}

class MyApplication extends JsonModel {
  const MyApplication(super.raw);
  int get id => i('id');
  int get jobId => i('jobId');
  String get jobTitle => s('jobTitle');
  String get departmentName => s('departmentName');
  String get location => s('location');
  String get status => s('status');
  int get progressStep => i('progressStep');
  bool get isClosed => b('isClosed');
  bool get canWithdraw => b('canWithdraw');
  bool get canAttachCv => b('canAttachCv');
  DateTime get appliedAt => dtReq('appliedAt');
  DateTime get lastUpdatedAt => dtReq('lastUpdatedAt');
  CvDocument? get cv => obj('cv') == null ? null : CvDocument(obj('cv')!);
  Offer? get offer => obj('offer') == null ? null : Offer(obj('offer')!);
  List<TimelineEntry> get timeline => list('timeline', TimelineEntry.new);
  List<CandidateInterview> get interviews => list('interviews', CandidateInterview.new);
}

// ---------------------------------------------------------------- interviews

class Interviewer extends JsonModel {
  const Interviewer(super.raw);
  int get id => i('id');
  String get fullName => s('fullName');
  bool get hasSubmitted => b('hasSubmitted');
}

class Evaluation extends JsonModel {
  const Evaluation(super.raw);
  int get interviewerId => i('interviewerId');
  String get interviewerName => s('interviewerName');
  int get technicalScore => i('technicalScore');
  int get communicationScore => i('communicationScore');
  int get problemSolvingScore => i('problemSolvingScore');
  int get experienceScore => i('experienceScore');
  int get jobSuitabilityScore => i('jobSuitabilityScore');
  double get overallScore => d('overallScore');
  String get recommendation => s('recommendation');
  String? get strengths => sn('strengths');
  String? get concerns => sn('concerns');
  String? get comments => sn('comments');
  DateTime get submittedAt => dtReq('submittedAt');
}

class Interview extends JsonModel {
  const Interview(super.raw);
  int get id => i('id');
  int get applicationId => i('applicationId');
  String get jobTitle => s('jobTitle');
  String get candidateName => s('candidateName');
  String get type => s('type');
  int get round => i('round');
  DateTime get start => dtReq('scheduledStartUtc');
  int get durationMinutes => i('durationMinutes');
  String get timeZoneId => s('timeZoneId');
  String get mode => s('mode');
  String? get meetingLink => sn('meetingLink');
  String? get location => sn('location');
  String? get instructions => sn('instructions');
  String? get internalNotes => sn('internalNotes');
  String get status => s('status');
  int get rescheduleCount => i('rescheduleCount');
  String? get cancelReason => sn('cancelReason');
  List<Interviewer> get interviewers => list('interviewers', Interviewer.new);
  List<Evaluation> get evaluations => list('evaluations', Evaluation.new);
  bool get canEvaluate => b('canEvaluate');
  double? get averageScore => dn('averageScore');
}

class CandidateInterview extends JsonModel {
  const CandidateInterview(super.raw);
  int get id => i('id');
  int get applicationId => i('applicationId');
  String get jobTitle => s('jobTitle');
  String get type => s('type');
  int get round => i('round');
  DateTime get start => dtReq('scheduledStartUtc');
  int get durationMinutes => i('durationMinutes');
  String get timeZoneId => s('timeZoneId');
  String get mode => s('mode');
  String? get meetingLink => sn('meetingLink');
  String? get location => sn('location');
  String? get instructions => sn('instructions');
  String get status => s('status');
}

// ---------------------------------------------------------------- training

class TrainingProgram extends JsonModel {
  const TrainingProgram(super.raw);
  int get id => i('id');
  String get title => s('title');
  String? get description => sn('description');
  String? get provider => sn('provider');
  int? get durationHours => inN('durationHours');
  bool get isCertification => b('isCertification');
  bool get isActive => b('isActive');
}

class TrainingPlanItem extends JsonModel {
  const TrainingPlanItem(super.raw);
  int get id => i('id');
  int? get trainingProgramId => inN('trainingProgramId');
  String? get programTitle => sn('programTitle');
  String get title => s('title');
  bool get isCompleted => b('isCompleted');
  DateTime? get completedAt => dt('completedAt');
  String? get certificateReference => sn('certificateReference');
}

class TrainingPlan extends JsonModel {
  const TrainingPlan(super.raw);
  int get id => i('id');
  String get title => s('title');
  String? get description => sn('description');
  String? get objectives => sn('objectives');
  int? get hiringRequestId => inN('hiringRequestId');
  String? get hiringRequestTitle => sn('hiringRequestTitle');
  int? get applicationId => inN('applicationId');
  String get traineeName => s('traineeName');
  String? get trainerName => sn('trainerName');
  DateTime? get startDate => dt('startDate');
  DateTime? get endDate => dt('endDate');
  String get status => s('status');
  String? get notes => sn('notes');
  int get progressPercent => i('progressPercent');
  List<TrainingPlanItem> get items => list('items', TrainingPlanItem.new);
}

// ---------------------------------------------------------------- dashboards & reports

class ChartPoint extends JsonModel {
  const ChartPoint(super.raw);
  String get label => s('label');
  double get value => d('value');
}

class ReportData extends JsonModel {
  const ReportData(super.raw);
  String get title => s('title');
  String get subtitle => s('subtitle');
  DateTime get generatedAt => dtReq('generatedAt');
  List<String> get columns => strs('columns');
  List<List<String>> get rows =>
      (raw['rows'] as List? ?? const []).map((r) => (r as List).map((c) => c.toString()).toList()).toList();
  List<ChartPoint> get summary => list('summary', ChartPoint.new);
}
