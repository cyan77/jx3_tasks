import 'package:flutter_test/flutter_test.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jx3_tasks/data/sync_service.dart';

void main() {
  SyncConfig config(
          {String password = 'sync-access-password',
          String url = defaultWebDavUrl}) =>
      SyncConfig(
          url: url,
          username: 'test',
          password: 'app-password',
          remotePath: '/JX3Tasks/backup.json',
          accessPassword: password);
  test('web uses built-in service with access password; native stays direct',
      () {
    expect(config().endpointFor(web: true), webSyncEndpoint);
    expect(config().endpointFor(web: false), defaultWebDavUrl);
    expect(config(password: '').endpointFor(web: false), defaultWebDavUrl);
    expect(config(url: 'https://private.example/dav/').endpointFor(web: false),
        'https://private.example/dav/');
    expect(() => config(password: '').endpointFor(web: true),
        throwsFormatException);
    expect(
        () => config(url: 'https://other.example/dav/').endpointFor(web: true),
        throwsFormatException);
  });
  test('web authenticates on the first request without a challenge', () {
    final headers = config().headersFor(web: true);
    expect(headers['Authorization'],
        'Basic ${base64Encode(utf8.encode('test:app-password'))}');
    expect(headers['X-Proxy-Token'], 'sync-access-password');
    expect(config().headersFor(web: false).containsKey('Authorization'), isFalse);
    expect(config().headersFor(web: false).containsKey('X-Proxy-Token'), isFalse);
  });
  test('settings preserve account, backup path and sync access password',
      () async {
    SharedPreferences.setMockInitialValues({});
    final store = SyncSettingsStore();
    final legacy = await store.load();
    expect(legacy.accessPassword, '');
    expect(() => legacy.endpointFor(web: true), throwsFormatException);
    await store.save(config());
    final loaded = await store.load();
    expect(loaded.endpointFor(web: true), webSyncEndpoint);
    expect(loaded.accessPassword, config().accessPassword);
    expect(loaded.remotePath, config().remotePath);
    expect(loaded.password, config().password);
    expect(loaded.username, config().username);
  });
  test('old proxy config migrates without using user-controlled proxy URLs',
      () async {
    SharedPreferences.setMockInitialValues({
      'webdav.proxyToken': 'old-access-password',
      'webdav.proxyUrl': 'https://old.example/dav/'
    });
    final store = SyncSettingsStore();
    final loaded = await store.load();
    expect(loaded.accessPassword, 'old-access-password');
    expect(loaded.endpointFor(web: true), webSyncEndpoint);
    await store.save(loaded);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('webdav.proxyToken'), false);
    expect(prefs.containsKey('webdav.proxyUrl'), false);
    expect((await store.load()).accessPassword, 'old-access-password');
  });
}
