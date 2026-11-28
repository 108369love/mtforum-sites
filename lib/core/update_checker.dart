import 'dart:convert';

import 'package:http/http.dart' as http;

import 'app_config.dart';

/// 一次更新检查的结果。
class UpdateInfo {
  const UpdateInfo({required this.version, required this.url, required this.notes});

  /// 发布页上的版本号（去掉前缀 v，例如 2.9.2）。
  final String version;
  final String url;
  final String notes;
}

/// 检查更新：比对 GitHub 仓库最新 release 和当前构建版本。
///
/// 本项目的 APK 由 GitHub Actions 打包发布，所以「检查更新」直接读 release 列表，
/// 比在应用里维护一套版本清单可靠。
class UpdateChecker {
  UpdateChecker._();

  /// 发布仓库（APK 与 release 都在这）。
  static const String repo = '108369love/mtforum-sites';

  static String get currentVersion => AppConfig.version;

  static Future<UpdateInfo?> check() async {
    final response = await http.get(
      Uri.parse('https://api.github.com/repos/$repo/releases/latest'),
      headers: <String, String>{
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'mtforum-client',
      },
    ).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw StateError('HTTP ${response.statusCode}');
    }
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map) return null;
    final tag = (decoded['tag_name'] as String? ?? '').replaceFirst(RegExp(r'^v'), '').trim();
    if (tag.isEmpty) return null;
    final url = decoded['html_url'] as String? ?? 'https://github.com/$repo/releases/latest';
    final notes = decoded['body'] as String? ?? '';
    if (!isNewer(tag, currentVersion)) return null;
    return UpdateInfo(version: tag, url: url, notes: notes.trim());
  }

  /// 版本号逐段比较（2.9.2 > 2.9.1）；当前是 dev 构建时永远当作最新，不打扰。
  static bool isNewer(String remote, String current) {
    if (current == 'dev' || current.isEmpty) return false;
    final a = _parts(remote);
    final b = _parts(current);
    final length = a.length > b.length ? a.length : b.length;
    for (var i = 0; i < length; i++) {
      final left = i < a.length ? a[i] : 0;
      final right = i < b.length ? b[i] : 0;
      if (left != right) return left > right;
    }
    return false;
  }

  static List<int> _parts(String version) {
    final cleaned = version.split('+').first;
    return cleaned
        .split('.')
        .map((part) => int.tryParse(part.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList();
  }
}
