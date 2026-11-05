import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// GitHub Release 下载加速节点定义
///
/// WHY: 国内直连 GitHub Release 下载速度通常只有几十 KB/s，
/// 通过国内代理节点中转可提升到 MB/s 级。每个节点稳定性不同，
/// 允许用户手动切换；默认用 gh-proxy.com，不行就换。
class GithubProxy {
  final String id;
  final String name;
  final String prefix;

  const GithubProxy({
    required this.id,
    required this.name,
    required this.prefix,
  });
}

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

  /// GitHub 加速节点列表
  ///
  /// WHY: 内置多个国内节点供用户选择——不同地区/运营商速度差异大，
  /// 没有哪个是"绝对最快"的，所以让用户自己选；带 "direct" 选项表示
  /// 不走代理直连 GitHub（海外用户或节点全部挂掉时的兜底）。
  static const List<GithubProxy> proxyList = [
    GithubProxy(id: 'direct', name: '直连 GitHub', prefix: ''),
    GithubProxy(id: 'gh-proxy', name: 'gh-proxy.com（推荐）', prefix: 'https://gh-proxy.com/'),
    GithubProxy(id: 'mirror-ghproxy', name: 'mirror.ghproxy.com', prefix: 'https://mirror.ghproxy.com/'),
    GithubProxy(id: 'ghproxy-net', name: 'ghproxy.net', prefix: 'https://ghproxy.net/'),
    GithubProxy(id: 'gh-proxy-cc', name: 'gh-proxy.cc', prefix: 'https://gh-proxy.cc/'),
    GithubProxy(id: 'gh-proxy-ygxz', name: 'gh-proxy.ygxz.in', prefix: 'https://gh-proxy.ygxz.in/'),
  ];

  static const String _kProxyKey = 'github_download_proxy';
  static const String _kDefaultProxy = 'gh-proxy';

  /// 获取当前选中的加速节点
  static Future<GithubProxy> getCurrentProxy() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString(_kProxyKey) ?? _kDefaultProxy;
    return proxyList.firstWhere(
      (p) => p.id == id,
      orElse: () => proxyList.first,
    );
  }

  /// 保存用户选择的加速节点
  static Future<void> setCurrentProxy(String id) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kProxyKey, id);
  }

  /// 用当前代理节点把原始 GitHub URL 转换成加速 URL
  ///
  /// WHY: 只处理 github.com 的 releases/download 链接，
  /// 其他 URL（如 GitHub API）保持原样，避免 API 请求走代理出问题。
  ///
  /// @param originalUrl GitHub 原始下载链接
  /// @param proxy 要使用的代理节点，null 则读用户保存的当前选择
  /// @return 转换后的加速 URL；直连模式或非 GitHub 链接返回原 URL
  static String applyProxy(String originalUrl, {GithubProxy? proxy}) {
    if (originalUrl.isEmpty) return originalUrl;
    final p = proxy;
    if (p == null || p.prefix.isEmpty) return originalUrl;
    // WHY: 只代理 GitHub Releases 下载，不动 API 和其他域名
    if (!originalUrl.contains('github.com')) return originalUrl;
    return '${p.prefix}$originalUrl';
  }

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
