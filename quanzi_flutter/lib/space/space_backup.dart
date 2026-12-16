import 'space_backup_stub.dart'
    if (dart.library.js_interop) 'space_backup_web.dart'
    if (dart.library.io) 'space_backup_io.dart'
    as impl;

class SpaceBackupResult {
  final String? path;
  final int fileCount;
  final int byteSize;
  final List<String> missingRefs;
  final String? error;

  const SpaceBackupResult({
    this.path,
    this.fileCount = 0,
    this.byteSize = 0,
    this.missingRefs = const [],
    this.error,
  });

  bool get isSuccess => path != null && error == null;
}

Future<SpaceBackupResult> exportSpaceBackup() => impl.exportSpaceBackup();

Future<SpaceBackupResult> importSpaceBackup() => impl.importSpaceBackup();
