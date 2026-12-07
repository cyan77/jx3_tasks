// The browser persists data through shared_preferences instead of dart:io.
const bool supportsFileDirectory = false;

String? normalizeDirectory(String? value) => null;

String dataFilePathFor(String directory) =>
    throw UnsupportedError('浏览器不支持选择本地数据目录');

Future<bool> fileExists(String path) =>
    throw UnsupportedError('浏览器不支持读取本地文件路径');

Future<String> readFile(String path) =>
    throw UnsupportedError('浏览器不支持读取本地文件路径');

Future<void> writeFile(String path, String contents) =>
    throw UnsupportedError('浏览器不支持写入本地文件路径');
