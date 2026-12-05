import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../theme/app_colors.dart';

/// Formatting and human labels for API enum values.
class Fmt {
  Fmt._();

  static String date(DateTime? d) => d == null ? '—' : DateFormat.yMMMd().format(d);
  static String dateTime(DateTime? d) => d == null ? '—' : DateFormat.yMMMd().add_jm().format(d);
  static String time(DateTime? d) => d == null ? '—' : DateFormat.jm().format(d);
  static String dayLabel(DateTime d) => DateFormat('EEE d MMM').format(d);
  static String isoDate(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

  static String relative(DateTime d) {
    final diff = DateTime.now().difference(d);
    if (diff.isNegative) {
      final ahead = d.difference(DateTime.now());
      if (ahead.inDays >= 1) return 'in ${ahead.inDays} day${ahead.inDays == 1 ? '' : 's'}';
      if (ahead.inHours >= 1) return 'in ${ahead.inHours} h';
      return 'soon';
    }
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours} h ago';
    if (diff.inDays < 7) return '${diff.inDays} d ago';
    return date(d);
  }

  static String salary(double? min, double? max, String? currency) {
    if (min == null && max == null) return 'Not disclosed';
    final f = NumberFormat.compact();
    final c = currency ?? '';
    if (min != null && max != null) return '${f.format(min)}–${f.format(max)} $c'.trim();
    return '${f.format(min ?? max)} $c'.trim();
  }

  static String fileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }

  /// "TechnicalInterview" → "Technical interview", "FullTime" → "Full time", "OnSite" → "On-site".
  static String enumLabel(String v) {
    const special = {
      'OnSite': 'On-site',
      'HrInterview': 'HR interview',
      'Hr': 'HR',
      'InPerson': 'In person',
      'NotConfigured': 'Not configured',
      'AcceptedByProvider': 'Accepted by provider',
      'InReview': 'In review',
      'ChangesRequested': 'Changes requested',
      'StrongHire': 'Strong hire',
      'StrongNoHire': 'Strong no hire',
      'NoHire': 'No hire',
      'HighSchool': 'High school',
    };
    if (special.containsKey(v)) return special[v]!;
    final spaced = v.replaceAllMapped(RegExp(r'(?<=[a-z])(?=[A-Z])'), (_) => ' ');
    if (spaced.isEmpty) return v;
    return spaced[0] + spaced.substring(1).toLowerCase();
  }
}

/// Semantic colour for a status / stage value.
Color statusColor(String status) => switch (status) {
      'Approved' || 'Published' || 'Hired' || 'Accepted' || 'Completed' || 'Parsed' || 'AcceptedByProvider' =>
        AppColors.success,
      'InReview' || 'Pending' || 'Scheduled' || 'Sent' || 'InProgress' || 'Offer' => AppColors.blue,
      'ChangesRequested' || 'Unpublished' || 'Planned' || 'NotConfigured' => AppColors.warning,
      'Rejected' || 'Cancelled' || 'Declined' || 'Failed' || 'Withdrawn' => AppColors.danger,
      'Shortlisted' || 'FinalEvaluation' || 'HrInterview' || 'TechnicalInterview' || 'ManagerInterview' => AppColors.info,
      _ => AppColors.slate,
    };

const pipelineOrder = [
  'Applied',
  'InitialScreening',
  'UnderReview',
  'Shortlisted',
  'HrInterview',
  'TechnicalInterview',
  'ManagerInterview',
  'FinalEvaluation',
  'Offer',
  'Hired',
  'Rejected',
  'Withdrawn',
];
