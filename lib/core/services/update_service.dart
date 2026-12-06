import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

/// Where this build came from; set at build time with
/// `--dart-define=UNITS_CHANNEL=play` (Google Play) or `github` (default).
enum UpdateChannel {
  github,
  play;

  static UpdateChannel get current =>
      const String.fromEnvironment('UNITS_CHANNEL') == 'play'
      ? UpdateChannel.play
      : UpdateChannel.github;
}

/// Platforms that get release downloads.
enum UpdatePlatform {
  android,
  windows,
  macos,
  linux,
  ios,
  unsupported;

  static UpdatePlatform get current {
    if (kIsWeb) return UpdatePlatform.unsupported;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => UpdatePlatform.android,
      TargetPlatform.windows => UpdatePlatform.windows,
      TargetPlatform.macOS => UpdatePlatform.macos,
      TargetPlatform.linux => UpdatePlatform.linux,
      TargetPlatform.iOS => UpdatePlatform.ios,
      _ => UpdatePlatform.unsupported,
    };
  }
}

/// Semantic version (`2.1.0`, `v2.1.0`, `2.1.0+20100`, `2.1.0-beta.1`).
@immutable
class AppVersion implements Comparable<AppVersion> {
  const AppVersion(this.major, this.minor, this.patch, [this.preRelease = '']);

  final int major;
  final int minor;
  final int patch;

  /// Empty for a final release; a pre-release sorts before its final version.
  final String preRelease;

  static final _pattern = RegExp(
    r'^v?(\d+)(?:\.(\d+))?(?:\.(\d+))?(?:-([0-9A-Za-z.-]+))?(?:\+.*)?$',
  );

  static AppVersion? tryParse(String text) {
    final match = _pattern.firstMatch(text.trim());
    if (match == null) return null;
    return AppVersion(
      int.parse(match.group(1)!),
      int.tryParse(match.group(2) ?? '') ?? 0,
      int.tryParse(match.group(3) ?? '') ?? 0,
      match.group(4) ?? '',
    );
  }

  @override
  int compareTo(AppVersion other) {
    for (final (a, b) in [
      (major, other.major),
      (minor, other.minor),
      (patch, other.patch),
    ]) {
      if (a != b) return a.compareTo(b);
    }
    if (preRelease == other.preRelease) return 0;
    if (preRelease.isEmpty) return 1;
    if (other.preRelease.isEmpty) return -1;
    return preRelease.compareTo(other.preRelease);
  }

  bool operator >(AppVersion other) => compareTo(other) > 0;

  @override
  bool operator ==(Object other) =>
      other is AppVersion && compareTo(other) == 0;

  @override
  int get hashCode => Object.hash(major, minor, patch, preRelease);

  @override
  String toString() =>
      '$major.$minor.$patch${preRelease.isEmpty ? '' : '-$preRelease'}';
}

@immutable
class ReleaseAsset {
  const ReleaseAsset({required this.name, required this.url, this.size = 0});

  final String name;
  final Uri url;
  final int size;
}

@immutable
class ReleaseInfo {
  const ReleaseInfo({
    required this.tag,
    required this.version,
    required this.pageUrl,
    this.name = '',
    this.notes = '',
    this.assets = const [],
    this.publishedAt,
  });

  final String tag;
  final AppVersion version;
  final String name;
  final String notes;
  final Uri pageUrl;
  final List<ReleaseAsset> assets;
  final DateTime? publishedAt;

  static ReleaseInfo? fromJson(Map<String, dynamic> json) {
    final tag = json['tag_name']?.toString() ?? '';
    final version = AppVersion.tryParse(tag);
    final page = Uri.tryParse(json['html_url']?.toString() ?? '');
    if (version == null || page == null) return null;
    final assets = <ReleaseAsset>[
      for (final raw in (json['assets'] as List? ?? const []))
        if (raw is Map &&
            Uri.tryParse(raw['browser_download_url']?.toString() ?? '') != null)
          ReleaseAsset(
            name: raw['name']?.toString() ?? '',
            url: Uri.parse(raw['browser_download_url'].toString()),
            size: (raw['size'] as num?)?.toInt() ?? 0,
          ),
    ];
    return ReleaseInfo(
      tag: tag,
      version: version,
      name: json['name']?.toString() ?? tag,
      notes: json['body']?.toString() ?? '',
      pageUrl: page,
      assets: assets,
      publishedAt: DateTime.tryParse(json['published_at']?.toString() ?? ''),
    );
  }
}

/// A newer release than the running app.
@immutable
class UpdateInfo {
  const UpdateInfo({required this.current, required this.release, this.asset});

  final AppVersion current;
  final ReleaseInfo release;

  /// The download for this platform, if the release has one.
  final ReleaseAsset? asset;

  /// Where "Update" leads: the platform download, else the release page.
  Uri get downloadUrl => asset?.url ?? release.pageUrl;
}

/// Checks GitHub Releases for a newer version.
///
/// Works without a token once the repository is public; for a private
/// repository (or without network) GitHub answers 404 and there is simply
/// no update.
class UpdateService {
  UpdateService({http.Client? client, this.repository = defaultRepository})
    : _client = client ?? http.Client();

  static const defaultRepository = 'NairolfDev/Schulpult';

  final http.Client _client;
  final String repository;

  Uri get _latestUrl =>
      Uri.https('api.github.com', '/repos/$repository/releases/latest');

  /// Latest published (non-draft, non-pre-release) release, or `null`.
  Future<ReleaseInfo?> fetchLatest() async {
    final response = await _client
        .get(
          _latestUrl,
          headers: const {
            'Accept': 'application/vnd.github+json',
            'X-GitHub-Api-Version': '2022-11-28',
            'User-Agent': 'Schulpult-App',
          },
        )
        .timeout(const Duration(seconds: 15));
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) {
      throw UpdateCheckException('HTTP ${response.statusCode}');
    }
    final decoded = jsonDecode(
      utf8.decode(response.bodyBytes, allowMalformed: true),
    );
    if (decoded is! Map<String, dynamic>) return null;
    return ReleaseInfo.fromJson(decoded);
  }

  /// A newer release for [platform] than [currentVersion], else `null`.
  Future<UpdateInfo?> check({
    required String currentVersion,
    UpdatePlatform? platform,
  }) async {
    final target = platform ?? UpdatePlatform.current;
    if (target == UpdatePlatform.unsupported) return null;
    final current = AppVersion.tryParse(currentVersion);
    if (current == null) return null;
    final release = await fetchLatest();
    if (release == null || !(release.version > current)) return null;
    return UpdateInfo(
      current: current,
      release: release,
      asset: pickAsset(release.assets, target),
    );
  }

  /// Picks the download for [platform] by the release workflow's file names
  /// (`Schulpult-<version>-android.apk`, `…-windows-setup.exe`, …).
  static ReleaseAsset? pickAsset(
    List<ReleaseAsset> assets,
    UpdatePlatform platform,
  ) {
    ReleaseAsset? find(bool Function(String name) test) {
      for (final asset in assets) {
        if (test(asset.name.toLowerCase())) return asset;
      }
      return null;
    }

    return switch (platform) {
      UpdatePlatform.android => find((n) => n.endsWith('-android.apk')),
      UpdatePlatform.windows =>
        find((n) => n.endsWith('-windows-setup.exe')) ??
            find((n) => n.endsWith('-windows.zip')),
      UpdatePlatform.macos =>
        find((n) => n.endsWith('-macos.dmg')) ??
            find((n) => n.endsWith('-macos.zip')),
      UpdatePlatform.linux => find((n) => n.endsWith('-linux-x64.tar.gz')),
      // Sideloaded iOS builds are re-signed by the user: send them to the page.
      UpdatePlatform.ios || UpdatePlatform.unsupported => null,
    };
  }

  /// Version of the running app (from the platform's package metadata).
  static Future<String> installedVersion() async {
    try {
      return (await PackageInfo.fromPlatform()).version;
    } catch (_) {
      return fallbackVersion;
    }
  }

  /// Used where package metadata is unavailable (tests).
  static const fallbackVersion = '2.0.0';

  /// Release notes shortened for a dialog: Markdown markers removed.
  static String shortNotes(String notes, {int maxLength = 600}) {
    final lines = notes
        .split('\n')
        .map(
          (l) => l
              .replaceAll(RegExp(r'^#+\s*'), '')
              .replaceAll(RegExp(r'\*\*|__|`'), '')
              .trimRight(),
        )
        .where((l) => !l.startsWith('|') && !l.startsWith('<!--'))
        .toList();
    var text = lines.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
    if (text.length > maxLength) {
      text = '${text.substring(0, maxLength).trimRight()}…';
    }
    return text;
  }

  void close() => _client.close();
}

class UpdateCheckException implements Exception {
  const UpdateCheckException(this.message);

  final String message;

  @override
  String toString() => 'UpdateCheckException: $message';
}
