// Persisted on first launch so each browser profile gets a distinct backup ID.
String defaultDeviceName() =>
    'web-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';
