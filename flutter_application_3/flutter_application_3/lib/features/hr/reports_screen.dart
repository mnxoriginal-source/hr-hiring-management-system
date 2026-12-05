import '../../core/i18n/tr.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/utils/file_saver.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/forms.dart';
import '../../models/models.dart';
import '../public/job_board_screens.dart' show departmentsProvider;

typedef ReportParams = ({String type, DateTime? from, DateTime? to, int? departmentId});

const reportTypes = {
  'Pipeline': 'Applicant pipeline',
  'HiringRequests': 'Hiring requests',
  'Interviews': 'Interviews',
  'Hires': 'Hires',
  'Training': 'Training plans',
  'Jobs': 'Vacancies',
};

Map<String, dynamic> _query(ReportParams p) => {
      'type': p.type,
      'from': p.from == null ? null : Fmt.isoDate(p.from!),
      'to': p.to == null ? null : Fmt.isoDate(p.to!),
      'departmentId': p.departmentId,
    };

final reportProvider = FutureProvider.autoDispose.family<ReportData, ReportParams>(
    (ref, p) async => ReportData(await ref.read(apiClientProvider).getMap('/api/reports', query: _query(p))));

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});
  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  String _type = 'Pipeline';
  DateTime? _from = DateTime.now().subtract(const Duration(days: 90));
  DateTime? _to = DateTime.now();
  int? _dept;

  ReportParams get _params => (type: _type, from: _from, to: _to, departmentId: _dept);

  Future<void> _export(String format) async {
    final api = ref.read(apiClientProvider);
    await runAction(context, () async {
      final f = await api.download('/api/reports/export', query: {..._query(_params), 'format': format});
      final saved = await saveBytes(f.bytes, f.fileName, f.contentType);
      if (!saved) throw Exception(tr('The file was not saved.'));
    }, success: format == tr('Pdf') ? tr('PDF ready') : tr('Excel file ready'));
  }

  @override
  Widget build(BuildContext context) {
    final depts = ref.watch(departmentsProvider).value ?? const <Department>[];
    final data = ref.watch(reportProvider(_params));
    final t = Theme.of(context).textTheme;
    return PageBody(maxWidth: 1400, children: [
      PageHeader(
        title: tr('Reports'),
        subtitle: tr('The table, the PDF and the Excel file are built from the same query.'),
        actions: [
          BusyButton(label: tr('Export Excel'), icon: Icons.table_chart_outlined, outlined: true, onPressed: () => _export(tr('Excel'))),
          BusyButton(label: tr('Export PDF'), icon: Icons.picture_as_pdf_outlined, onPressed: () => _export(tr('Pdf'))),
        ],
      ),
      Wrap(spacing: 10, runSpacing: 10, children: [
        SizedBox(
          width: 220,
          child: DropdownButtonFormField<String>(
            initialValue: _type,
            decoration: InputDecoration(labelText: tr('Report')),
            items: [for (final e in reportTypes.entries) DropdownMenuItem(value: e.key, child: Text(tr(e.value)))],
            onChanged: (v) => setState(() => _type = v!),
          ),
        ),
        SizedBox(width: 180, child: DateField(label: tr('From'), value: _from, onChanged: (d) => setState(() => _from = d))),
        SizedBox(width: 180, child: DateField(label: tr('To'), value: _to, onChanged: (d) => setState(() => _to = d))),
        SizedBox(
          width: 220,
          child: DropdownButtonFormField<int?>(
            initialValue: _dept,
            isExpanded: true,
            decoration: InputDecoration(labelText: tr('Department')),
            items: [
              DropdownMenuItem<int?>(value: null, child: Text(tr('All departments'))),
              for (final d in depts) DropdownMenuItem<int?>(value: d.id, child: Text(d.name)),
            ],
            onChanged: (v) => setState(() => _dept = v),
          ),
        ),
      ]),
      const SizedBox(height: 16),
      AsyncBody<ReportData>(
        value: data,
        onRetry: () => ref.invalidate(reportProvider(_params)),
        builder: (r) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (r.summary.isNotEmpty) ...[
            ResponsiveGrid(minItemWidth: 170, children: [
              for (final s in r.summary) StatTile(label: s.label, value: s.value == s.value.roundToDouble() ? s.value.toStringAsFixed(0) : s.value.toStringAsFixed(1)),
            ]),
            const SizedBox(height: 16),
          ],
          SectionCard(
            title: r.title,
            trailing: Text(tr('{0} rows', [r.rows.length]), style: t.bodySmall),
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(r.subtitle, style: t.bodySmall),
              const SizedBox(height: 8),
              if (r.rows.isEmpty)
                EmptyState(icon: Icons.insert_chart_outlined, title: tr('No rows for these filters'), message: tr('Widen the date range or choose all departments.'))
              else
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    headingTextStyle: t.labelLarge,
                    dataTextStyle: t.bodySmall?.copyWith(color: t.bodyMedium?.color),
                    columnSpacing: 28,
                    columns: [for (final c in r.columns) DataColumn(label: Text(c))],
                    rows: [
                      for (final row in r.rows.take(500))
                        DataRow(cells: [for (final c in row) DataCell(ConstrainedBox(constraints: const BoxConstraints(maxWidth: 260), child: Text(c, overflow: TextOverflow.ellipsis)))]),
                    ],
                  ),
                ),
              if (r.rows.length > 500)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(tr('Showing the first 500 rows. The exports contain all {0}.', [r.rows.length]), style: t.bodySmall),
                ),
            ]),
          ),
        ]),
      ),
    ]);
  }
}
