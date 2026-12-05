import '../i18n/tr.dart';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// Android, iOS and desktop: ask the user where to save, then write the bytes there.
/// Returns false when the user cancels.
Future<bool> saveBytes(Uint8List bytes, String fileName, String mimeType) async {
  final uri = await FilePicker.saveFile(dialogTitle: tr('Save file'), fileName: fileName, bytes: bytes);
  return uri != null;
}
