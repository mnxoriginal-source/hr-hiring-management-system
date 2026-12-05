import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../i18n/tr.dart';
import '../providers.dart';
import 'app_config.dart';

/// The server address used by the phone and desktop apps. The public link from the launcher changes every
/// time it starts, so the address is chosen in the app (and saved on the device) instead of being built in.
/// The website never needs this: it always talks to the server it was opened from.
class ServerSettings {
  ServerSettings._();
  static const _key = 'settings.server';

  /// The app can choose its server (not the website).
  static bool get editable => !kIsWeb;

  static Future<void> load() async {
    if (!editable) return;
    try {
      final saved = (await SharedPreferences.getInstance()).getString(_key);
      if (saved != null && saved.isNotEmpty) AppConfig.serverOverride = saved;
    } catch (_) {}
  }

  /// "name.trycloudflare.com/jobs" → "https://name.trycloudflare.com". Returns null if it is not a web address.
  static String? normalize(String input) {
    var s = input.trim();
    if (s.isEmpty) return null;
    if (!s.contains('://')) s = 'https://$s';
    final u = Uri.tryParse(s);
    if (u == null || u.host.isEmpty || (u.scheme != 'http' && u.scheme != 'https')) return null;
    return u.hasPort ? '${u.scheme}://${u.host}:${u.port}' : '${u.scheme}://${u.host}';
  }

  /// True when the address answers like this system's server.
  static Future<bool> reachable(String base) async {
    try {
      final r = await Dio(
        BaseOptions(connectTimeout: const Duration(seconds: 12), receiveTimeout: const Duration(seconds: 12)),
      ).get<dynamic>('$base/health');
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<void> save(WidgetRef ref, String base) async {
    AppConfig.serverOverride = base;
    ref.read(apiClientProvider).dio.options.baseUrl = base;
    try {
      await (await SharedPreferences.getInstance()).setString(_key, base);
    } catch (_) {}
  }
}

/// Asks for the server link, checks it answers, then saves it. Returns true when a server was saved.
Future<bool> showServerDialog(BuildContext context, WidgetRef ref) async {
  final saved = await showDialog<bool>(context: context, builder: (_) => const _ServerDialog());
  return saved == true;
}

class _ServerDialog extends ConsumerStatefulWidget {
  const _ServerDialog();
  @override
  ConsumerState<_ServerDialog> createState() => _ServerDialogState();
}

class _ServerDialogState extends ConsumerState<_ServerDialog> {
  late final _link = TextEditingController(text: AppConfig.serverOverride ?? '');
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null) _link.text = data!.text!.trim();
  }

  Future<void> _connect() async {
    final base = ServerSettings.normalize(_link.text);
    if (base == null) {
      setState(() => _error = tr('Enter the server link'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await ServerSettings.reachable(base);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _busy = false;
        _error = tr('Could not reach this server. Check the link and that the computer is running.');
      });
      return;
    }
    await ServerSettings.save(ref, base);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr('Connect to server')),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr('Paste the link shown by the launcher on the computer (for example https://name.trycloudflare.com).'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _link,
              keyboardType: TextInputType.url,
              autocorrect: false,
              textDirection: TextDirection.ltr,
              onSubmitted: (_) => _connect(),
              decoration: InputDecoration(
                labelText: tr('Server link'),
                hintText: 'https://',
                errorText: _error,
                errorMaxLines: 3,
                suffixIcon: IconButton(tooltip: tr('Paste'), icon: const Icon(Icons.content_paste), onPressed: _paste),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(false), child: Text(tr('Cancel'))),
        FilledButton(
          onPressed: _busy ? null : _connect,
          child: _busy
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : Text(tr('Connect')),
        ),
      ],
    );
  }
}

/// Small button on the sign-in screens of the app showing which server is in use.
class ServerButton extends ConsumerStatefulWidget {
  const ServerButton({super.key});
  @override
  ConsumerState<ServerButton> createState() => _ServerButtonState();
}

class _ServerButtonState extends ConsumerState<ServerButton> {
  @override
  Widget build(BuildContext context) {
    if (!ServerSettings.editable) return const SizedBox.shrink();
    final host = Uri.tryParse(AppConfig.apiBaseUrl)?.host ?? '';
    return TextButton.icon(
      onPressed: () async {
        if (await showServerDialog(context, ref) && mounted) setState(() {});
      },
      icon: const Icon(Icons.dns_outlined, size: 18),
      label: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 160),
        child: Text(AppConfig.serverOverride == null ? tr('Connect to server') : host, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}
