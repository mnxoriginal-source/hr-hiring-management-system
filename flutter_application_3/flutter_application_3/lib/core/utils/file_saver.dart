import 'dart:typed_data';

import 'file_saver_io.dart' if (dart.library.js_interop) 'file_saver_web.dart' as impl;

/// Saves downloaded bytes: a browser download on web, the system "save as" dialog on mobile/desktop.
/// Returns false when the user cancelled.
Future<bool> saveBytes(Uint8List bytes, String fileName, String mimeType) => impl.saveBytes(bytes, fileName, mimeType);
