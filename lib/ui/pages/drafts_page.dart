import 'package:flutter/material.dart';

import '../../core/http_session.dart';
import '../../data/forum_repository.dart';
import '../../data/models.dart';
import '../navigation/app_routes.dart';

/// 站点草稿箱：发帖页存进论坛账号的草稿，在这里统一管理。
///
/// 草稿在 Discuz 里就是一篇 `invisible = -3` 的帖子，所以读要靠 guide 的
/// `filter=save` 列表，改/删/发都要打开它对应的编辑表单（详见
/// `ForumRepository.fetchDrafts` 那一段的说明）。
class DraftsPage extends StatefulWidget {
  const DraftsPage({super.key});

  @override
  State<DraftsPage> createState() => _DraftsPageState();
}

Route<void> draftsRoute() => appRoute<void>(builder: (_) => const DraftsPage());

class _DraftsPageState extends State<DraftsPage> {
  final ForumRepository _repo = ForumRepository.instance;

  List<ForumDraft> _drafts = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final drafts = await _repo.fetchDrafts();
      if (!mounted) return;
      setState(() {
        _drafts = drafts;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is SiteException ? error.message : '读草稿箱失败：$error';
        _loading = false;
      });
    }
  }

  void _toast(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _open(ForumDraft draft) async {
    final changed = await Navigator.of(context).push<bool>(
      appRoute<bool>(builder: (_) => DraftEditorPage(draft: draft)),
    );
    if (changed == true) await _load();
  }

  Future<void> _delete(ForumDraft draft) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除草稿'),
        content: Text('确定删除「${draft.subject}」这篇草稿？删除后无法恢复。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('删除')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      // 删草稿走编辑表单，得先拿到 pid 和 formhash。
      final form = await _repo.fetchDraftForm(tid: draft.tid, fid: draft.fid);
      await _repo.deleteDraft(
        fid: form.fid,
        tid: draft.tid,
        pid: form.pid,
        formhash: form.formhash,
        subject: form.subject,
        message: form.message,
      );
      if (!mounted) return;
      _toast('草稿已删除');
      await _load();
    } catch (error) {
      if (!mounted) return;
      _toast(error is SiteException ? error.message : '删除失败：$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('草稿箱'),
        actions: [
          IconButton(tooltip: '刷新', onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: _buildBody(scheme),
    );
  }

  Widget _buildBody(ColorScheme scheme) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: scheme.error)),
              const SizedBox(height: 16),
              FilledButton(onPressed: _load, child: const Text('重试')),
            ],
          ),
        ),
      );
    }
    if (_drafts.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            '草稿箱是空的\n发帖页点「草稿」可以存到站点',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, height: 1.7, color: scheme.onSurfaceVariant),
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        itemCount: _drafts.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final draft = _drafts[index];
          final meta = [
            if (draft.boardName.isNotEmpty) draft.boardName,
            if (draft.timeText.isNotEmpty) draft.timeText,
          ].join(' · ');
          return Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => _open(draft),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            draft.subject,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.4),
                          ),
                          if (meta.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(meta, style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant)),
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: '删除',
                      onPressed: () => _delete(draft),
                      icon: Icon(Icons.delete_outline_rounded, size: 20, color: scheme.outline),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// 单篇草稿的编辑页：改完可以选择「继续存草稿」还是「直接发布」。
class DraftEditorPage extends StatefulWidget {
  const DraftEditorPage({super.key, required this.draft});

  final ForumDraft draft;

  @override
  State<DraftEditorPage> createState() => _DraftEditorPageState();
}

class _DraftEditorPageState extends State<DraftEditorPage> {
  final ForumRepository _repo = ForumRepository.instance;
  final TextEditingController _subject = TextEditingController();
  final TextEditingController _message = TextEditingController();

  bool _loading = true;
  bool _busy = false;
  String? _error;
  int _fid = 0;
  int _pid = 0;
  String _formhash = '';

  @override
  void initState() {
    super.initState();
    _fid = widget.draft.fid;
    _load();
  }

  @override
  void dispose() {
    _subject.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final form = await _repo.fetchDraftForm(tid: widget.draft.tid, fid: _fid);
      if (!mounted) return;
      _subject.text = form.subject;
      _message.text = form.message;
      setState(() {
        _fid = form.fid;
        _pid = form.pid;
        _formhash = form.formhash;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is SiteException ? error.message : '打不开这篇草稿：$error';
        _loading = false;
      });
    }
  }

  void _toast(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _submit({required bool publish}) async {
    if (_busy) return;
    final subject = _subject.text.trim();
    final message = _message.text.trim();
    if (subject.isEmpty) {
      _toast('标题不能为空');
      return;
    }
    if (message.isEmpty) {
      _toast('正文不能为空');
      return;
    }
    setState(() => _busy = true);
    // 成功要 pop 回列表，提示得挂在上一层的 messenger 上，先取出来。
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result = await _repo.updateDraft(
        fid: _fid,
        tid: widget.draft.tid,
        pid: _pid,
        subject: subject,
        message: message,
        formhash: _formhash,
        publish: publish,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(result)));
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast(error is SiteException ? error.message : '${publish ? '发布' : '保存'}失败：$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('编辑草稿'),
        actions: [
          TextButton(
            onPressed: _busy || _loading ? null : () => _submit(publish: false),
            child: const Text('保存'),
          ),
        ],
      ),
      body: _buildBody(scheme),
      bottomNavigationBar: _loading || _error != null
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: SizedBox(
                height: 46,
                child: FilledButton.icon(
                  onPressed: _busy ? null : () => _submit(publish: true),
                  icon: _busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.send_rounded, size: 18),
                  label: Text(_busy ? '处理中…' : '发布'),
                ),
              ),
            ),
    );
  }

  Widget _buildBody(ColorScheme scheme) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: scheme.error)),
              const SizedBox(height: 16),
              FilledButton(onPressed: _load, child: const Text('重试')),
            ],
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        TextField(
          controller: _subject,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(labelText: '标题', border: OutlineInputBorder()),
          maxLength: 80,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _message,
          minLines: 12,
          maxLines: null,
          keyboardType: TextInputType.multiline,
          decoration: const InputDecoration(
            labelText: '正文',
            border: OutlineInputBorder(),
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          '草稿只存在论坛账号里，换设备登录也能看到。点「发布」会直接发到原板块。',
          style: TextStyle(fontSize: 11.5, color: scheme.outline, height: 1.6),
        ),
      ],
    );
  }
}
