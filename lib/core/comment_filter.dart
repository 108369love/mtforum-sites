import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 一条评论屏蔽规则：关键词或正则。
class CommentFilterRule {
  const CommentFilterRule({required this.pattern, this.isRegex = false});

  final String pattern;
  final bool isRegex;

  Map<String, Object?> toJson() => <String, Object?>{'p': pattern, 'r': isRegex};

  static CommentFilterRule? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final pattern = raw['p'];
    if (pattern is! String || pattern.isEmpty) return null;
    return CommentFilterRule(pattern: pattern, isRegex: raw['r'] == true);
  }

  /// 正则写错时返回 null，不把坏规则当成"匹配一切"。
  RegExp? compile() {
    if (!isRegex) return null;
    try {
      return RegExp(pattern, caseSensitive: false);
    } catch (_) {
      return null;
    }
  }
}

/// 评论屏蔽：关键词（包含即命中）或正则，规则存在本机。
///
/// 站点没有这个能力，纯粹是本地过滤：命中的楼层不渲染，页面上只报「已屏蔽 N 条」。
class CommentFilterStore {
  CommentFilterStore._();

  static const String _rulesKey = 'mt_forum_comment_filters';
  static const String _enabledKey = 'mt_forum_comment_filter_enabled';

  static final List<CommentFilterRule> rules = <CommentFilterRule>[];
  static bool enabled = true;
  static bool _loaded = false;

  static Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      enabled = prefs.getBool(_enabledKey) ?? true;
      final raw = prefs.getString(_rulesKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      rules
        ..clear()
        ..addAll(decoded.map(CommentFilterRule.fromJson).whereType<CommentFilterRule>());
    } catch (_) {
      // 读失败就当成没有规则，不影响正常浏览。
    }
  }

  static Future<void> save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_enabledKey, enabled);
      await prefs.setString(_rulesKey, jsonEncode(rules.map((rule) => rule.toJson()).toList()));
    } catch (_) {
      // 存不下也不该阻断界面操作。
    }
  }

  static Future<void> setEnabled(bool value) async {
    enabled = value;
    await save();
  }

  static Future<void> add(CommentFilterRule rule) async {
    rules.add(rule);
    await save();
  }

  static Future<void> removeAt(int index) async {
    if (index < 0 || index >= rules.length) return;
    rules.removeAt(index);
    await save();
  }

  /// 命中任意一条规则就屏蔽。
  static bool blocked(String text) {
    if (!enabled || rules.isEmpty || text.isEmpty) return false;
    final haystack = text.toLowerCase();
    for (final rule in rules) {
      if (rule.isRegex) {
        final pattern = rule.compile();
        if (pattern != null && pattern.hasMatch(text)) return true;
      } else if (haystack.contains(rule.pattern.toLowerCase())) {
        return true;
      }
    }
    return false;
  }
}
