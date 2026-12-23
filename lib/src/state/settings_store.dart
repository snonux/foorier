import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Reads and writes the one small settings file.
class SettingsStore {
  SettingsStore(this._folder);

  /// A store that forgets, for tests.
  SettingsStore.inMemory() : _folder = null;

  static Future<SettingsStore> open() async => SettingsStore(await getApplicationSupportDirectory());

  final Directory? _folder;
  Future<void> _writing = Future.value();

  File? get _file => _folder == null ? null : File(p.join(_folder.path, 'settings.json'));

  Map<String, Object?> load() {
    try {
      final json = jsonDecode(_file?.readAsStringSync() ?? '{}');
      return json is Map<String, Object?> ? json : {};
    } on FileSystemException {
      return {}; // The first start.
    } on FormatException {
      return {}; // Damaged: starting with the defaults beats not starting.
    }
  }

  /// Writes one after the other, through a temporary file, so a crash in the
  /// middle leaves the old settings.
  Future<void> save(Map<String, Object?> json) => _writing = _writing.then((_) async {
    final file = _file;
    if (file == null) return;
    try {
      await file.parent.create(recursive: true);
      final temporary = File('${file.path}.new');
      await temporary.writeAsString(const JsonEncoder.withIndent('  ').convert(json));
      await temporary.rename(file.path);
    } on FileSystemException {
      // A full disk must not stop the music; the settings are only not kept.
    }
  });
}
