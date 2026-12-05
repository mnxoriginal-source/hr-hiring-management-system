import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/auth/session_controller.dart';
import 'network/api_client.dart';
import 'storage/token_storage.dart';

final tokenStorageProvider = Provider<TokenStorage>((ref) => TokenStorage());

final apiClientProvider = Provider<ApiClient>((ref) => ApiClient(storage: ref.watch(tokenStorageProvider)));

final sessionProvider = NotifierProvider<SessionController, SessionState>(SessionController.new);
