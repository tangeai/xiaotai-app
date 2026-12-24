import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/core/ui/app_confirm_dialog.dart';
import 'package:thingconnect/features/devices/device_services.dart';
import 'package:thingconnect/features/devices/recognition_media.dart';
import 'package:thingconnect/features/devices/reminders.dart';

Future<T?> openDevicePage<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute<T>(builder: (_) => page));

class ActivityPage extends ConsumerStatefulWidget {
  const ActivityPage.records({this.device, super.key}) : history = false;
  const ActivityPage.conversations(String id, {super.key})
    : device = id,
      history = true;
  final String? device;
  final bool history;
  @override
  ConsumerState<ActivityPage> createState() => _ActivityState();
}

class _ActivityState extends ConsumerState<ActivityPage> {
  final items = <Json>[];
  int? cursor;
  int page = 1;
  String filter = '';
  bool busy = false, more = false;
  String? error;
  DeviceServices get api => ref.read(deviceServicesProvider);
  @override
  void initState() {
    super.initState();
    unawaited(load());
  }

  Future<void> load({bool next = false}) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final number = next ? page + 1 : 1;
      final result = widget.history
          ? await api.read(
              api.historyPath(widget.device!),
              query: {'page': number, 'page_size': 10},
            )
          : await api.read(
              recordsPath,
              query: {
                if (widget.device != null) 'device_id': widget.device,
                if (next) 'cursor': cursor,
                if (filter.isNotEmpty) 'status': filter,
              },
            );
      final batch = rows(result['items'] ?? []);
      if (!next) items.clear();
      items.addAll(batch);
      page = number;
      cursor = result['next_cursor'] as int?;
      more = widget.history ? result['has_more'] == true : (cursor ?? 0) > 0;
    } catch (e) {
      error = operationFailure(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> showEntry(Json entry) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = widget.history
          ? await api.messages(widget.device!, entry)
          : await api.read('$recordsPath/${segment(entry['public_id'])}');
      if (!mounted) return;
      final task = widget.history ? null : object(result['task']);
      final content = rows(
        widget.history ? result['items'] : task?['results'] ?? [],
      );
      setState(() => busy = false);
      final deleted = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (context) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  title: Text(widget.history ? '对话详情' : '识别详情'),
                  trailing: const CloseButton(),
                ),
                const Text('内容由 AI 生成，请注意核实。'),
                if (!widget.history)
                  RecognitionMedia(
                    path: '$recordsPath/${segment(entry['public_id'])}',
                    detail: result,
                  ),
                if (content.isEmpty) const Text('暂无内容'),
                for (final item in content) ...[
                  const Divider(),
                  if (widget.history) ...[
                    Text(
                      '${item['role'] == 'user' ? '用户' : 'AI'} · ${item['time'] ?? ''}',
                    ),
                    SelectableText('${item['content'] ?? ''}'),
                  ] else ...[
                    Text(
                      '${item['name'] ?? item['scheme_id'] ?? ''} · ${status(item['overall_status'] ?? item['status'])}',
                    ),
                    if (item['result'] case {'labels': final List labels})
                      Text(labels.whereType<String>().join(' · ')),
                    if (item['result'] case {'alarm': true}) const Text('异常告警'),
                    if (item['result'] case final Map value)
                      SelectableText(
                        '${value['summary'] ?? value['speech_text'] ?? ''}',
                      ),
                  ],
                ],
                if (content.firstOrNull?['asr'] case {'status': 'succeeded'})
                  _Transcript(
                    path:
                        '$recordsPath/${segment(entry['public_id'])}/segments',
                  ),
                if (widget.history)
                  TextButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('删除对话'),
                  ),
              ],
            ),
          ),
        ),
      );
      if (deleted == true &&
          mounted &&
          await showAppConfirmDialog(
            context,
            title: '删除对话',
            message: '删除后无法恢复，确定继续？',
            destructive: true,
          ) &&
          mounted) {
        setState(() => busy = true);
        await api.deleteConversation(widget.device!, entry);
        items.remove(entry);
        // A deletion shifts all subsequent page offsets.
        if (mounted) {
          page = 1;
          more = false;
          items.clear();
          final updated = await api.read(
            api.historyPath(widget.device!),
            query: {'page': 1, 'page_size': 10},
          );
          items.addAll(rows(updated['items'] ?? []));
          more = updated['has_more'] == true;
        }
      }
    } catch (e) {
      error = operationFailure(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String status(Object? value) =>
      const {
        'queued': '排队中',
        'processing': '识别中',
        'succeeded': '已完成',
        'partial_failed': '部分失败',
        'failed': '失败',
        'cancelled': '已取消',
      }[value] ??
      '状态未知';
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.history
            ? 'AI 对话记录'
            : widget.device == null
            ? '全部 AI 识别记录'
            : '识别记录',
      ),
      actions: [
        IconButton(
          onPressed: busy ? null : load,
          tooltip: '刷新',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.all(14),
      children: [
        if (!widget.history)
          DropdownButton<String>(
            value: filter,
            isExpanded: true,
            items: [
              const DropdownMenuItem(value: '', child: Text('全部状态')),
              for (final code in [
                'queued',
                'processing',
                'succeeded',
                'partial_failed',
                'failed',
                'cancelled',
                'unknown',
              ])
                DropdownMenuItem(value: code, child: Text(status(code))),
            ],
            onChanged: busy
                ? null
                : (value) {
                    if (value == null || value == filter) return;
                    filter = value;
                    items.clear();
                    more = false;
                    unawaited(load());
                  },
          ),
        if (error != null)
          ListTile(
            title: Text(error!),
            trailing: TextButton(
              onPressed: busy ? null : load,
              child: const Text('重试'),
            ),
          ),
        if (!busy && error == null && items.isEmpty)
          Center(child: Text(widget.history ? '暂无对话记录' : '暂无识别记录')),
        for (final row in items)
          Card(
            child: ListTile(
              onTap: busy ? null : () => showEntry(row),
              title: Text(
                widget.history
                    ? '${row['started_at'] ?? '时间未知'}'
                    : '${row['device_id']} · ${status(row['status'])}',
              ),
              subtitle: widget.history
                  ? null
                  : Text('${row['created_at'] ?? ''}'),
              trailing: const Icon(Icons.chevron_right),
            ),
          ),
        if (busy)
          const LinearProgressIndicator()
        else if (more)
          TextButton(
            onPressed: () => load(next: true),
            child: const Text('加载更多'),
          ),
      ],
    ),
  );
}

class RecognitionPage extends ConsumerStatefulWidget {
  const RecognitionPage(this.id, {required this.shared, super.key});
  final String id;
  final bool shared;
  @override
  ConsumerState<RecognitionPage> createState() => _RecognitionState();
}

class _RecognitionState extends ConsumerState<RecognitionPage> {
  Json? config;
  List<Json> catalog = [], selected = [];
  String? error;
  bool busy = false, conflict = false;
  DeviceServices get api => ref.read(deviceServicesProvider);
  @override
  void initState() {
    super.initState();
    unawaited(update());
  }

  Future<void> update({bool save = false}) async {
    if (busy || save && conflict) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final service = api;
      final result = save
          ? await service.saveRecognition(
              widget.id,
              selected,
              object(config!['policy'])['revision'] as int,
            )
          : await service.read(recognitionPath(widget.id));
      if (!mounted) return;
      if (!save) catalog = await service.list('/v1/recognition/types');
      config = result;
      conflict = false;
      selected = object(result['policy'])['enabled'] == true
          ? rows(result['schemes'] ?? [])
          : [];
      if (save && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('识别设置已保存')));
      }
    } catch (e) {
      error = operationFailure(e);
      if (e is AppFailure && e.businessCode == 40901) conflict = true;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final guest = widget.shared || config?['is_owner'] == false;
    final locked = busy || conflict;
    final usage = object(config?['usage'] ?? {});
    final policy = object(config?['policy'] ?? {});
    bool allowed(Json item) =>
        !guest ||
        item['owner_only'] != true &&
            (item['pipeline'] ?? 'audio_direct') == 'audio_direct';
    return Scaffold(
      appBar: AppBar(
        title: const Text('AI 识别'),
        actions: [
          TextButton(
            onPressed: () => openDevicePage<void>(
              context,
              ActivityPage.records(device: widget.id),
            ),
            child: const Text('识别记录'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          if (busy) const LinearProgressIndicator(),
          if (error != null)
            ListTile(
              title: Text(error!),
              trailing: TextButton(
                onPressed: busy ? null : update,
                child: const Text('重新加载'),
              ),
            ),
          if (config != null) ...[
            Text(
              '本月已用 ${usage['used'] ?? 0} / ${policy['monthly_limit'] ?? '—'} 次',
            ),
            if (!guest) ReminderSettings(device: widget.id),
            const Text('按勾选顺序识别，最多 8 项。全部取消并保存可关闭识别。'),
            for (final item in catalog.where(allowed))
              Builder(
                builder: (context) {
                  final i = selected.indexWhere(
                    (x) => x['scheme_id'] == item['scheme_id'],
                  );
                  return CheckboxListTile(
                    value: i >= 0,
                    title: Text('${i < 0 ? '' : '${i + 1}. '}${item['name']}'),
                    subtitle: item['description'] == null
                        ? null
                        : Text('${item['description']}'),
                    onChanged: locked || i < 0 && selected.length >= 8
                        ? null
                        : (value) => setState(() {
                            if (i < 0) {
                              selected.add(item);
                            } else {
                              selected.removeAt(i);
                            }
                          }),
                  );
                },
              ),
            if (catalog.where(allowed).isEmpty)
              const Text('暂无可用识别类型')
            else
              FilledButton(
                onPressed: locked ? null : () => update(save: true),
                child: const Text('保存设置'),
              ),
          ],
        ],
      ),
    );
  }
}

class _Transcript extends ConsumerStatefulWidget {
  const _Transcript({required this.path});
  final String path;
  @override
  ConsumerState<_Transcript> createState() => _TranscriptState();
}

class _TranscriptState extends ConsumerState<_Transcript> {
  final items = <Json>[];
  int? cursor;
  bool busy = false, loaded = false;
  String? error;
  Future<void> load() async {
    if (busy || (loaded && cursor == null)) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await ref
          .read(deviceServicesProvider)
          .read(widget.path, query: {if (cursor != null) 'cursor': cursor});
      if (!mounted) return;
      final next = result['next_cursor'] as int?;
      items.addAll(rows(result['items'] ?? []));
      cursor = next != null && next > 0 && next != cursor ? next : null;
      loaded = true;
    } catch (e) {
      error = operationFailure(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ExpansionTile(
    title: const Text('转写原文'),
    onExpansionChanged: (open) {
      if (open && !loaded) unawaited(load());
    },
    children: [
      for (final entry in items)
        ListTile(
          title: SelectableText('${entry['content'] ?? ''}'),
          subtitle: Text(
            [
              if (entry['speaker_id'] != null) '说话人 ${entry['speaker_id']}',
              if (entry['start_ms'] case final int ms)
                Duration(milliseconds: ms).toString().split('.').first,
            ].join(' · '),
          ),
        ),
      if (busy)
        const LinearProgressIndicator()
      else if (error != null)
        TextButton(onPressed: load, child: Text('$error · 重试'))
      else if (cursor != null)
        TextButton(onPressed: load, child: const Text('加载更多'))
      else if (loaded && items.isEmpty)
        const Text('暂无转写内容'),
    ],
  );
}
