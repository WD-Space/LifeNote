import 'space_backup.dart';

Future<SpaceBackupResult> exportSpaceBackup() async =>
    const SpaceBackupResult(error: '当前平台暂不支持空间备份');

Future<SpaceBackupResult> importSpaceBackup() async =>
    const SpaceBackupResult(error: '当前平台暂不支持恢复导入');
