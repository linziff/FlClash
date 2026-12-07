import 'dart:io';

import 'package:package_info_plus/package_info_plus.dart';

const qndxxReleaseVersion = '6.6.6.1';

String qndxxFullVersion(PackageInfo info) =>
    '$qndxxReleaseVersion+${info.buildNumber}';

String qndxxUserAgent(String version, {required String platform}) =>
    'QNDXX/v$version clash-verge Platform/$platform';

extension PackageInfoExtension on PackageInfo {
  String get ua => qndxxUserAgent(
    qndxxFullVersion(this),
    platform: Platform.operatingSystem,
  );
}

int compareVersions(String version1, String version2) {
  List<int> parts(String value) => value
      .split('+')
      .first
      .split('-')
      .first
      .split('.')
      .map((part) => int.tryParse(part) ?? 0)
      .toList();

  int build(String value) => value.contains('+')
      ? int.tryParse(value.split('+').last) ?? 0
      : 0;

  final v1 = parts(version1);
  final v2 = parts(version2);
  for (var i = 0; i < (v1.length > v2.length ? v1.length : v2.length); i++) {
    final part1 = i < v1.length ? v1[i] : 0;
    final part2 = i < v2.length ? v2[i] : 0;
    if (part1 != part2) return part1.compareTo(part2);
  }
  return build(version1).compareTo(build(version2));
}

const releaseNotesBeginMarker = '<!-- flclash:changelog:begin -->';
const releaseNotesEndMarker = '<!-- flclash:changelog:end -->';

List<String> parseReleaseBody(String? body) {
  if (body == null) return [];
  final regex = RegExp(r'^[ \t]*-[ \t]+(.*)$', multiLine: true);
  return regex
      .allMatches(scopeReleaseNotes(body))
      .map((match) => match.group(1)?.trim() ?? '')
      .where((item) => item.isNotEmpty)
      .toList();
}

String scopeReleaseNotes(String body) {
  final begin = body.indexOf(releaseNotesBeginMarker);
  if (begin < 0) return body;
  final start = begin + releaseNotesBeginMarker.length;
  final end = body.indexOf(releaseNotesEndMarker, start);
  return end < 0 ? body.substring(start) : body.substring(start, end);
}
