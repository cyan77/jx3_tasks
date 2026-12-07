import 'dart:io';

const bool supportsFileDirectory = true;

String? normalizeDirectory(String? value) {
  final trimmed = value?.trim() ?? '';
  return trimmed.isEmpty ? null : Directory(trimmed).absolute.path;
}

String dataFilePathFor(String directory) =>
    '${Directory(directory).absolute.path}${Platform.pathSeparator}role_schedule_data.json';

Future<bool> fileExists(String path) => File(path).exists();

Future<String> readFile(String path) => File(path).readAsString();

Future<void> writeFile(String path, String contents) async {
  final file = File(path);
  await file.parent.create(recursive: true);
  await file.writeAsString(contents, flush: true);
}
