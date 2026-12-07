import 'dart:io' as io;

String defaultDeviceName() {
  final host = io.Platform.localHostname
      .replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '-')
      .replaceAll(RegExp(r'-+'), '-');
  return '${io.Platform.operatingSystem}-${host.isEmpty ? 'device' : host}'
      .toLowerCase();
}
