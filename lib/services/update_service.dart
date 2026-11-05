import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class UpdateInfo {
  final String version;
  final String downloadUrl;
  final String releaseNotes;
  final DateTime releaseDate;

  UpdateInfo({
    required this.version,
    required this.downloadUrl,
    required this.releaseNotes,
    required this.releaseDate,
  });
}

class UpdateService {
  /// 当前应用版本号，由 [init] 从平台包信息读取
  ///
  /// WHY: 版本号唯一权威来源是 pubspec.yaml（构建时注入平台包信息），
  /// 启动时动态读取可避免每次发版手动同步硬编码常量（v3.3.0 曾因漏改
  /// 旧常量导致已发布应用内版本信息停留在上个版本）
  static String _currentVersion = '';

  static const String githubOwner = 'Wenhuang-Pan';
  static const String githubRepo = 'JiTour';
  static const String _releasesUrl =
      'https://api.github.com/repos/$githubOwner/$githubRepo/releases/latest';
  static const Duration _cacheDuration = Duration(hours: 1);

  /// 初始化：从平台包信息加载当前版本号
  ///
  /// WHY: 必须在 runApp 前调用（见 main.dart），否则用户快速打开设置页时
  /// [getVersion] 返回空字符串，界面只显示 "v" 而无具体版本。
  /// try-catch 防止 PackageInfo 读取异常时静默崩溃，降级返回 fallback。
  static Future<void> init() async {
    try {
      final info = await PackageInfo.fromPlatform();
      _currentVersion = info.version;
    } catch (e) {
      debugPrint('[UpdateService] 读取版本号失败: $e');
    }
  }

  static Future<UpdateInfo?> checkForUpdate(
      {bool ignoreSkip = false, bool forceRefresh = false}) async {
    if (!forceRefresh) {
      final cachedResult = await _getCachedUpdate();
      if (cachedResult != null) {
        if (!ignoreSkip) {
          final skippedVersion = await _getSkippedVersion();
          if (skippedVersion == cachedResult.version) {
            return null;
          }
        }
        return cachedResult;
      }
    }

    try {
      final response = await http.get(
        Uri.parse(_releasesUrl),
        headers: {'Accept': 'application/vnd.github.v3+json'},
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);

        String latestVersion = data['tag_name'] ?? '';
        if (latestVersion.startsWith('v')) {
          latestVersion = latestVersion.substring(1);
        }

        if (_compareVersions(latestVersion, _currentVersion) > 0) {
          if (!ignoreSkip) {
            final skippedVersion = await _getSkippedVersion();
            if (skippedVersion == latestVersion) {
              return null;
            }
          }

          String downloadUrl = '';
          final assets = data['assets'] as List? ?? [];
          for (var asset in assets) {
            final name = asset['name'] ?? '';
            if (name.endsWith('.apk') || name.contains('web')) {
              downloadUrl = asset['browser_download_url'] ?? '';
              break;
            }
          }

          if (downloadUrl.isEmpty && data['body'] != null) {
            final body = data['body'].toString();
            final urlMatch = RegExp(r'https?://[^\s]+').firstMatch(body);
            if (urlMatch != null) {
              downloadUrl = urlMatch.group(0) ?? '';
            }
          }

          if (downloadUrl.isEmpty) {
            downloadUrl =
                'https://github.com/$githubOwner/$githubRepo/releases/tag/v$latestVersion';
          }

          final updateInfo = UpdateInfo(
            version: latestVersion,
            downloadUrl: downloadUrl,
            releaseNotes: data['body'] ?? '',
            releaseDate:
                DateTime.tryParse(data['published_at'] ?? '') ?? DateTime.now(),
          );

          await _cacheUpdate(updateInfo);
          return updateInfo;
        }
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  static Future<void> _cacheUpdate(UpdateInfo updateInfo) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('update_cache_version', updateInfo.version);
    await prefs.setString('update_cache_download_url', updateInfo.downloadUrl);
    await prefs.setString(
        'update_cache_release_notes', updateInfo.releaseNotes);
    await prefs.setString(
        'update_cache_release_date', updateInfo.releaseDate.toIso8601String());
    await prefs.setInt(
        'update_cache_timestamp', DateTime.now().millisecondsSinceEpoch);
  }

  static Future<UpdateInfo?> _getCachedUpdate() async {
    final prefs = await SharedPreferences.getInstance();
    final timestamp = prefs.getInt('update_cache_timestamp');
    if (timestamp == null) return null;

    final cacheTime = DateTime.fromMillisecondsSinceEpoch(timestamp);
    if (DateTime.now().difference(cacheTime) > _cacheDuration) {
      return null;
    }

    final version = prefs.getString('update_cache_version');
    final downloadUrl = prefs.getString('update_cache_download_url');
    final releaseNotes = prefs.getString('update_cache_release_notes');
    final releaseDateStr = prefs.getString('update_cache_release_date');

    if (version != null && downloadUrl != null) {
      return UpdateInfo(
        version: version,
        downloadUrl: downloadUrl,
        releaseNotes: releaseNotes ?? '',
        releaseDate: DateTime.tryParse(releaseDateStr ?? '') ?? DateTime.now(),
      );
    }
    return null;
  }

  static Future<void> skipVersion(String version) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('skipped_update_version', version);
  }

  static Future<void> clearSkip() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('skipped_update_version');
  }

  static Future<String?> _getSkippedVersion() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('skipped_update_version');
  }

  static int _compareVersions(String v1, String v2) {
    final parts1 = v1.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final parts2 = v2.split('.').map((e) => int.tryParse(e) ?? 0).toList();

    for (var i = 0; i < 3; i++) {
      final p1 = i < parts1.length ? parts1[i] : 0;
      final p2 = i < parts2.length ? parts2[i] : 0;
      if (p1 > p2) return 1;
      if (p1 < p2) return -1;
    }
    return 0;
  }

  /// 获取当前应用版本号
  ///
  /// WHY: 正常情况下由 [init] 在 runApp 前从平台包信息加载；
  /// 极端情况（PackageInfo 异常/未初始化）返回 fallback，
  /// 避免界面只显示 "v" 无具体版本号（v3.5.2 修复）。
  static String getVersion() {
    if (_currentVersion.isNotEmpty) return _currentVersion;
    return '3.5.2'; // fallback: 当前发版硬编码兜底
  }
}
