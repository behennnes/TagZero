import 'package:file_picker/file_picker.dart';

import 'backup_codec.dart';

class PickedBackupFile {
  const PickedBackupFile({
    required this.name,
    required this.bytes,
    required this.size,
  });

  final String name;
  final int size;
  final List<int> bytes;
}

/// Pemilih berkas untuk impor backup.
///
/// Sengaja memakai `FileType.any` (bukan filter `custom`/`json` yang tidak
/// konsisten di sebagian file manager Android), lalu ekstensi `.json`, isi
/// JSON, dan batas 2 MB divalidasi di [BackupCodec.decodeBytes].
class BackupFilePicker {
  const BackupFilePicker();

  Future<PickedBackupFile?> pick() async {
    final PlatformFile? file;
    try {
      file = await FilePicker.pickFile(
        type: FileType.any,
        dialogTitle: 'Pilih berkas backup JSON',
      );
    } on Object {
      throw const BackupException('Berkas tidak dapat dipilih.');
    }
    if (file == null) return null;

    int? knownSize;
    try {
      knownSize = file.lengthSync() ?? await file.length();
    } on Object {
      knownSize = null;
    }
    if (knownSize != null && knownSize > BackupCodec.maxBytes) {
      throw const BackupException('Berkas backup melebihi batas 2 MB.');
    }

    final List<int> bytes;
    try {
      bytes = await file.readAsBytes();
    } on Object {
      throw const BackupException('Berkas tidak dapat dibaca.');
    }
    if (bytes.length > BackupCodec.maxBytes) {
      throw const BackupException('Berkas backup melebihi batas 2 MB.');
    }
    return PickedBackupFile(
      name: file.name,
      bytes: bytes,
      size: knownSize ?? bytes.length,
    );
  }
}
