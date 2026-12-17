import 'dart:convert';
import 'dart:io';

/// Hygiene gate for the MapNote codebase.
///
/// Fails (exit code 1) if it detects:
/// 1) Any .dart file in lib/ that is never imported anywhere (orphan/dead file).
/// 2) Any duplicate ARB keys or unused localization keys.
/// 3) Any hardcoded hex colors (Color(0xFF...)) outside lib/src/core/theme/.
void main(List<String> args) {
  final root = Directory.current;
  final errors = <String>[];

  errors.addAll(_checkOrphanDartFiles(root));
  errors.addAll(_checkArbKeys(root));
  errors.addAll(_checkHardcodedColors(root));

  if (errors.isEmpty) {
    stdout.writeln('hygiene: OK');
    return;
  }

  stderr.writeln('hygiene: FAILED (${errors.length} issue(s))');
  for (final e in errors) {
    stderr.writeln(' - $e');
  }
  exitCode = 1;
}

List<String> _checkOrphanDartFiles(Directory root) {
  final libDir = Directory(_join(root.path, 'lib'));
  if (!libDir.existsSync()) return const [];

  final libFiles = libDir
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();

  // Collect all dart sources that can import something (lib + test + tool + integration_test).
  final importerFiles = <File>[];
  for (final dirName in ['lib', 'test', 'tool', 'integration_test']) {
    final dir = Directory(_join(root.path, dirName));
    if (!dir.existsSync()) continue;
    importerFiles.addAll(
      dir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart')),
    );
  }

  final importTexts = <String, String>{};
  for (final f in importerFiles) {
    importTexts[_normalize(f.path)] = f.readAsStringSync();
  }

  const entryPoints = <String>{
    'main.dart',
    'firebase_options.dart',
  };

  final errors = <String>[];
  for (final file in libFiles) {
    final name = _basename(file.path);
    if (entryPoints.contains(name)) continue;

    final normalizedSelf = _normalize(file.path);
    var imported = false;
    for (final entry in importTexts.entries) {
      if (entry.key == normalizedSelf) continue;
      // Match import/export/part references by basename (robust across relative paths).
      final pattern = RegExp(
        "\\b(import|export|part)\\s+['\\\"]([^'\\\"]*/)?${RegExp.escape(name)}['\\\"]",
      );
      if (pattern.hasMatch(entry.value)) {
        imported = true;
        break;
      }
    }
    if (!imported) {
      errors.add('Orphan dart file (never imported): ${_rel(root.path, file.path)}');
    }
  }
  return errors;
}

List<String> _checkArbKeys(Directory root) {
  final arbDir = Directory(_join(root.path, 'lib', 'l10n'));
  if (!arbDir.existsSync()) return const [];
  final arbFiles = arbDir
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.arb'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  final errors = <String>[];

  // Duplicate top-level keys per ARB.
  for (final file in arbFiles) {
    final raw = file.readAsStringSync();
    final topLevelKeys = <String>[];
    for (final line in const LineSplitter().convert(raw)) {
      final m = RegExp(r'^  "([^"]+)"\s*:').firstMatch(line);
      if (m == null) continue;
      final key = m.group(1)!;
      if (key.startsWith('@')) continue;
      topLevelKeys.add(key);
    }
    final seen = <String>{};
    final dupes = <String>{};
    for (final k in topLevelKeys) {
      if (!seen.add(k)) dupes.add(k);
    }
    for (final d in dupes.toList()..sort()) {
      errors.add('Duplicate ARB key "$d" in ${_rel(root.path, file.path)}');
    }
  }

  // Unused localization keys: compare against keys in app_en.arb.
  final enFile = File(_join(root.path, 'lib', 'l10n', 'app_en.arb'));
  if (!enFile.existsSync()) return errors;
  final en = json.decode(enFile.readAsStringSync()) as Map<String, dynamic>;
  final keys = en.keys.where((k) => k != '@@locale' && !k.startsWith('@')).toList();

  final searchBlob = StringBuffer();
  for (final dirName in ['lib', 'test']) {
    final dir = Directory(_join(root.path, dirName));
    if (!dir.existsSync()) continue;
    for (final f in dir
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))) {
      searchBlob.writeln(f.readAsStringSync());
    }
  }
  final blob = searchBlob.toString();
  for (final key in keys) {
    final usage = RegExp('\\b${RegExp.escape(key)}\\b');
    if (!usage.hasMatch(blob)) {
      errors.add('Unused localization key "$key" (not referenced in lib/ or test/)');
    }
  }

  return errors;
}

List<String> _checkHardcodedColors(Directory root) {
  final libDir = Directory(_join(root.path, 'lib'));
  if (!libDir.existsSync()) return const [];

  final allowedPrefix = _normalize(_join(root.path, 'lib', 'src', 'core', 'theme'));
  final colorPattern = RegExp(r'Color\(0x[0-9A-Fa-f]{8}\)');
  final errors = <String>[];

  for (final file in libDir
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))) {
    final normalized = _normalize(file.path);
    if (normalized.startsWith(allowedPrefix)) continue;
    final lines = const LineSplitter().convert(file.readAsStringSync());
    for (var i = 0; i < lines.length; i++) {
      if (colorPattern.hasMatch(lines[i])) {
        errors.add(
          'Hardcoded hex color outside theme: ${_rel(root.path, file.path)}:${i + 1}',
        );
      }
    }
  }
  return errors;
}

String _join(String a, [String? b, String? c, String? d, String? e]) {
  final parts = <String>[a, if (b != null) b, if (c != null) c, if (d != null) d, if (e != null) e];
  return parts.join(Platform.pathSeparator);
}

String _basename(String path) => path.split(RegExp(r'[\\/]')).last;

String _normalize(String path) => path.replaceAll('\\', '/').toLowerCase();

String _rel(String root, String path) {
  final nRoot = _normalize(root).replaceAll(RegExp(r'/$'), '');
  final nPath = _normalize(path);
  if (nPath.startsWith('$nRoot/')) return path.substring(root.length + 1).replaceAll('\\', '/');
  return path.replaceAll('\\', '/');
}
