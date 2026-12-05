import '../../core/i18n/tr.dart';
import '../../core/config/app_config.dart';
import '../../core/config/server_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_exception.dart';
import '../../core/providers.dart';
import '../../core/router/app_router.dart' show homeFor;
import '../../core/theme/app_colors.dart';
import '../../core/widgets/appearance_buttons.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';

// ---------------------------------------------------------------- validators

final _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

String? requiredValidator(String? v) => (v == null || v.trim().isEmpty) ? tr('Required') : null;
String? emailValidator(String? v) =>
    v == null || v.trim().isEmpty ? tr('Required') : (_emailRe.hasMatch(v.trim()) ? null : tr('Enter a valid email address'));
String? passwordValidator(String? v) {
  if (v == null || v.isEmpty) return tr('Required');
  if (v.length < 8) return tr('Use at least 8 characters');
  if (!v.contains(RegExp(r'[A-Z]'))) return tr('Add an uppercase letter');
  if (!v.contains(RegExp(r'[a-z]'))) return tr('Add a lowercase letter');
  if (!v.contains(RegExp(r'[0-9]'))) return tr('Add a number');
  return null;
}

// ---------------------------------------------------------------- layout

/// Split layout: brand panel (wide screens only) + form.
class AuthLayout extends StatelessWidget {
  const AuthLayout({super.key, required this.child, this.showJobsLink = true});
  final Widget child;
  final bool showJobsLink;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 960;
    final form = Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 60, 24, 32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (!wide) ...[const Align(alignment: Alignment.centerLeft, child: BrandLockup()), const SizedBox(height: 36)],
            child,
            if (showJobsLink) ...[
              const SizedBox(height: 28),
              Center(
                child: TextButton.icon(
                  onPressed: () => context.go('/jobs'),
                  icon: const Icon(Icons.travel_explore_outlined, size: 18),
                  label: Text(AppLocalizations.of(context).browseJobs),
                ),
              ),
            ],
          ]),
        ),
      ),
    );
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: SafeArea(
        child: Stack(children: [
          Positioned.fill(
            child: wide ? Row(children: [const Expanded(flex: 5, child: _BrandPanel()), Expanded(flex: 6, child: form)]) : form,
          ),
          const PositionedDirectional(top: 8, end: 12, child: AppearanceButtons()),
          if (ServerSettings.editable) const PositionedDirectional(top: 8, start: 12, child: ServerButton()),
        ]),
      ),
    );
  }
}

class _BrandPanel extends StatelessWidget {
  const _BrandPanel();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final l = AppLocalizations.of(context);
    return Container(
      color: AppColors.navy,
      padding: const EdgeInsets.fromLTRB(56, 48, 56, 48),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const BrandLockup(onDark: true, markSize: 40),
        const Spacer(),
        // The hiring path as three connected milestones: the mark's diagonal joins them.
        const _ConnectedPath(),
        const SizedBox(height: 40),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Text(l.brandLine,
              style: t.headlineMedium?.copyWith(color: Colors.white, fontSize: 30, height: 1.25, fontWeight: FontWeight.w700)),
        ),
        const Spacer(),
        Text(tr('Requests, approvals, vacancies, screening, interviews, offers and onboarding.'),
            style: t.bodyMedium?.copyWith(color: Colors.white60)),
      ]),
    );
  }
}

class _ConnectedPath extends StatelessWidget {
  const _ConnectedPath();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget node(String label, Color color) => Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 14, height: 14, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(height: 8),
          Text(tr(label), style: t.labelMedium?.copyWith(color: Colors.white70)),
        ]);
    Widget link() => const Expanded(
          child: Padding(
              padding: EdgeInsets.only(bottom: 22, left: 6, right: 6), child: ConnectorBar(active: true, height: 8)),
        );
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        node(tr('Request'), Colors.white),
        link(),
        node(tr('Vacancy'), AppColors.blueOnDark),
        link(),
        node(tr('Hire'), AppColors.tealOnDark),
      ]),
    );
  }
}

class _FormError extends StatelessWidget {
  const _FormError(this.message);
  final String? message;

  @override
  Widget build(BuildContext context) {
    if (message == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.3)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(Icons.error_outline, color: AppColors.danger, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(tr(message!), style: const TextStyle(color: AppColors.danger))),
      ]),
    );
  }
}

class PasswordField extends StatefulWidget {
  const PasswordField({super.key, required this.controller, required this.label, this.validator, this.autofill, this.onSubmitted, this.helper});
  final TextEditingController controller;
  final String label;
  final String? Function(String?)? validator;
  final Iterable<String>? autofill;
  final ValueChanged<String>? onSubmitted;
  final String? helper;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: widget.controller,
        obscureText: _hidden,
        autofillHints: widget.autofill,
        validator: widget.validator,
        onFieldSubmitted: widget.onSubmitted,
        decoration: InputDecoration(
          labelText: widget.label,
          helperText: widget.helper,
          helperMaxLines: 2,
          suffixIcon: IconButton(
            tooltip: _hidden ? tr('Show password') : tr('Hide password'),
            icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
            onPressed: () => setState(() => _hidden = !_hidden),
          ),
        ),
      );
}

// ---------------------------------------------------------------- screens

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});
  @override
  Widget build(BuildContext context) => const Scaffold(
        body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          BrandMark(size: 64),
          SizedBox(height: 24),
          SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3)),
        ])),
      );
}

class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: EmptyState(
            icon: Icons.explore_off_outlined,
            title: tr('Page not found'),
            message: tr('The address may be mistyped, or the page has moved.'),
            action: FilledButton(onPressed: () => context.go('/'), child: Text(tr('Go to home'))),
          ),
        ),
      );
}

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.from});
  final String? from;
  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // A freshly installed phone app does not know the server yet: ask for the link first.
    if (AppConfig.needsServer) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (mounted && await showServerDialog(context, ref) && mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(sessionProvider.notifier).login(_email.text, _password.text);
      final from = widget.from;
      if (mounted && from != null && from.startsWith('/') && !from.startsWith('//')) context.go(from);
    } catch (e) {
      setState(() => _error = errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final expired = ref.watch(sessionProvider).expired;
    return AuthLayout(
      child: Form(
        key: _form,
        child: AutofillGroup(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(l.signInTitle, style: t.displaySmall),
            const SizedBox(height: 8),
            Text(l.signInSubtitle, style: t.bodyMedium?.copyWith(color: t.bodySmall?.color)),
            const SizedBox(height: 28),
            _FormError(_error ?? (expired ? tr('Your session ended. Sign in again to continue.') : null)),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email, AutofillHints.username],
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(labelText: l.email),
              validator: emailValidator,
            ),
            const SizedBox(height: 14),
            PasswordField(
              controller: _password,
              label: l.password,
              autofill: const [AutofillHints.password],
              validator: requiredValidator,
              onSubmitted: (_) => _submit(),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: () => context.go('/forgot-password'), child: Text(l.forgotPassword)),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text(l.signInButton),
            ),
            const SizedBox(height: 20),
            OutlinedButton(onPressed: () => context.go('/register'), child: Text(l.noAccount)),
            const SizedBox(height: 16),
            Text(l.staffNote, style: t.bodySmall, textAlign: TextAlign.center),
          ]),
        ),
      ),
    );
  }
}

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});
  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  ApiException? _error;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _email, _phone, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(sessionProvider.notifier).register(
            fullName: _name.text,
            email: _email.text,
            password: _password.text,
            phone: _phone.text.trim().isEmpty ? null : _phone.text.trim(),
          );
    } on ApiException catch (e) {
      setState(() => _error = e);
      _form.currentState!.validate();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    return AuthLayout(
      child: Form(
        key: _form,
        child: AutofillGroup(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(l.registerTitle, style: t.headlineMedium),
            const SizedBox(height: 8),
            Text(l.registerSubtitle, style: t.bodyMedium?.copyWith(color: t.bodySmall?.color)),
            const SizedBox(height: 24),
            _FormError(_error?.fieldErrors.isEmpty == true ? _error!.message : null),
            TextFormField(
              controller: _name,
              autofillHints: const [AutofillHints.name],
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(labelText: l.fullName),
              validator: (v) => requiredValidator(v) ?? _error?.fieldError('fullName'),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(labelText: l.email),
              validator: (v) => emailValidator(v) ?? _error?.fieldError('email'),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              autofillHints: const [AutofillHints.telephoneNumber],
              decoration: InputDecoration(labelText: l.phoneOptional),
              validator: (_) => _error?.fieldError('phone'),
            ),
            const SizedBox(height: 14),
            PasswordField(
              controller: _password,
              label: l.password,
              helper: l.passwordRules,
              autofill: const [AutofillHints.newPassword],
              validator: (v) => passwordValidator(v) ?? _error?.fieldError('password'),
            ),
            const SizedBox(height: 14),
            PasswordField(
              controller: _confirm,
              label: l.confirmPassword,
              validator: (v) => v != _password.text ? l.passwordsDontMatch : null,
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 22),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text(l.createAccountButton),
            ),
            const SizedBox(height: 12),
            TextButton(onPressed: () => context.go('/login'), child: Text(l.haveAccount)),
          ]),
        ),
      ),
    );
  }
}

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});
  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  String? _sent;
  String? _error;
  bool _busy = false;

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await ref.read(apiClientProvider).post('/api/auth/forgot-password', {'email': _email.text.trim()}, true);
      setState(() => _sent = (r as Map)['message'] as String?);
    } catch (e) {
      setState(() => _error = errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return AuthLayout(
      child: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('Reset your password'), style: t.headlineMedium),
          const SizedBox(height: 8),
          Text(tr('Enter your account email. If it exists, we prepare a reset link for it.'),
              style: t.bodyMedium?.copyWith(color: t.bodySmall?.color)),
          const SizedBox(height: 24),
          _FormError(_error),
          if (_sent != null)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: AppColors.teal.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
              child: Text(tr('{0} Delivery depends on the server\'s email configuration; contact your HR administrator if no email arrives.', [_sent])),
            )
          else ...[
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(labelText: tr('Email')),
              validator: emailValidator,
              onFieldSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 18),
            FilledButton(onPressed: _busy ? null : _submit, child: Text(tr('Send reset link'))),
          ],
          const SizedBox(height: 12),
          TextButton(onPressed: () => context.go('/login'), child: Text(tr('Back to sign in'))),
        ]),
      ),
    );
  }
}

class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key, required this.email, required this.token});
  final String email;
  final String token;
  @override
  ConsumerState<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  String? _error;
  bool _done = false;
  bool _busy = false;

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(apiClientProvider).post(
          '/api/auth/reset-password', {'email': widget.email, 'token': widget.token, 'newPassword': _password.text}, true);
      setState(() => _done = true);
    } catch (e) {
      setState(() => _error = errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final invalidLink = widget.email.isEmpty || widget.token.isEmpty;
    return AuthLayout(
      child: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('Choose a new password'), style: t.headlineMedium),
          const SizedBox(height: 8),
          Text(widget.email, style: t.bodyMedium?.copyWith(color: t.bodySmall?.color)),
          const SizedBox(height: 24),
          if (invalidLink)
            _FormError(tr('This reset link is incomplete. Request a new one from the sign-in page.'))
          else if (_done) ...[
            Text(tr('Your password has been changed and every other session was signed out.')),
            const SizedBox(height: 18),
            FilledButton(onPressed: () => context.go('/login'), child: Text(tr('Sign in'))),
          ] else ...[
            _FormError(_error),
            PasswordField(
                controller: _password,
                label: tr('New password'),
                helper: AppLocalizations.of(context).passwordRules,
                validator: passwordValidator),
            const SizedBox(height: 14),
            PasswordField(
              controller: _confirm,
              label: tr('Confirm new password'),
              validator: (v) => v != _password.text ? tr('Passwords do not match') : null,
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 18),
            FilledButton(onPressed: _busy ? null : _submit, child: Text(tr('Save new password'))),
          ],
        ]),
      ),
    );
  }
}

class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});
  @override
  ConsumerState<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  String? _error;
  bool _busy = false;

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final forced = ref.read(sessionProvider).user?.mustChangePassword == true;
      await ref.read(sessionProvider.notifier).changePassword(_current.text, _next.text);
      if (!mounted) return;
      showToast(context, tr('Password changed. Other sessions were signed out.'));
      if (forced) {
        // First sign-in with a temporary password: go straight to the user's own home page.
        context.go(homeFor(ref.read(sessionProvider)));
      } else if (context.canPop()) {
        context.pop();
      }
    } catch (e) {
      setState(() => _error = errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final user = ref.watch(sessionProvider).user;
    final forced = user?.mustChangePassword == true;
    return AuthLayout(
      showJobsLink: false,
      child: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(forced ? tr('Set your own password') : tr('Change password'), style: t.headlineMedium),
          const SizedBox(height: 8),
          Text(
            forced
                ? tr('Your account was created with a temporary password. Replace it before you continue.')
                : tr('Changing your password signs you out everywhere else.'),
            style: t.bodyMedium?.copyWith(color: t.bodySmall?.color),
          ),
          const SizedBox(height: 24),
          _FormError(_error),
          PasswordField(controller: _current, label: forced ? tr('Temporary password') : tr('Current password'), validator: requiredValidator),
          const SizedBox(height: 14),
          PasswordField(
              controller: _next,
              label: tr('New password'),
              helper: AppLocalizations.of(context).passwordRules,
              autofill: const [AutofillHints.newPassword],
              validator: (v) => passwordValidator(v) ?? (v == _current.text ? tr('Choose a different password') : null)),
          const SizedBox(height: 14),
          PasswordField(
            controller: _confirm,
            label: tr('Confirm new password'),
            validator: (v) => v != _next.text ? tr('Passwords do not match') : null,
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 20),
          FilledButton(onPressed: _busy ? null : _submit, child: Text(tr('Save password'))),
          const SizedBox(height: 10),
          if (forced)
            TextButton(onPressed: () => ref.read(sessionProvider.notifier).logout(), child: Text(tr('Sign out')))
          else
            TextButton(onPressed: () => context.canPop() ? context.pop() : context.go('/'), child: Text(tr('Cancel'))),
        ]),
      ),
    );
  }
}
