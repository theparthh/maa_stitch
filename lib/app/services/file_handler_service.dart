import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';

class FileHandlerService {
  /// Open device file picker for embroidery extensions (.dst, .emb, .dhp).
  Future<String?> pickEmbroideryFile() =>
      // FileType.any: Android cannot filter .DHP/.EMB by MIME type, so a
      // custom filter would grey them out. Unsupported files get a clear
      // error from the parser instead.
      _pickLocal(FileType.any);

  Future<String?> _pickLocal(FileType type) async {
    try {
      final picked = await FilePicker.pickFile(type: type);

      if (picked == null) return null;

      final localPath = picked.path;
      if (localPath != null && await File(localPath).exists()) {
        return localPath;
      }

      // On Android SAF, `picked.uri` may be a content:// URI with no direct
      // filesystem path; copy the stream into a temp file for the parser.
      final bytes = await picked.readAsBytes();
      final tempDir = await getTemporaryDirectory();
      final outDir =
          Directory('${tempDir.path}${Platform.pathSeparator}picked_files');
      if (!await outDir.exists()) {
        await outDir.create(recursive: true);
      }
      final safeName = picked.name.split(Platform.pathSeparator).last;
      final outFile = File('${outDir.path}${Platform.pathSeparator}$safeName');
      await outFile.writeAsBytes(bytes, flush: true);
      return outFile.path;
    } catch (_) {
      return null;
    }
  }
}
