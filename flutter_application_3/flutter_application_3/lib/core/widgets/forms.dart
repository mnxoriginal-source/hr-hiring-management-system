import '../i18n/tr.dart';
import 'package:flutter/material.dart';

import '../utils/format.dart';
import 'common.dart';

/// Enum values mirrored from the API (serialized as strings).
class Enums {
  static const employmentType = ['FullTime', 'PartTime', 'Contract', 'Temporary', 'Internship'];
  static const workMode = ['OnSite', 'Remote', 'Hybrid'];
  static const educationLevel = ['None', 'HighSchool', 'Diploma', 'Bachelor', 'Master', 'Doctorate'];
  static const priority = ['Low', 'Medium', 'High', 'Critical'];
  static const hiringRequestStatus = ['Draft', 'InReview', 'ChangesRequested', 'Approved', 'Rejected', 'Cancelled'];
  static const jobStatus = ['Draft', 'Published', 'Unpublished', 'Closed', 'Archived'];
  static const interviewType = ['Hr', 'Technical', 'Manager', 'Other'];
  static const interviewMode = ['Online', 'InPerson', 'Phone'];
  static const interviewStatus = ['Scheduled', 'Completed', 'Cancelled'];
  static const recommendation = ['StrongNoHire', 'NoHire', 'Neutral', 'Hire', 'StrongHire'];
  static const trainingRequirementType = ['Course', 'Certification', 'Skill'];
  static const trainingPlanStatus = ['Planned', 'InProgress', 'Completed', 'Cancelled'];
}

/// Two fields side by side on wide screens, stacked on compact ones.
class FieldRow extends StatelessWidget {
  const FieldRow(this.children, {super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    if (Breakpoints.isCompact(context)) {
      return Column(children: [
        for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 14), children[i]],
      ]);
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(width: 14), Expanded(child: children[i])],
    ]);
  }
}

class Gap extends StatelessWidget {
  const Gap([this.size = 14, Key? key]) : super(key: key);
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox(height: size);
}

class EnumDropdown extends StatelessWidget {
  const EnumDropdown({super.key, required this.label, required this.values, required this.value, required this.onChanged, this.allowEmpty = false, this.emptyLabel = 'Any'});
  final String label;
  final List<String> values;
  final String? value;
  final ValueChanged<String?> onChanged;
  final bool allowEmpty;
  final String emptyLabel;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String?>(
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: tr(label)),
        items: [
          if (allowEmpty) DropdownMenuItem<String?>(value: null, child: Text(tr(emptyLabel))),
          for (final v in values) DropdownMenuItem<String?>(value: v, child: Text(Fmt.enumLabel(v))),
        ],
        onChanged: onChanged,
      );
}

/// A read-only field that opens a date picker.
class DateField extends StatelessWidget {
  const DateField({super.key, required this.label, required this.value, required this.onChanged, this.firstDate, this.lastDate, this.clearable = true});
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final DateTime? firstDate;
  final DateTime? lastDate;
  final bool clearable;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        final d = await showDatePicker(
          context: context,
          initialDate: value ?? now,
          firstDate: firstDate ?? DateTime(now.year - 5),
          lastDate: lastDate ?? DateTime(now.year + 5),
        );
        if (d != null) onChanged(d);
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: tr(label),
          suffixIcon: value != null && clearable
              ? IconButton(tooltip: tr('Clear date'), icon: const Icon(Icons.close, size: 18), onPressed: () => onChanged(null))
              : const Icon(Icons.calendar_today_outlined, size: 18),
        ),
        child: Text(value == null ? tr('Not set') : Fmt.date(value)),
      ),
    );
  }
}

/// Editable list of skills with a "required" toggle each.
class SkillsEditor extends StatefulWidget {
  const SkillsEditor({super.key, required this.skills, required this.onChanged});
  final List<Map<String, dynamic>> skills;
  final ValueChanged<List<Map<String, dynamic>>> onChanged;

  @override
  State<SkillsEditor> createState() => _SkillsEditorState();
}

class _SkillsEditorState extends State<SkillsEditor> {
  final _ctl = TextEditingController();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _add() {
    final name = _ctl.text.trim();
    if (name.isEmpty) return;
    if (widget.skills.any((s) => (s['name'] as String).toLowerCase() == name.toLowerCase())) {
      _ctl.clear();
      return;
    }
    widget.onChanged([...widget.skills, {'name': name, 'isRequired': true}]);
    _ctl.clear();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
          child: TextField(
            controller: _ctl,
            decoration: InputDecoration(labelText: tr('Add a skill'), hintText: tr('For example, SQL')),
            onSubmitted: (_) => _add(),
          ),
        ),
        const SizedBox(width: 10),
        OutlinedButton(onPressed: _add, child: Text(tr('Add'))),
      ]),
      const SizedBox(height: 10),
      if (widget.skills.isEmpty)
        Text(tr('No skills yet. Screening scores skills only when the vacancy lists them.'), style: t.bodySmall)
      else
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final s in widget.skills)
            InputChip(
              label: Text('${s['name']}${s['isRequiredtr('] == true ? ')' : ' (nice to have)'}'),
              selected: s['isRequired'] == true,
              tooltip: tr('Tap to switch between required and nice to have'),
              onSelected: (v) => widget.onChanged([
                for (final x in widget.skills) identical(x, s) ? {...x, 'isRequired': v} : x,
              ]),
              onDeleted: () => widget.onChanged(widget.skills.where((x) => !identical(x, s)).toList()),
            ),
        ]),
    ]);
  }
}

String? positiveInt(String? v, {int min = 0, int max = 1 << 30}) {
  final n = int.tryParse((v ?? '').trim());
  if (n == null) return tr('Enter a whole number');
  if (n < min || n > max) return tr('Enter a number from {0} to {1}', [min, max]);
  return null;
}

String? optionalMoney(String? v) {
  if (v == null || v.trim().isEmpty) return null;
  final n = double.tryParse(v.trim());
  if (n == null || n < 0) return tr('Enter an amount, or leave it empty');
  return null;
}

double? parseMoney(String v) => v.trim().isEmpty ? null : double.tryParse(v.trim());
String? emptyToNull(String v) => v.trim().isEmpty ? null : v.trim();

/// Dates are sent as UTC midnight so the server stores the calendar date chosen.
String? isoDay(DateTime? d) => d == null ? null : DateTime.utc(d.year, d.month, d.day).toIso8601String();
