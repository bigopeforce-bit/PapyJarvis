import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'settings_service.dart';

/// A release found on GitHub that is newer than the installed build.
class AppUpdateInfo {
  final String latestVersion;
  final String releaseName;
  final String notes;
  final String releaseUrl;
  final String? apkUrl;
  final DateTime? publishedAt;

  const AppUpdateInfo({
    required this.latestVersion,
    required this.releaseName,
    required this.notes,
    required this.releaseUrl,
    this.apkUrl,
    this.publishedAt,
  });
}

/// Outcome of a [AppUpdateService.checkForUpdate] call.
class AppUpdateCheckResult {
  final String currentVersion;
  final AppUpdateInfo? update;

  const AppUpdateCheckResult({
    required this.currentVersion,
    this.update,
  });

  bool get updateAvailable => update != null;
}

/// Checks GitHub Releases for a newer PapyJarvis build.
///
/// The current version is read from Android itself (via the
/// `com.papyjarvis/accessibility` channel's `getAppVersion`) so it can
/// never drift from the installed APK. The check is a single HTTPS GET to
/// the public GitHub API; nothing about the user or device is sent.
class AppUpdateService {
  AppUpdateService._();
  static final AppUpdateService instance = AppUpdateService._();

  static const _channel = MethodChannel('com.papyjarvis/accessibility');
  static const _latestReleaseUrl =
      'https://api.github.com/repos/bigopeforce-bit/PapyJarvis/releases/latest';

  /// Installed version as "versionName+versionCode" (e.g. "1.1.0+3"),
  /// or a plain versionName when only that is available.
  Future<String> currentVersion() async {
    try {
      final result =
          await _channel.invokeMapMethod<String, dynamic>('getAppVersion');
      final name = result?['versionName']?.toString();
      final code = result?['versionCode'];
      if (name != null && name.isNotEmpty) {
        return code == null ? name : '$name+$code';
      }
    } catch (_) {}
    return '1.1.0+5';
  }

  /// Fetches the latest GitHub release and compares it with the installed
  /// build. Returns a result whose [AppUpdateCheckResult.update] is
  /// non-null only when a strictly newer release exists.
  /// Throws on network/HTTP problems so the UI can show the error.
  Future<AppUpdateCheckResult> checkForUpdate() async {
    final current = await currentVersion();
    final response = await http
        .get(
          Uri.parse(_latestReleaseUrl),
          headers: {
            'Accept': 'application/vnd.github+json',
            'User-Agent': 'PapyJarvis-Android',
          },
        )
        .timeout(const Duration(seconds: 15));

    if (response.statusCode == 404) {
      // No published releases yet — that is "up to date", not an error.
      await SettingsService.instance.setLastUpdateCheckAt(DateTime.now());
      return AppUpdateCheckResult(currentVersion: current);
    }
    if (response.statusCode != 200) {
      throw Exception('GitHub returned HTTP ${response.statusCode}');
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map) {
      throw const FormatException('Unexpected release payload.');
    }
    final release = decoded.map((k, v) => MapEntry('$k', v));
    final tag = release['tag_name']?.toString() ?? '';

    await SettingsService.instance.setLastUpdateCheckAt(DateTime.now());

    if (!isNewer(tag, current)) {
      return AppUpdateCheckResult(currentVersion: current);
    }

    String? apkUrl;
    final assets = release['assets'];
    if (assets is List) {
      for (final asset in assets) {
        if (asset is Map) {
          final url = asset['browser_download_url']?.toString();
          final name = asset['name']?.toString() ?? '';
          if (url != null && name.toLowerCase().endsWith('.apk')) {
            apkUrl = url;
            break;
          }
        }
      }
    }

    return AppUpdateCheckResult(
      currentVersion: current,
      update: AppUpdateInfo(
        latestVersion: _normalize(tag),
        releaseName: release['name']?.toString() ?? tag,
        notes: release['body']?.toString() ?? '',
        releaseUrl: release['html_url']?.toString() ?? '',
        apkUrl: apkUrl,
        publishedAt: DateTime.tryParse(
          release['published_at']?.toString() ?? '',
        ),
      ),
    );
  }

  static String _normalize(String version) =>
      version.trim().replaceFirst(RegExp(r'^v'), '');

  /// True when [candidate] (a release tag such as "v1.2.0+5") is strictly
  /// newer than [current] (such as "1.1.0+3"). Compares numeric version
  /// parts first, then the build number after '+'.
  static bool isNewer(String candidate, String current) {
    final a = _parse(_normalize(candidate));
    final b = _parse(_normalize(current));
    if (a == null || b == null) return false;
    final length = a.length > b.length ? a.length : b.length;
    for (var i = 0; i < length; i++) {
      final av = i < a.length ? a[i] : 0;
      final bv = i < b.length ? b[i] : 0;
      if (av != bv) return av > bv;
    }
    return false;
  }

  /// "1.2.0+5" -> [1, 2, 0, 5]; anything unparsable -> null.
  static List<int>? _parse(String version) {
    final tokens = version.split('+');
    final numbers = <int>[];
    for (var i = 0; i < tokens.length; i++) {
      for (final piece in tokens[i].split('.')) {
        if (!RegExp(r'^\d+$').hasMatch(piece)) return null;
        numbers.add(int.parse(piece));
      }
    }
    return numbers.isEmpty ? null : numbers;
  }
}
