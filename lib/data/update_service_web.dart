// The web edition is updated automatically when the site is redeployed.
// Desktop/mobile update checks remain in update_service_native.dart.
class AppRelease {
  const AppRelease({
    required this.version,
    required this.name,
    required this.notes,
    required this.pageUri,
    required this.assets,
  });

  final String version;
  final String name;
  final String notes;
  final Uri pageUri;
  final Map<String, Uri> assets;

  Uri get platformDownloadUri => pageUri;
}

class UpdateService {
  Future<AppRelease> fetchLatestRelease() =>
      Future.error(UnsupportedError('网页版更新由网站部署自动完成'));
}

bool isVersionNewer(String candidate, String current) {
  List<int> parts(String value) => value
      .replaceFirst(RegExp(r'^v'), '')
      .split(RegExp(r'[-+]'))
      .first
      .split('.')
      .map((part) => int.tryParse(part) ?? 0)
      .toList();

  final candidateParts = parts(candidate);
  final currentParts = parts(current);
  final count = candidateParts.length > currentParts.length
      ? candidateParts.length
      : currentParts.length;
  for (var index = 0; index < count; index++) {
    final next = index < candidateParts.length ? candidateParts[index] : 0;
    final installed = index < currentParts.length ? currentParts[index] : 0;
    if (next != installed) return next > installed;
  }
  return false;
}
