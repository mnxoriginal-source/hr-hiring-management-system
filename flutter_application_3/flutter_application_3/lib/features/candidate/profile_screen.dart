import '../../core/i18n/tr.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/file_saver.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../models/models.dart';
import '../auth/auth_screens.dart' show PasswordField, requiredValidator;
import '../public/job_board_screens.dart' show myCvsProvider;

final myProfileProvider =
    FutureProvider.autoDispose<CandidateProfile>((ref) async => CandidateProfile(await ref.read(apiClientProvider).getMap('/api/candidates/me')));

const educationLevels = ['None', 'HighSchool', 'Diploma', 'Bachelor', 'Master', 'Doctorate'];

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(myProfileProvider);
    return PageBody(
      maxWidth: 1000,
      onRefresh: () async {
        ref.invalidate(myCvsProvider);
        return ref.refresh(myProfileProvider.future);
      },
      children: [
        PageHeader(title: tr('Profile & CV'), subtitle: tr('Recruiters see this profile when you apply. Keep it current.')),
        const CvManager(),
        const SizedBox(height: 16),
        AsyncBody<CandidateProfile>(
          value: profile,
          onRetry: () => ref.invalidate(myProfileProvider),
          builder: (p) => _ProfileForm(key: ValueKey(p.raw.hashCode), profile: p),
        ),
        const SizedBox(height: 24),
        const _DangerZone(),
      ],
    );
  }
}

// ---------------------------------------------------------------- CVs

class CvManager extends ConsumerStatefulWidget {
  const CvManager({super.key});
  @override
  ConsumerState<CvManager> createState() => _CvManagerState();
}

class _CvManagerState extends ConsumerState<CvManager> {
  double? _progress;

  Future<void> _upload() async {
    final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf', 'docx']);
    if (file == null) return;
    final size = file.lengthSync() ?? await file.length();
    if (size != null && size > 5 * 1024 * 1024) {
      if (mounted) showToast(context, tr('This file is larger than 5 MB. Upload a smaller PDF or DOCX.'), error: true);
      return;
    }
    setState(() => _progress = 0);
    try {
      final r = await ref.read(apiClientProvider).upload('/api/candidates/me/cvs', await file.readAsBytes(), file.name,
          onProgress: (p) => setState(() => _progress = p));
      final cv = CvDocument(r);
      if (mounted) {
        showToast(context, cv.parseStatus == 'Parsed' ? tr('CV uploaded and read successfully') : tr('CV uploaded. We could not read its text automatically.'));
      }
    } catch (e) {
      if (mounted) showToast(context, errorMessage(e), error: true);
    } finally {
      if (mounted) setState(() => _progress = null);
      ref.invalidate(myCvsProvider);
      ref.invalidate(myProfileProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cvs = ref.watch(myCvsProvider);
    final api = ref.read(apiClientProvider);
    final t = Theme.of(context).textTheme;
    return SectionCard(
      title: tr('Your CVs'),
      trailing: FilledButton.icon(
        onPressed: _progress != null ? null : _upload,
        icon: const Icon(Icons.upload_file, size: 18),
        label: Text(tr('Upload CV')),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('PDF or DOCX, up to 5 MB. We read the text to suggest skills and experience; you stay in control of your profile.'),
            style: t.bodySmall),
        if (_progress != null) ...[const SizedBox(height: 12), LinearProgressIndicator(value: _progress)],
        const SizedBox(height: 8),
        cvs.when(
          loading: () => const LoadingState(),
          error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(myCvsProvider)),
          data: (list) => list.isEmpty
              ? Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(tr('No CV uploaded yet. Upload one so recruiters can review your experience.')),
                )
              : Column(children: [
                  for (final cv in list)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(cv.fileName.toLowerCase().endsWith('.pdf') ? Icons.picture_as_pdf_outlined : Icons.description_outlined,
                          color: cv.isCurrent ? AppColors.blue : AppColors.slate),
                      title: Text(cv.fileName, overflow: TextOverflow.ellipsis),
                      subtitle: Text([
                        Fmt.fileSize(cv.sizeBytes),
                        'uploaded ${Fmt.date(cv.uploadedAt)}',
                        if (cv.parseStatus == 'Failed') 'text could not be read',
                      ].join(', ')),
                      trailing: Wrap(spacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        if (cv.isCurrent) StatusChip('Approved', label: tr('Current')),
                        PopupMenuButton<String>(
                          tooltip: tr('CV actions'),
                          onSelected: (v) async {
                            switch (v) {
                              case 'current':
                                await runAction(context, () => api.post('/api/candidates/me/cvs/${cv.id}/current'), success: tr('Set as current CV'));
                              case 'view':
                                await showDialog(context: context, builder: (_) => CvDetailsDialog(cvId: cv.id));
                              case 'download':
                                await runAction(context, () async {
                                  final f = await api.download('/api/cvs/${cv.id}/download');
                                  await saveBytes(f.bytes, f.fileName, f.contentType);
                                });
                              case 'delete':
                                if (await confirmAction(context,
                                    title: tr('Delete this CV?'),
                                    message: tr('The file is erased permanently. A CV attached to an open application cannot be deleted.'),
                                    confirmLabel: tr('Delete'),
                                    destructive: true)) {
                                  if (context.mounted) await runAction(context, () => api.delete('/api/candidates/me/cvs/${cv.id}'), success: tr('CV deleted'));
                                }
                            }
                            ref.invalidate(myCvsProvider);
                            ref.invalidate(myProfileProvider);
                          },
                          itemBuilder: (_) => [
                            if (!cv.isCurrent) PopupMenuItem(value: 'current', child: Text(tr('Use as current CV'))),
                            PopupMenuItem(value: 'view', child: Text(tr('See what we extracted'))),
                            PopupMenuItem(value: 'download', child: Text(tr('Download'))),
                            PopupMenuItem(value: 'delete', child: Text(tr('Delete'))),
                          ],
                        ),
                      ]),
                    ),
                ]),
        ),
      ]),
    );
  }
}

/// Shows parsed CV data (owner or HR). HR can correct it.
class CvDetailsDialog extends ConsumerWidget {
  const CvDetailsDialog({super.key, required this.cvId});
  final int cvId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final future = ref.read(apiClientProvider).getMap('/api/cvs/$cvId');
    final t = Theme.of(context).textTheme;
    return AlertDialog(
      title: Text(tr('Extracted from the CV')),
      content: SizedBox(
        width: 560,
        child: FutureBuilder<Map<String, dynamic>>(
          future: future,
          builder: (c, snap) {
            if (snap.hasError) return Text(errorMessage(snap.error!));
            if (!snap.hasData) return const LoadingState();
            final d = CvDetails(snap.data!);
            final p = d.parsed;
            if (p == null) {
              return Text(d.document.parseError ?? tr('No text could be extracted from this file. Recruiters can still open the original.'));
            }
            Widget group(String label, List<String> values) => values.isEmpty
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(tr(label), style: t.labelMedium),
                      const SizedBox(height: 6),
                      Wrap(spacing: 6, runSpacing: 6, children: [for (final v in values) TagChip(v)]),
                    ]),
                  );
            return SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                InfoRow(tr('Experience'), p.yearsOfExperience == null ? tr('Not detected') : tr('{0} years', [p.yearsOfExperience!.toStringAsFixed(1)])),
                InfoRow(tr('Highest education'), p.highestEducation == null ? tr('Not detected') : Fmt.enumLabel(p.highestEducation!)),
                const SizedBox(height: 8),
                group(tr('Skills'), p.skills),
                group(tr('Certifications'), p.certifications),
                group(tr('Languages'), p.languages),
                group(tr('Contact details found'), [...p.emails, ...p.phones]),
                if (d.correctedByName != null) Text(tr('Corrected by {0}', [d.correctedByName]), style: t.bodySmall),
              ]),
            );
          },
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Close')))],
    );
  }
}

// ---------------------------------------------------------------- profile form

class _ProfileForm extends ConsumerStatefulWidget {
  const _ProfileForm({super.key, required this.profile});
  final CandidateProfile profile;
  @override
  ConsumerState<_ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends ConsumerState<_ProfileForm> {
  final _form = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _c;
  late List<String> _skills;
  late List<Map<String, dynamic>> _educations;
  late List<Map<String, dynamic>> _experiences;
  late List<Map<String, dynamic>> _certifications;
  late List<Map<String, dynamic>> _languages;
  final _skillInput = TextEditingController();
  ApiException? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final p = widget.profile;
    _c = {
      'fullName': TextEditingController(text: p.fullName),
      'phone': TextEditingController(text: p.phone),
      'address': TextEditingController(text: p.address),
      'city': TextEditingController(text: p.city),
      'country': TextEditingController(text: p.country),
      'headline': TextEditingController(text: p.headline),
      'summary': TextEditingController(text: p.summary),
      'linkedInUrl': TextEditingController(text: p.linkedInUrl),
      'portfolioUrl': TextEditingController(text: p.portfolioUrl),
    };
    _skills = [...p.skills];
    _educations = [...p.educations];
    _experiences = [...p.experiences];
    _certifications = [...p.certifications];
    _languages = [...p.languages];
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    _skillInput.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? v(String k) => _c[k]!.text.trim().isEmpty ? null : _c[k]!.text.trim();
    try {
      await ref.read(apiClientProvider).putMap('/api/candidates/me', {
        'fullName': _c['fullName']!.text.trim(),
        'phone': v('phone'),
        'address': v('address'),
        'city': v('city'),
        'country': v('country'),
        'headline': v('headline'),
        'summary': v('summary'),
        'linkedInUrl': v('linkedInUrl'),
        'portfolioUrl': v('portfolioUrl'),
        'skills': _skills,
        'educations': _educations,
        'experiences': _experiences,
        'certifications': _certifications,
        'languages': _languages,
      });
      if (mounted) showToast(context, tr('Profile saved'));
      ref.invalidate(myProfileProvider);
      ref.read(sessionProvider.notifier).reloadUser();
    } on ApiException catch (e) {
      setState(() => _error = e);
      _form.currentState!.validate();
      if (mounted) showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(String key, String label, {int maxLines = 1, TextInputType? type, bool required = false, String? hint}) => TextFormField(
        controller: _c[key],
        maxLines: maxLines,
        keyboardType: type,
        decoration: InputDecoration(labelText: tr(label), hintText: hint, alignLabelWithHint: maxLines > 1),
        validator: (v) => (required && (v == null || v.trim().isEmpty)) ? tr('Required') : _error?.fieldError(key),
      );

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    final t = Theme.of(context).textTheme;
    final cols = Breakpoints.isCompact(context) ? 1 : 2;
    Widget grid(List<Widget> children) => cols == 1
        ? Column(children: [for (final c in children) Padding(padding: const EdgeInsets.only(bottom: 14), child: c)])
        : Wrap(spacing: 14, runSpacing: 14, children: [
            for (final c in children) LayoutBuilder(builder: (ctx, _) => SizedBox(width: 440, child: c)),
          ]);

    return Form(
      key: _form,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SectionCard(
          title: tr('About you'),
          trailing: Text(tr('{0}% complete', [p.completionPercent]), style: t.labelMedium?.copyWith(color: AppColors.teal)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            grid([
              _field('fullName', tr('Full name'), required: true),
              TextFormField(initialValue: p.email, enabled: false, decoration: InputDecoration(labelText: tr('Email'))),
              _field('phone', 'Phone', type: TextInputType.phone),
              _field('headline', tr('Headline'), hint: tr('e.g. Backend developer, 5 years in fintech')),
              _field('city', tr('City')),
              _field('country', tr('Country')),
              _field('linkedInUrl', tr('LinkedIn URL'), type: TextInputType.url),
              _field('portfolioUrl', tr('Portfolio URL'), type: TextInputType.url),
            ]),
            const SizedBox(height: 14),
            _field('address', tr('Address')),
            const SizedBox(height: 14),
            _field('summary', tr('Professional summary'), maxLines: 4),
          ]),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: tr('Skills'),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final s in _skills) InputChip(label: Text(s), onDeleted: () => setState(() => _skills.remove(s))),
            ]),
            const SizedBox(height: 10),
            TextField(
              controller: _skillInput,
              decoration: InputDecoration(hintText: tr('Add a skill and press Enter'), prefixIcon: Icon(Icons.add)),
              onSubmitted: (v) {
                final s = v.trim();
                if (s.isNotEmpty && !_skills.any((x) => x.toLowerCase() == s.toLowerCase()) && _skills.length < 50) {
                  setState(() => _skills.add(s));
                }
                _skillInput.clear();
              },
            ),
          ]),
        ),
        const SizedBox(height: 16),
        _EntryList(
          title: tr('Experience'),
          items: _experiences,
          describe: (e) => '${e['title']} at ${e['company']}',
          detail: (e) =>
              '${Fmt.date(DateTime.tryParse('${e['startDate']}'))} to ${e['isCurrenttr('] == true ? ')presenttr(' : Fmt.date(DateTime.tryParse(')${e['endDate']}'))}',
          edit: (e) => _experienceDialog(context, e),
          onChanged: (l) => setState(() => _experiences = l),
        ),
        const SizedBox(height: 16),
        _EntryList(
          title: tr('Education'),
          items: _educations,
          describe: (e) => '${e['degree']}, ${e['institution']}',
          detail: (e) => [Fmt.enumLabel('${e['level']}'), if (e['endYear'] != null) '${e['endYear']}'].join(', '),
          edit: (e) => _educationDialog(context, e),
          onChanged: (l) => setState(() => _educations = l),
        ),
        const SizedBox(height: 16),
        _EntryList(
          title: tr('Certifications'),
          items: _certifications,
          describe: (e) => '${e['name']}',
          detail: (e) => [if (e['issuer'] != null) '${e['issuer']}', if (e['year'] != null) '${e['year']}'].join(', '),
          edit: (e) => _simpleDialog(context, 'Certification', e, [('name', 'Name', true), ('issuer', 'Issuer', false), ('year', 'Year', false)]),
          onChanged: (l) => setState(() => _certifications = l),
        ),
        const SizedBox(height: 16),
        _EntryList(
          title: tr('Languages'),
          items: _languages,
          describe: (e) => '${e['name']}',
          detail: (e) => '${e['proficiency'] ?? ''}',
          edit: (e) => _simpleDialog(context, 'Language', e, [('name', 'Language', true), ('proficiency', 'Proficiency', false)]),
          onChanged: (l) => setState(() => _languages = l),
        ),
        const SizedBox(height: 20),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            onPressed: _busy ? null : _save,
            icon: const Icon(Icons.check, size: 18),
            label: Text(tr('Save profile')),
          ),
        ),
      ]),
    );
  }
}

typedef _Editor = Future<Map<String, dynamic>?> Function(Map<String, dynamic>? existing);

class _EntryList extends StatelessWidget {
  const _EntryList({required this.title, required this.items, required this.describe, required this.detail, required this.edit, required this.onChanged});
  final String title;
  final List<Map<String, dynamic>> items;
  final String Function(Map<String, dynamic>) describe;
  final String Function(Map<String, dynamic>) detail;
  final _Editor edit;
  final ValueChanged<List<Map<String, dynamic>>> onChanged;

  @override
  Widget build(BuildContext context) => SectionCard(
        title: title,
        trailing: TextButton.icon(
          onPressed: () async {
            final r = await edit(null);
            if (r != null) onChanged([...items, r]);
          },
          icon: const Icon(Icons.add, size: 18),
          label: Text(tr('Add')),
        ),
        child: items.isEmpty
            ? Text(tr('Nothing added yet.'), style: Theme.of(context).textTheme.bodySmall)
            : Column(children: [
                for (var i = 0; i < items.length; i++)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(describe(items[i])),
                    subtitle: Text(detail(items[i])),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                        tooltip: tr('Edit'),
                        icon: const Icon(Icons.edit_outlined, size: 20),
                        onPressed: () async {
                          final r = await edit(items[i]);
                          if (r != null) onChanged([...items]..[i] = r);
                        },
                      ),
                      IconButton(
                          tooltip: tr('Remove'), icon: const Icon(Icons.delete_outline, size: 20), onPressed: () => onChanged([...items]..removeAt(i))),
                    ]),
                  ),
              ]),
      );
}

Future<Map<String, dynamic>?> _simpleDialog(
    BuildContext context, String title, Map<String, dynamic>? e, List<(String, String, bool)> fields) {
  final form = GlobalKey<FormState>();
  final c = {for (final f in fields) f.$1: TextEditingController(text: e?[f.$1]?.toString() ?? '')};
  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(e == null ? tr('Add {0}', [title.toLowerCase()]) : tr('Edit {0}', [title.toLowerCase()])),
      content: SizedBox(
        width: 420,
        child: Form(
          key: form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final f in fields) ...[
              TextFormField(
                controller: c[f.$1],
                keyboardType: f.$1 == 'year' ? TextInputType.number : null,
                decoration: InputDecoration(labelText: f.$2),
                validator: (v) {
                  if (f.$3 && (v == null || v.trim().isEmpty)) return tr('Required');
                  if (f.$1 == 'year' && v!.trim().isNotEmpty && int.tryParse(v.trim()) == null) return tr('Enter a year');
                  return null;
                },
              ),
              const SizedBox(height: 12),
            ],
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Cancel'))),
        FilledButton(
          onPressed: () {
            if (!form.currentState!.validate()) return;
            Navigator.pop(ctx, {
              for (final f in fields)
                f.$1: f.$1 == 'year'
                    ? int.tryParse(c[f.$1]!.text.trim())
                    : (c[f.$1]!.text.trim().isEmpty ? null : c[f.$1]!.text.trim()),
            });
          },
          child: Text(tr('Done')),
        ),
      ],
    ),
  );
}

Future<Map<String, dynamic>?> _educationDialog(BuildContext context, Map<String, dynamic>? e) {
  final form = GlobalKey<FormState>();
  final institution = TextEditingController(text: e?['institution'] ?? '');
  final degree = TextEditingController(text: e?['degree'] ?? '');
  final field = TextEditingController(text: e?['fieldOfStudy'] ?? '');
  final start = TextEditingController(text: e?['startYear']?.toString() ?? '');
  final end = TextEditingController(text: e?['endYear']?.toString() ?? '');
  var level = (e?['level'] as String?) ?? 'Bachelor';
  String? year(String? v) => v == null || v.trim().isEmpty || (int.tryParse(v) ?? 0) >= 1950 ? null : tr('Enter a valid year');
  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        title: Text(e == null ? tr('Add education') : tr('Edit education')),
        content: SizedBox(
          width: 440,
          child: Form(
            key: form,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextFormField(controller: institution, decoration: InputDecoration(labelText: tr('Institution')), validator: requiredValidator),
                const SizedBox(height: 12),
                TextFormField(controller: degree, decoration: InputDecoration(labelText: tr('Degree')), validator: requiredValidator),
                const SizedBox(height: 12),
                TextFormField(controller: field, decoration: InputDecoration(labelText: tr('Field of study'))),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: level,
                  decoration: InputDecoration(labelText: tr('Level')),
                  items: [for (final l in educationLevels) DropdownMenuItem(value: l, child: Text(Fmt.enumLabel(l)))],
                  onChanged: (v) => setS(() => level = v!),
                ),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: TextFormField(controller: start, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr('Start year')), validator: year)),
                  const SizedBox(width: 12),
                  Expanded(child: TextFormField(controller: end, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr('End year')), validator: year)),
                ]),
              ]),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Cancel'))),
          FilledButton(
            onPressed: () {
              if (!form.currentState!.validate()) return;
              Navigator.pop(ctx, {
                'institution': institution.text.trim(),
                'degree': degree.text.trim(),
                'fieldOfStudy': field.text.trim().isEmpty ? null : field.text.trim(),
                'level': level,
                'startYear': int.tryParse(start.text.trim()),
                'endYear': int.tryParse(end.text.trim()),
              });
            },
            child: Text(tr('Done')),
          ),
        ],
      ),
    ),
  );
}

Future<Map<String, dynamic>?> _experienceDialog(BuildContext context, Map<String, dynamic>? e) {
  final form = GlobalKey<FormState>();
  final company = TextEditingController(text: e?['company'] ?? '');
  final title = TextEditingController(text: e?['title'] ?? '');
  final description = TextEditingController(text: e?['description'] ?? '');
  DateTime? start = DateTime.tryParse('${e?['startDate']}');
  DateTime? end = DateTime.tryParse('${e?['endDate']}');
  var current = e?['isCurrent'] == true;
  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
      Future<void> pick(bool isStart) async {
        final d = await showDatePicker(
          context: ctx,
          firstDate: DateTime(1960),
          lastDate: DateTime.now(),
          initialDate: (isStart ? start : end) ?? DateTime.now(),
        );
        if (d != null) setS(() => isStart ? start = d : end = d);
      }

      return AlertDialog(
        title: Text(e == null ? tr('Add experience') : tr('Edit experience')),
        content: SizedBox(
          width: 460,
          child: Form(
            key: form,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextFormField(controller: title, decoration: InputDecoration(labelText: tr('Job title')), validator: requiredValidator),
                const SizedBox(height: 12),
                TextFormField(controller: company, decoration: InputDecoration(labelText: tr('Company')), validator: requiredValidator),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: OutlinedButton(onPressed: () => pick(true), child: Text(start == null ? tr('Start date') : tr('From {0}', [Fmt.date(start)])))),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton(
                        onPressed: current ? null : () => pick(false), child: Text(current ? tr('Present') : (end == null ? tr('End date') : tr('To {0}', [Fmt.date(end)])))),
                  ),
                ]),
                CheckboxListTile(
                  value: current,
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr('I currently work here')),
                  onChanged: (v) => setS(() => current = v ?? false),
                ),
                TextFormField(controller: description, maxLines: 3, decoration: InputDecoration(labelText: tr('What you did (optional)'))),
              ]),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Cancel'))),
          FilledButton(
            onPressed: () {
              if (!form.currentState!.validate()) return;
              if (start != null && end != null && !current && end!.isBefore(start!)) {
                showToast(ctx, tr('The end date is before the start date.'), error: true);
                return;
              }
              Navigator.pop(ctx, {
                'company': company.text.trim(),
                'title': title.text.trim(),
                'startDate': start == null ? null : Fmt.isoDate(start!),
                'endDate': current || end == null ? null : Fmt.isoDate(end!),
                'isCurrent': current,
                'description': description.text.trim().isEmpty ? null : description.text.trim(),
              });
            },
            child: Text(tr('Done')),
          ),
        ],
      );
    }),
  );
}

// ---------------------------------------------------------------- account deletion

class _DangerZone extends ConsumerWidget {
  const _DangerZone();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    return SectionCard(
      title: tr('Delete account'),
      child: Row(children: [
        Expanded(
          child: Text(
            tr('Erases your CVs and personal details and withdraws open applications. Records kept for legal reasons are anonymized. This cannot be undone.'),
            style: t.bodySmall,
          ),
        ),
        const SizedBox(width: 12),
        OutlinedButton(
          style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger, side: const BorderSide(color: AppColors.danger)),
          onPressed: () async {
            final pwd = TextEditingController();
            final ok = await showDialog<bool>(
              context: context,
              builder: (c) => AlertDialog(
                title: Text(tr('Delete your account?')),
                content: SizedBox(
                  width: 420,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(tr('Enter your password to confirm. Your data is erased permanently.')),
                    const SizedBox(height: 14),
                    PasswordField(controller: pwd, label: tr('Password')),
                  ]),
                ),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Cancel'))),
                  FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
                      onPressed: () => Navigator.pop(c, true),
                      child: Text(tr('Delete account'))),
                ],
              ),
            );
            if (ok != true || !context.mounted) return;
            final done = await runAction<bool>(context, () async {
              await ref.read(apiClientProvider).post('/api/candidates/me/delete', {'password': pwd.text});
              return true;
            });
            if (done == true) await ref.read(sessionProvider.notifier).forgetLocally();
          },
          child: Text(tr('Delete account')),
        ),
      ]),
    );
  }
}
