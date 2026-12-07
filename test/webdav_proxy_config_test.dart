import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jx3_tasks/data/sync_service.dart';
void main() {
  SyncConfig config({String proxy = 'https://proxy.example/dav/'}) => SyncConfig(url: 'https://dav.jianguoyun.com/dav/', username: 'test', password: 'app-password', remotePath: '/JX3Tasks/backup.json', proxyUrl: proxy, proxyToken: 'a' * 40);
  test('native stays direct; web validates HTTPS endpoint', () {
    expect(config().endpointFor(web: false), 'https://dav.jianguoyun.com/dav/');
    expect(config().endpointFor(web: true), 'https://proxy.example/dav/');
    for (final proxy in ['', 'http://proxy.example/dav/', 'https://user:pass@proxy.example/dav/', 'https://proxy.example/dav/?url=bad', 'https://proxy.example/']) {
      expect(() => config(proxy: proxy).endpointFor(web: true), throwsFormatException);
    }
  });
  test('legacy settings load; proxy settings persist', () async {
    SharedPreferences.setMockInitialValues({});
    final store = SyncSettingsStore();
    final legacy = await store.load();
    expect(legacy.proxyUrl, '');
    expect(() => legacy.endpointFor(web: true), throwsFormatException);
    await store.save(config());
    final loaded = await store.load();
    expect(loaded.proxyUrl, config().proxyUrl);
    expect(loaded.proxyToken, config().proxyToken);
    expect(loaded.remotePath, config().remotePath);
    expect(loaded.password, config().password);
  });
}
