import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:convert';
import 'device_identity_io.dart'
    if (dart.library.js_interop) 'device_identity_web.dart'
    as deviceIdentity;
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:webdav_client/webdav_client.dart';

const defaultWebDavBackupPath = '/JX3Tasks/backup.json';

class SyncConfig {
  const SyncConfig({
    required this.url,
    required this.username,
    required this.password,
    required this.remotePath,
    this.autoSyncMinutes = 0,
    this.proxyUrl = '',
    this.proxyToken = '',
  });

  final String url;
  final String proxyUrl;
  final String proxyToken;

  String endpointFor({required bool web}) {
    if (!web) return url.trim();
    final endpoint = Uri.tryParse(proxyUrl.trim());
    if (endpoint == null ||
        endpoint.scheme != 'https' ||
        endpoint.host.isEmpty ||
        endpoint.userInfo.isNotEmpty ||
        endpoint.hasQuery ||
        endpoint.hasFragment ||
        endpoint.path != '/dav/' ||
        proxyToken.trim().length < 32) {
      throw const FormatException('网页版请配置 HTTPS 代理地址（以 /dav/ 结尾）和至少 32 位访问密钥');
    }
    if (Uri.tryParse(url.trim())?.toString() !=
        'https://dav.jianguoyun.com/dav/') {
      throw const FormatException('此代理仅支持坚果云默认 WebDAV 地址');
    }
    return endpoint.toString();
  }

  final String username;
  final String password;
  final String remotePath;
  final int autoSyncMinutes;

  bool get isValid =>
      url.trim().isNotEmpty &&
      username.trim().isNotEmpty &&
      password.isNotEmpty &&
      remotePath.trim().isNotEmpty;
}

class RemoteBackup {
  const RemoteBackup({
    required this.name,
    required this.path,
    this.modifiedAt,
    this.size,
  });

  final String name;
  final String path;
  final DateTime? modifiedAt;
  final int? size;
}

class SyncConflictSnapshot {
  const SyncConflictSnapshot({
    this.localJson,
    this.remoteJson,
    this.remotePath,
  });

  final String? localJson;
  final String? remoteJson;
  final String? remotePath;
}

class SyncSettingsStore {
  static const _proxyUrlKey = 'webdav.proxyUrl';
  static const _proxyTokenKey = 'webdav.proxyToken';
  static const _urlKey = 'webdav.url';
  static const _usernameKey = 'webdav.username';
  static const _passwordKey = 'webdav.password';
  static const _remotePathKey = 'webdav.remotePath';
  static const _autoSyncMinutesKey = 'webdav.autoSyncMinutes';
  static const _lastSyncAtKey = 'webdav.lastSyncAt';
  static const _currentBackupPathKey = 'webdav.currentBackupPath';
  static const _dataDirtyKey = 'webdav.dataDirty';
  static const _conflictLocalKey = 'webdav.conflict.local';
  static const _conflictRemoteKey = 'webdav.conflict.remote';
  static const _conflictRemotePathKey = 'webdav.conflict.remotePath';

  Future<SyncConfig> load() async {
    final preferences = await SharedPreferences.getInstance();
    return SyncConfig(
      proxyUrl: preferences.getString(_proxyUrlKey) ?? '',
      proxyToken: preferences.getString(_proxyTokenKey) ?? '',
      url: preferences.getString(_urlKey) ?? 'https://dav.jianguoyun.com/dav/',
      username: preferences.getString(_usernameKey) ?? '',
      password: preferences.getString(_passwordKey) ?? '',
      remotePath:
          preferences.getString(_remotePathKey) ?? defaultWebDavBackupPath,
      autoSyncMinutes: preferences.getInt(_autoSyncMinutesKey) ?? 0,
    );
  }

  Future<void> save(SyncConfig config) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_proxyUrlKey, config.proxyUrl.trim());
    await preferences.setString(_proxyTokenKey, config.proxyToken.trim());
    await preferences.setString(_urlKey, config.url.trim());
    await preferences.setString(_usernameKey, config.username.trim());
    await preferences.setString(_passwordKey, config.password);
    await preferences.setString(
      _remotePathKey,
      config.remotePath.trim().isEmpty
          ? defaultWebDavBackupPath
          : config.remotePath.trim(),
    );
    await preferences.setInt(_autoSyncMinutesKey, config.autoSyncMinutes);
  }

  Future<DateTime?> loadLastSyncAt() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_lastSyncAtKey);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  Future<void> saveLastSyncAt(DateTime value) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_lastSyncAtKey, value.toIso8601String());
  }

  Future<String?> loadCurrentBackupPath() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getString(_currentBackupPathKey);
  }

  Future<void> saveCurrentBackupPath(String? path) async {
    final preferences = await SharedPreferences.getInstance();
    if (path == null || path.isEmpty) {
      await preferences.remove(_currentBackupPathKey);
    } else {
      await preferences.setString(_currentBackupPathKey, path);
    }
  }

  Future<bool> loadDataDirty() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(_dataDirtyKey) ?? false;
  }

  Future<void> saveDataDirty(bool value) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_dataDirtyKey, value);
  }

  Future<SyncConflictSnapshot> loadConflictSnapshot() async {
    final preferences = await SharedPreferences.getInstance();
    return SyncConflictSnapshot(
      localJson: preferences.getString(_conflictLocalKey),
      remoteJson: preferences.getString(_conflictRemoteKey),
      remotePath: preferences.getString(_conflictRemotePathKey),
    );
  }

  Future<void> saveConflictLocalSnapshot({
    required String json,
    required String remotePath,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_conflictLocalKey, json);
    await preferences.setString(_conflictRemotePathKey, remotePath);
    await preferences.remove(_conflictRemoteKey);
  }

  Future<void> saveConflictRemoteSnapshot({
    required String json,
    required String remotePath,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_conflictRemoteKey, json);
    await preferences.setString(_conflictRemotePathKey, remotePath);
  }

  Future<void> clearConflictSnapshot() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_conflictLocalKey);
    await preferences.remove(_conflictRemoteKey);
    await preferences.remove(_conflictRemotePathKey);
  }
}

class SyncDeviceIdentityStore {
  static const _deviceNameKey = 'webdav.deviceName';

  Future<String> load() async {
    final preferences = await SharedPreferences.getInstance();
    final saved = preferences.getString(_deviceNameKey);
    if (saved != null && saved.isNotEmpty) return saved;
    final name = deviceIdentity.defaultDeviceName();
    await preferences.setString(_deviceNameKey, name);
    return name;
  }
}

class WebDavSyncService {
  static const maxRemoteBackups = 10;
  final SyncDeviceIdentityStore deviceIdentityStore = SyncDeviceIdentityStore();

  Client _client(SyncConfig config) =>
      newClient(
          config.endpointFor(web: kIsWeb),
          user: config.username.trim(),
          password: config.password,
        )
        ..setConnectTimeout(10000)
        ..setSendTimeout(30000)
        ..setReceiveTimeout(30000)
        // webdav_client uploads a streamed byte body. Dio cannot infer its
        // content type on newer versions, so declare it explicitly.
        ..setHeaders({
          'content-type': 'application/json; charset=utf-8',
          if (kIsWeb) 'X-Proxy-Token': config.proxyToken.trim(),
        });

  Future<void> testConnection(SyncConfig config) async {
    if (!config.isValid) {
      throw const FormatException('请先填写完整的 WebDAV 配置');
    }
    if (kIsWeb) {
      // OPTIONS is a CORS handshake, not an authenticated DAV connection test.
      await _client(config).readDir('/');
    } else {
      await _client(config).ping();
    }
  }

  Future<RemoteBackup> upload(SyncConfig config, String json) async {
    if (!config.isValid) {
      throw const FormatException('请先填写完整的 WebDAV 配置');
    }
    final client = _client(config);
    final basePath = _normalizedPath(config.remotePath);
    final directory = _parentPath(basePath);
    if (directory.isNotEmpty) await client.mkdirAll(directory);
    final now = DateTime.now();
    final device = await deviceIdentityStore.load();
    final fileName = '${_fileStem(basePath)}_${_timestamp(now)}_$device.json';
    final path = _joinPath(directory, fileName);
    await client.write(path, Uint8List.fromList(utf8.encode(json)));
    await _removeOldBackups(client, config, keep: maxRemoteBackups);
    return RemoteBackup(name: fileName, path: path, modifiedAt: now);
  }

  Future<List<RemoteBackup>> listBackups(SyncConfig config) async {
    if (!config.isValid) {
      throw const FormatException('请先填写完整的 WebDAV 配置');
    }
    final client = _client(config);
    final basePath = _normalizedPath(config.remotePath);
    final directory = _parentPath(basePath);
    final prefix = '${_fileStem(basePath)}_';
    final legacyName = basePath.substring(basePath.lastIndexOf('/') + 1);
    final files = await client.readDir(directory);
    final backups = files
        .where(
          (file) =>
              file.isDir != true &&
              file.name != null &&
              (file.name == legacyName || file.name!.startsWith(prefix)) &&
              file.name!.endsWith('.json'),
        )
        .map(
          (file) => RemoteBackup(
            name: file.name!,
            path: file.path ?? _joinPath(directory, file.name!),
            modifiedAt: file.mTime,
            size: file.size,
          ),
        )
        .toList();
    backups.sort((a, b) {
      final aTime = _timeFromName(a.name) ?? a.modifiedAt;
      final bTime = _timeFromName(b.name) ?? b.modifiedAt;
      if (aTime != null && bTime != null) return bTime.compareTo(aTime);
      return b.name.compareTo(a.name);
    });
    return backups;
  }

  Future<String> downloadBackup(SyncConfig config, RemoteBackup backup) async {
    if (!config.isValid) {
      throw const FormatException('请先填写完整的 WebDAV 配置');
    }
    final bytes = await _client(config).read(backup.path);
    return utf8.decode(bytes);
  }

  DateTime? backupTime(RemoteBackup backup) =>
      _timeFromName(backup.name) ?? backup.modifiedAt;

  Future<void> _removeOldBackups(
    Client client,
    SyncConfig config, {
    required int keep,
  }) async {
    final backups = await listBackups(config);
    for (final backup in backups.skip(keep)) {
      await client.remove(backup.path);
    }
  }

  String _normalizedPath(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return defaultWebDavBackupPath;
    return trimmed.startsWith('/') ? trimmed : '/$trimmed';
  }

  String _parentPath(String path) {
    final index = path.lastIndexOf('/');
    return index <= 0 ? '/' : path.substring(0, index);
  }

  String _joinPath(String directory, String name) =>
      directory == '/' ? '/$name' : '$directory/$name';

  String _fileStem(String path) {
    final fileName = path.substring(path.lastIndexOf('/') + 1);
    final extension = fileName.lastIndexOf('.');
    final stem = extension > 0 ? fileName.substring(0, extension) : fileName;
    return stem.isEmpty ? 'backup' : stem;
  }

  String _timestamp(DateTime value) {
    final date =
        '${value.year.toString().padLeft(4, '0')}'
        '${value.month.toString().padLeft(2, '0')}'
        '${value.day.toString().padLeft(2, '0')}';
    final time =
        '${value.hour.toString().padLeft(2, '0')}'
        '${value.minute.toString().padLeft(2, '0')}'
        '${value.second.toString().padLeft(2, '0')}'
        '${value.millisecond.toString().padLeft(3, '0')}'
        '${value.microsecond.toString().padLeft(6, '0')}';
    return '${date}_$time';
  }

  DateTime? _timeFromName(String name) {
    final match = RegExp(r'(\d{8})_(\d{9,15})').firstMatch(name);
    if (match == null) return null;
    final date = match.group(1)!;
    final time = match.group(2)!;
    return DateTime.tryParse(
      '${date.substring(0, 4)}-${date.substring(4, 6)}-${date.substring(6, 8)}T'
      '${time.substring(0, 2)}:${time.substring(2, 4)}:${time.substring(4, 6)}.'
      '${time.substring(6, 9)}',
    );
  }
}
