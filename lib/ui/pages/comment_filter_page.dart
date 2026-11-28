import 'package:flutter/material.dart';

import '../../core/comment_filter.dart';
import '../navigation/app_routes.dart';

/// 评论屏蔽规则管理：关键词或正则，命中就不显示该楼层。
class CommentFilterPage extends StatefulWidget {
  const CommentFilterPage({super.key});

  @override
  State<CommentFilterPage> createState() => _CommentFilterPageState();
}

class _CommentFilterPageState extends State<CommentFilterPage> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await CommentFilterStore.ensureLoaded();
    if (!mounted) return;
    setState(() => _loading = false);
  }

  Future<void> _addRule() async {
    final controller = TextEditingController();
    var isRegex = false;
    final added = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: const Text('添加屏蔽规则'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: controller,
                autofocus: true,
                maxLength: 100,
                decoration: const InputDecoration(
                  labelText: '关键词或正则表达式',
                  hintText: r'例如：加微信 / ^(.{0,3})$',
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('按正则匹配'),
                value: isRegex,
                onChanged: (value) => setDialog(() => isRegex = value),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('取消')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('添加')),
          ],
        ),
      ),
    );
    if (added != true) {
      controller.dispose();
      return;
    }
    final pattern = controller.text.trim();
    controller.dispose();
    if (pattern.isEmpty) return;
    if (isRegex) {
      try {
        RegExp(pattern);
      } catch (_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text('正则表达式无效')));
        return;
      }
    }
    await CommentFilterStore.add(CommentFilterRule(pattern: pattern, isRegex: isRegex));
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _remove(int index) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除规则'),
        content: Text('确定删除「${CommentFilterStore.rules[index].pattern}」这条规则？'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('删除')),
        ],
      ),
    );
    if (confirmed != true) return;
    await CommentFilterStore.removeAt(index);
    if (!mounted) return;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rules = CommentFilterStore.rules;
    return Scaffold(
      appBar: AppBar(
        title: const Text('评论屏蔽'),
        actions: [
          IconButton(tooltip: '添加规则', onPressed: _addRule, icon: const Icon(Icons.add_rounded)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('启用评论屏蔽'),
                  subtitle: const Text('命中规则的回复不显示；楼主楼层始终保留'),
                  value: CommentFilterStore.enabled,
                  onChanged: (value) async {
                    await CommentFilterStore.setEnabled(value);
                    if (!mounted) return;
                    setState(() {});
                  },
                ),
                Divider(color: scheme.outlineVariant.withValues(alpha: 0.5)),
                if (rules.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40),
                    child: Center(
                      child: Text(
                        '还没有规则\n点右上角 + 添加关键词或正则',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, height: 1.7, color: scheme.onSurfaceVariant),
                      ),
                    ),
                  )
                else
                  for (var i = 0; i < rules.length; i++)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        rules[i].isRegex ? Icons.code_rounded : Icons.text_fields_rounded,
                        size: 20,
                        color: scheme.primary,
                      ),
                      title: Text(rules[i].pattern, style: const TextStyle(fontSize: 14)),
                      subtitle: Text(rules[i].isRegex ? '正则' : '关键词', style: const TextStyle(fontSize: 11)),
                      trailing: IconButton(
                        tooltip: '删除',
                        onPressed: () => _remove(i),
                        icon: const Icon(Icons.delete_outline_rounded, size: 20),
                      ),
                    ),
                const SizedBox(height: 18),
                Text(
                  '规则只在本机生效，不会同步到站点；支持最多 50 条、每条 100 字。',
                  style: TextStyle(fontSize: 11, height: 1.6, color: scheme.outline),
                ),
              ],
            ),
    );
  }
}

/// 打开规则页（统一走命名路由，和项目里其它页面一致）。
Route<void> commentFilterRoute() => appRoute(builder: (_) => const CommentFilterPage());
