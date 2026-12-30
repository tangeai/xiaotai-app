import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/core/ui/app_confirm_dialog.dart';
import 'package:thingconnect/features/devices/device_controllers.dart';
import 'package:thingconnect/features/devices/device_services.dart';
import 'package:thingconnect/features/devices/recognition_media.dart';
import 'package:thingconnect/features/devices/reminders.dart';

Future<T?> openDevicePage<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute<T>(builder: (_) => page));

class _AiNotice extends StatelessWidget {
  const _AiNotice(this.message);
  final String message;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(vertical: 10),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.infoSoft,
      border: Border.all(color: AppColors.infoBorder),
      borderRadius: BorderRadius.circular(AppRadii.control),
    ),
    child: Text(message, style: const TextStyle(color: AppColors.info)),
  );
}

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
  String filter = '', pipeline = '', device = '';
  DateTime? start, end;
  bool expanded = false;
  int duration = 0;
  static const ranges = [
    (0, 59999),
    (60000, 300000),
    (300001, 1800000),
    (1800001, null),
  ];
  void change(VoidCallback update) {
    if (busy) return;
    setState(() {
      update();
      items.clear();
      more = false;
      cursor = null;
    });
    unawaited(load());
  }

  Future<void> pick(bool from) async {
    final day = await showDatePicker(
      context: context,
      firstDate: from ? DateTime(2000) : start ?? DateTime(2000),
      lastDate: from ? end ?? DateTime.now() : DateTime.now(),
      initialDate: from
          ? start ?? end ?? DateTime.now()
          : end ?? DateTime.now(),
    );
    if (!mounted || day == null) return;
    change(() {
      if (from) {
        start = day;
      } else {
        end = day;
      }
    });
  }

  bool busy = false, more = false;
  String? error;
  DeviceServices get api => ref.read(deviceServicesProvider);
  @override
  void initState() {
    super.initState();
    device = widget.device ?? "";
    unawaited(load());
  }

  Future<void> load({bool next = false, int? target}) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final number =
          target ??
          (next
              ? page + 1
              : widget.history
              ? page
              : 1);
      final result = widget.history
          ? await api.read(
              api.historyPath(widget.device!),
              query: {'page': number, 'page_size': 10},
            )
          : await api.read(
              recordsPath,
              query: {
                if (device.isNotEmpty) 'device_id': device,
                if (pipeline.isNotEmpty) 'pipeline': pipeline,
                if (duration > 0) ...{
                  'min_duration_ms': ranges[duration - 1].$1,
                  if (ranges[duration - 1].$2 != null)
                    'max_duration_ms': ranges[duration - 1].$2,
                },
                if (start != null)
                  'start_time': start!.toUtc().toIso8601String(),
                if (end != null)
                  'end_time': DateTime(
                    end!.year,
                    end!.month,
                    end!.day + 1,
                  ).toUtc().toIso8601String(),
                if (next) 'cursor': cursor,
                if (filter.isNotEmpty) 'status': filter,
              },
            );
      final batch = rows(result['items'] ?? []);
      if (!next || widget.history) items.clear();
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

  int readGeneration = 0;
  Json? conversation;
  List<Json>? messages;
  bool deleting = false;
  String? messageError;
  void closeConversation() {
    if (deleting) return;
    setState(() {
      readGeneration++;
      conversation = null;
      messages = null;
      messageError = null;
    });
  }

  Future<void> readConversation(Json entry) async {
    if (conversation != null && messageError == null) return;
    setState(() {
      conversation = entry;
      messageError = null;
      messages = null;
    });
    final generation = ++readGeneration;
    try {
      final data = await api.messages(widget.device!, entry);
      if (mounted && generation == readGeneration) {
        setState(() => messages = rows(data['items'] ?? []));
      }
    } catch (e) {
      if (mounted && generation == readGeneration) {
        setState(() => messageError = operationFailure(e));
      }
    }
  }

  Future<void> removeConversation(Json entry) async {
    if (deleting || messages == null) return;
    if (!await showAppConfirmDialog(
          context,
          title: '删除会话',
          confirmLabel: '删除',
          message: '删除后无法恢复，确定删除这条记录？',
          destructive: true,
        ) ||
        !mounted ||
        !identical(entry, conversation) ||
        deleting) {
      return;
    }
    setState(() {
      deleting = true;
      messageError = null;
    });
    try {
      await api.deleteConversation(widget.device!, entry);
      if (!mounted) return;
      items.remove(entry);
      deleting = false;
      closeConversation();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('会话已删除')));
      await load(target: items.isEmpty && page > 1 ? page - 1 : page);
    } catch (e) {
      if (mounted) {
        setState(() {
          deleting = false;
          messageError = operationFailure(e);
        });
      }
    }
  }

  Widget detail(Json entry) => ListView(
    key: const ValueKey('conversation-detail'),
    padding: const EdgeInsets.all(14),
    children: [
      const _AiNotice('本页 AI 助手回复内容由人工智能（AI）生成，仅供参考'),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          TextButton(
            onPressed: deleting ? null : closeConversation,
            child: const Text('返回列表'),
          ),
          TextButton(
            onPressed: deleting || messages == null
                ? null
                : () => removeConversation(entry),
            child: Text(
              '删除会话',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
      ),
      Text(historyStamp(entry['started_at'])),
      if (messageError != null) Text(messageError!),
      if (deleting || messages == null && messageError == null)
        const LinearProgressIndicator(),
      if (messages == null && messageError != null)
        TextButton(
          onPressed: () => readConversation(entry),
          child: const Text('重试读取'),
        ),
      if (messages?.isEmpty == true) const Text('这条会话暂无文字内容'),
      for (final item in messages ?? <Json>[])
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "${const {'user': '用户', 'assistant': 'AI 助手（AI生成）', 'system': '系统', 'tool': '工具'}[item['role']] ?? '消息'} · ${historyStamp(item['time'])}",
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                const SizedBox(height: 8),
                SelectableText("${item['content'] ?? ''}"),
              ],
            ),
          ),
        ),
    ],
  );
  Future<void> showEntry(Json entry) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await api.read(
        '$recordsPath/${segment(entry['public_id'])}',
      );
      if (!mounted) return;
      final task = object(result['task']);
      final content = rows(task['results'] ?? []);
      setState(() => busy = false);
      await showModalBottomSheet<void>(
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
                  title: const Text('识别详情'),
                  trailing: const CloseButton(),
                ),
                const _AiNotice('内容由 AI 生成，请注意核实。'),
                if (task['question'] case final String question)
                  SelectableText('提问 · $question'),
                RecognitionMedia(
                  path: '$recordsPath/${segment(entry['public_id'])}',
                  detail: result,
                  transcript:
                      switch (content.firstOrNull?['asr']) {
                        {'status': 'succeeded'} => true,
                        _ => false,
                      }
                      ? (seek) => _Transcript(
                          seek: seek,
                          path:
                              '$recordsPath/${segment(entry['public_id'])}/segments',
                        )
                      : null,
                ),
                if (content.isEmpty) const Text('暂无内容'),
                for (final item in content) ...[
                  const Divider(),
                  Text(
                    '${item['name'] ?? item['scheme_id'] ?? ''} · ${status(item['overall_status'] ?? item['status'])}',
                  ),
                  if (item['result'] case {'labels': final List labels})
                    Text(labels.whereType<String>().join(' · ')),
                  if (item['result'] case {'alarm': true}) const Text('异常告警'),
                  if (item['summary_stage'] case {
                    'status': 'failed' || 'queued' || 'processing',
                  })
                    Text(switch ((item['summary_stage'] as Map)['status']) {
                      'queued' => '总结排队中，请稍后刷新。',
                      'processing' => '总结生成中，请稍后刷新。',
                      _ => '总结生成失败，仍可查看完整原始文字。',
                    })
                  else if (item['summary_stage'] case {
                    'structured_result': final Map data,
                    'output_schema': final Map schema,
                  })
                    _ResultText(
                      label: '复制总结',
                      content: _Brief(schema, data),
                      value: summaryText(schema, data),
                    ),
                  if (item['result'] case final Map value)
                    _ResultText(
                      label: '复制结果',
                      value: [
                        if (value['summary'] case final String summary) summary,
                        if (value['details'] case final Map details)
                          for (final e in details.entries)
                            '${e.key} · ${readable(e.value)}',
                        if (value['speech_text'] case final String speech)
                          '设备播报 · $speech',
                        if (value['alarm'] case {'reason': final String reason})
                          '异常告警 · $reason',
                      ].join('\n'),
                    ),
                ],
              ],
            ),
          ),
        ),
      );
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
  Widget build(BuildContext context) => PopScope(
    canPop: conversation == null,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && conversation != null) closeConversation();
    },
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          widget.history
              ? 'AI 对话记录'
              : widget.device == null
              ? '全部 AI 识别记录'
              : '识别记录',
        ),
        actions: [
          if (widget.history && conversation == null)
            IconButton(
              onPressed: busy ? null : load,
              tooltip: '刷新',
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: IndexedStack(
        index: conversation == null ? 0 : 1,
        children: [
          ListView(
            key: const ValueKey('activity-list'),
            padding: const EdgeInsets.all(14),
            children: [
              if (widget.history)
                const _AiNotice('本页 AI 助手回复内容由人工智能（AI）生成，仅供参考'),
              if (!widget.history) ...[
                Wrap(
                  spacing: 6,
                  children: [
                    for (final tab in [
                      ('', '全部'),
                      ('audio_asr_llm', '会议纪要'),
                      ('image_batch_llm', '识图'),
                      ('audio_direct', '声音检测'),
                    ])
                      ChoiceChip(
                        showCheckmark: false,
                        label: Text(tab.$2),
                        selected: pipeline == tab.$1,
                        onSelected: busy
                            ? null
                            : (_) => change(() {
                                pipeline = tab.$1;
                                duration = 0;
                              }),
                      ),
                    TextButton.icon(
                      onPressed: () => setState(() => expanded = !expanded),
                      icon: const Icon(Icons.tune),
                      label: const Text('筛选'),
                    ),
                    TextButton.icon(
                      onPressed: busy ? null : load,
                      icon: const Icon(Icons.refresh),
                      label: const Text('刷新'),
                    ),
                  ],
                ),
                if (expanded)
                  Card(
                    color: Colors.white,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text('设备'),
                          DropdownButton<String>(
                            value: device,
                            isExpanded: true,
                            items: [
                              const DropdownMenuItem(
                                value: '',
                                child: Text('全部设备'),
                              ),
                              for (final id in {
                                if (device.isNotEmpty) device,
                                for (final d
                                    in ref
                                            .watch(deviceListControllerProvider)
                                            .devices ??
                                        [])
                                  d.deviceId,
                              })
                                if (id.isNotEmpty)
                                  DropdownMenuItem(value: id, child: Text(id)),
                            ],
                            onChanged: busy
                                ? null
                                : (s) => change(() => device = s!),
                          ),
                          _FilterPair(
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const Text('状态'),
                                  DropdownButton<String>(
                                    value: filter,
                                    isExpanded: true,
                                    items: [
                                      const DropdownMenuItem(
                                        value: '',
                                        child: Text('全部状态'),
                                      ),
                                      for (final code in [
                                        'queued',
                                        'processing',
                                        'succeeded',
                                        'partial_failed',
                                        'failed',
                                        'cancelled',
                                        'unknown',
                                      ])
                                        DropdownMenuItem(
                                          value: code,
                                          child: Text(status(code)),
                                        ),
                                    ],
                                    onChanged: busy
                                        ? null
                                        : (value) {
                                            if (value == null ||
                                                value == filter) {
                                              return;
                                            }
                                            change(() => filter = value);
                                          },
                                  ),
                                ],
                              ),
                              if (pipeline == 'audio_asr_llm')
                                Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    const Text('录音时长'),
                                    DropdownButton<int>(
                                      value: duration,
                                      isExpanded: true,
                                      items: [
                                        for (final pair in [
                                          '全部时长',
                                          '不足 1 分钟',
                                          '1 至 5 分钟',
                                          '5 至 30 分钟',
                                          '30 分钟以上',
                                        ].indexed)
                                          DropdownMenuItem(
                                            value: pair.$1,
                                            child: Text(pair.$2),
                                          ),
                                      ],
                                      onChanged: busy
                                          ? null
                                          : (v) => change(() => duration = v!),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                          _FilterPair(
                            children: [
                              for (final from in [true, false])
                                TextButton(
                                  onPressed: busy ? null : () => pick(from),
                                  child: Text(
                                    (from ? start : end)
                                            ?.toString()
                                            .split(' ')
                                            .first ??
                                        (from ? '开始日期' : '结束日期'),
                                  ),
                                ),
                            ],
                          ),
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            children: [
                              TextButton(
                                onPressed: busy
                                    ? null
                                    : () => change(() {
                                        filter = device = '';
                                        start = end = null;
                                        duration = 0;
                                      }),
                                child: const Text('清空筛选'),
                              ),
                              FilledButton(
                                onPressed: () =>
                                    setState(() => expanded = false),
                                child: const Text('收起'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                const _AiNotice('以下识别摘要与分析结果由人工智能（AI）生成，仅供参考'),
              ],
              if (error != null)
                ListTile(
                  title: Text(error!),
                  trailing: TextButton(
                    onPressed: busy ? null : load,
                    child: const Text('重试'),
                  ),
                ),
              if (!busy && error == null && items.isEmpty)
                Center(child: Text(widget.history ? '暂无 AI 对话记录' : '暂无识别记录')),
              for (final row in items)
                Card(
                  child: ListTile(
                    onTap: busy
                        ? null
                        : widget.history
                        ? () => readConversation(row)
                        : () => showEntry(row),
                    title: Text(
                      widget.history
                          ? historyStamp(row['started_at'])
                          : '${row['device_id']} · ${status(row['status'])}',
                    ),
                    subtitle: widget.history ? null : _RecordPreview(row),
                    trailing: const Icon(Icons.chevron_right),
                  ),
                ),
              if (busy)
                const LinearProgressIndicator()
              else if (widget.history && (more || page > 1))
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    TextButton(
                      onPressed: page > 1 ? () => load(target: page - 1) : null,
                      child: const Text('上一页'),
                    ),
                    Text('第 $page 页'),
                    TextButton(
                      onPressed: more ? () => load(next: true) : null,
                      child: const Text('下一页'),
                    ),
                  ],
                )
              else if (more)
                TextButton(
                  onPressed: () => load(next: true),
                  child: const Text('加载更多'),
                ),
            ],
          ),
          if (conversation case final Json entry) detail(entry),
        ],
      ),
    ),
  );
}

class _RecordPreview extends StatelessWidget {
  const _RecordPreview(this.row);
  final Json row;
  @override
  Widget build(BuildContext context) {
    final results = rows(row['results'] ?? []);
    final summaries = [
      for (final r in results)
        if (r['result'] case {'summary': final String summary})
          if (summary.trim().isNotEmpty) summary.trim(),
    ];
    final alarm = results.any(
      (r) => switch (r['result']) {
        {'alarm': true} ||
        {'alarm': {'level': 'warning' || 'critical'}} => true,
        _ => false,
      },
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          children: [
            Text(switch (row['pipeline']) {
              'image_batch_llm' => 'AI 识图 · ${row['media_count'] ?? 1} 张图片',
              'audio_asr_llm' => 'AI 会议纪要',
              _ => '环境声音检测',
            }, style: TextStyle(color: Theme.of(context).colorScheme.primary)),
            if (alarm)
              Text(
                '异常告警',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
        Text(
          summaries.isEmpty
              ? results.map((r) => r['name'] ?? r['scheme_id'] ?? '').join('、')
              : summaries.join('；').replaceAll('**', ''),
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
        Text(
          [
            if (row['pipeline'] == 'image_batch_llm') ...[
              if (recordBytes(row['file_bytes']).isNotEmpty)
                recordBytes(row['file_bytes']),
            ] else if (row['duration_ms'] case final int ms when ms > 0)
              recordClock(ms),
            recordStamp(row['created_at']),
          ].join(' · '),
        ),
      ],
    );
  }
}

class RecognitionPage extends ConsumerStatefulWidget {
  const RecognitionPage(this.id, {this.shared, super.key});
  final String id;
  // Reminder links do not identify the user's relationship to this device.
  final bool? shared;
  @override
  ConsumerState<RecognitionPage> createState() => _RecognitionState();
}

class _RecognitionState extends ConsumerState<RecognitionPage> {
  Json? config;
  List<Json> catalog = [], selected = [];
  Set<Object?> restrictedIds = {};
  String? error;
  bool busy = false, conflict = false;
  DeviceServices get api => ref.read(deviceServicesProvider);
  @override
  void initState() {
    super.initState();
    unawaited(update());
  }

  bool sorting = false;
  Future<void> update({List<Json>? changes}) async {
    final save = changes != null;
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
              changes,
              object(config!['policy'])['revision'] as int,
            )
          : await service.read(recognitionPath(widget.id));
      if (!mounted) return;
      final types = save
          ? catalog
          : await service.list('/v1/recognition/types');
      if (!mounted) return;
      final active = object(result['policy'])['enabled'] == true
          ? rows(result['schemes'] ?? [])
          : <Json>[];
      // Older servers omit is_owner for guests. A reminder by itself is not
      // evidence of ownership. Only send visible bindings back on a guest PUT;
      // the server preserves private bindings it has hidden from the guest.
      final guest =
          widget.shared == true ||
          result['is_owner'] == false ||
          (widget.shared == null && result['is_owner'] != true);
      restrictedIds = {
        if (guest)
          for (final item in [...types, ...active])
            if (item['owner_only'] == true) item['scheme_id'],
      };
      catalog = types;
      selected = active.where(allowed).toList();
      config = result;
      conflict = false;
    } catch (e) {
      error = operationFailure(e);
      if (e is AppFailure && e.businessCode == 40901) conflict = true;
      if (save && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(conflict ? '设备配置已更新，请载入最新设置。' : error!)),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  bool allowed(Json item) => !restrictedIds.contains(item['scheme_id']);

  @override
  Widget build(BuildContext context) {
    final locked = busy || conflict;
    final usage = object(config?['usage'] ?? {});
    final policy = object(config?['policy'] ?? {});
    const groups = {
      'audio_direct': '环境声音检测',
      'audio_asr_llm': 'AI 会议纪要',
      'image_batch_llm': 'AI 识图',
    };
    String pipelineOf(Json item) =>
        (item['pipeline'] ??
                catalog
                    .where((e) => e['scheme_id'] == item['scheme_id'])
                    .firstOrNull?['pipeline'] ??
                'audio_direct')
            as String;
    final slots = [
      for (final pair in selected.indexed)
        if (pipelineOf(pair.$2) == 'audio_direct' &&
            allowed(pair.$2) &&
            catalog
                .where(allowed)
                .any((e) => e['scheme_id'] == pair.$2['scheme_id']))
          pair.$1,
    ];
    final capabilities = object(config?['capabilities'] ?? {})['pipelines'];
    void move(int from, int to) {
      if (locked || from == to || to < 0 || to >= slots.length) return;
      final order = [for (final slot in slots) selected[slot]];
      order.insert(to, order.removeAt(from));
      final next = List<Json>.of(selected);
      for (final pair in slots.indexed) {
        next[pair.$2] = order[pair.$1];
      }
      unawaited(update(changes: next));
    }

    Future<void> position(int index) async {
      final previous = selected;
      final delta = await showModalBottomSheet<int>(
        context: context,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final offset in [-1, 1])
                if (index + offset >= 0 && index + offset < slots.length)
                  ListTile(
                    title: Text(offset < 0 ? '上移一位' : '下移一位'),
                    onTap: () => Navigator.pop(context, offset),
                  ),
              ListTile(
                title: const Text('取消'),
                onTap: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      );
      if (mounted && delta != null && identical(selected, previous)) {
        move(index, index + delta);
      }
    }

    final editing = sorting && slots.length > 1;
    return Scaffold(
      appBar: AppBar(title: const Text('AI 识别')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          if (busy) const LinearProgressIndicator(),
          if (error != null)
            ListTile(
              title: Text(error!),
              trailing: TextButton(
                onPressed: busy ? null : update,
                child: Text(conflict ? '载入最新设置' : '重新加载'),
              ),
            ),
          Card(
            child: ListTile(
              title: const Text('查看识别记录'),
              subtitle: const Text('查看当前设备的声音检测、AI 会议纪要与 AI 识图记录'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => openDevicePage<void>(
                context,
                ActivityPage.records(device: widget.id),
              ),
            ),
          ),
          if (config != null) ...[
            for (final group in groups.entries)
              if (catalog.where(allowed).any((e) => pipelineOf(e) == group.key))
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        title: Text(group.value),
                        trailing: Text(
                          '已开 ${selected.where((e) => pipelineOf(e) == group.key && allowed(e)).length}',
                        ),
                      ),
                      if (group.key != 'audio_direct' &&
                          !(capabilities is List &&
                              capabilities.contains(group.key)))
                        Text('当前设备固件暂未声明${group.value}能力，完成能力协商后即可使用。'),
                      if (slots.length > 1 && group.key == 'audio_direct')
                        TextButton(
                          onPressed: locked
                              ? null
                              : () => setState(() => sorting = !sorting),
                          child: Text(editing ? '完成' : '排序'),
                        ),
                      if (editing && group.key == 'audio_direct') ...[
                        const Text('拖动右侧图标或点击调整顺序'),
                        ReorderableListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          buildDefaultDragHandles: false,
                          itemCount: slots.length,
                          onReorder: (from, to) =>
                              move(from, to > from ? to - 1 : to),
                          itemBuilder: (context, index) {
                            final entry = selected[slots[index]];
                            return ListTile(
                              key: ValueKey(entry['scheme_id']),
                              title: Text(
                                '${index + 1}. ${entry['name'] ?? entry['scheme_id']}',
                              ),
                              trailing: ReorderableDragStartListener(
                                index: index,
                                enabled: !locked,
                                child: IconButton(
                                  tooltip: '调整顺序',
                                  onPressed: locked
                                      ? null
                                      : () => position(index),
                                  icon: const Icon(Icons.drag_handle),
                                ),
                              ),
                            );
                          },
                        ),
                      ] else
                        for (final item
                            in catalog
                                .where(allowed)
                                .where((e) => pipelineOf(e) == group.key))
                          Builder(
                            builder: (context) {
                              final i = selected.indexWhere(
                                (x) => x['scheme_id'] == item['scheme_id'],
                              );
                              return SwitchListTile(
                                value: i >= 0,
                                title: Text(
                                  '${i < 0 ? '' : '${i + 1}. '}${item['name']}',
                                ),
                                subtitle: Text(
                                  [
                                    if (item['output_mode']
                                        case final String output)
                                      const {
                                            'text': '文字',
                                            'audio': '语音',
                                            'text_audio': '文字＋语音',
                                          }[output] ??
                                          output,
                                    if (item['description'] != null)
                                      item['description'],
                                    if (item['retention'] case {
                                      'media_days': final int days,
                                    })
                                      days == 0
                                          ? (group.key == 'image_batch_llm'
                                                ? '原图识别后即删'
                                                : '原声转写后即删')
                                          : '留存 $days 天',
                                  ].join(' · '),
                                ),
                                onChanged:
                                    locked || i < 0 && selected.length >= 8
                                    ? null
                                    : (_) {
                                        final next = List<Json>.of(selected);
                                        if (i < 0) {
                                          next.add(item);
                                        } else {
                                          next.removeAt(i);
                                        }
                                        unawaited(update(changes: next));
                                      },
                              );
                            },
                          ),
                    ],
                  ),
                ),
            if (catalog.where(allowed).isEmpty)
              const Text('暂无可用识别类型')
            else
              Text(
                selected.length >= 8
                    ? '已达上限 8 项，关闭其他类型后可继续开启'
                    : '开启任一类型即可识别，全部关闭即停止。修改后自动保存。',
              ),
            ReminderSettings(device: widget.id),
            ListTile(
              title: const Text('本月识别用量'),
              subtitle: Text(
                "${usage['used'] ?? 0} / ${policy['monthly_limit'] ?? '—'} 次",
              ),
            ),
            ListTile(
              title: const Text('会议录音累计时长'),
              subtitle: Text(
                "${usage['audio_seconds'] ?? 0} / ${policy['monthly_audio_seconds'] ?? 36000} 秒",
              ),
            ),
            ListTile(
              title: const Text('本月识图张数'),
              subtitle: Text(
                "${usage['image_count'] ?? 0} / ${policy['monthly_image_limit'] ?? 300} 张",
              ),
            ),
            const Text('每执行一个识别类型计一次，按 UTC 自然月统计。'),
          ],
        ],
      ),
    );
  }
}

class _Transcript extends ConsumerStatefulWidget {
  const _Transcript({required this.path, required this.seek});
  final void Function(int)? seek;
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
      if (items.isNotEmpty)
        TextButton(
          onPressed: () async {
            await Clipboard.setData(
              ClipboardData(
                text: items.map((r) => r['content'] ?? '').join('\n'),
              ),
            );
            if (context.mounted) {
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(const SnackBar(content: Text('已复制已加载的原文')));
            }
          },
          child: Text('已加载 ${items.length} 句 · 复制原文'),
        ),
      for (final entry in items)
        ListTile(
          trailing:
              widget.seek != null &&
                  entry['start_ms'] is int &&
                  (entry['start_ms'] as int) >= 0
              ? IconButton(
                  tooltip: '从此处播放',
                  onPressed: () => widget.seek!(entry['start_ms'] as int),
                  icon: const Icon(Icons.play_circle_outline),
                )
              : null,
          title: SelectableText('${entry['content'] ?? ''}'),
          subtitle: Text(
            [
              if (entry['speaker_id'] != null) '说话人 ${entry['speaker_id']}',
              if (entry['start_ms'] case final int ms) recordClock(ms),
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

String readable(Object? value) => switch (value) {
  final List items => items.map(readable).join('\n'),
  final Map fields =>
    fields.entries
        .where(
          (e) => !const [
            'type',
            'mode',
            'style',
            'color',
            'icon',
            'highlight',
            'badge_col',
            'badge_tone',
          ].contains(e.key),
        )
        .map((e) => readable(e.value))
        .join('\n'),
  null => '',
  _ => value.toString().replaceAll('**', ''),
};
String summaryText(Map schema, Map data) {
  if (schema['mode'] == 'rich_doc') return readable(data);
  if (schema['fields'] case final List fields) {
    return [
      schema['title'] ?? '会议纪要',
      for (final field in fields.whereType<Map>())
        '【${field['label']}】\n${readable(data[field['key']])}',
    ].join('\n');
  }
  return readable(data);
}

class _Brief extends StatelessWidget {
  const _Brief(this.schema, this.data);
  final Map schema, data;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    Widget line(Object? value, [TextStyle? style]) {
      final text = value?.toString() ?? '—';
      final spans = <TextSpan>[];
      text.splitMapJoin(
        RegExp(r'\*\*([^*]+)\*\*'),
        onMatch: (m) {
          spans.add(
            TextSpan(
              text: m[1],
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          );
          return '';
        },
        onNonMatch: (str) {
          spans.add(TextSpan(text: str));
          return '';
        },
      );
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: SelectableText.rich(TextSpan(children: spans), style: style),
      );
    }

    Widget block(Object? value) => switch (value) {
      {'type': 'callout'} => Container(
        padding: const EdgeInsets.all(12),
        color: Theme.of(context).colorScheme.primaryContainer,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (value['label'] != null) line(value['label'], theme.titleSmall),
            line(value['text']),
            if (value['note'] != null) line(value['note']),
          ],
        ),
      ),
      {'type': 'metric_bars', 'bars': final List bars} => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final bar in bars.whereType<Map>()) ...[
            line("${bar['label']} · ${bar['value']}"),
            if (bar['percent'] case final num percent)
              LinearProgressIndicator(value: (percent / 100).clamp(0, 1)),
          ],
        ],
      ),
      {
        'type': 'badge_table',
        'headers': final List headers,
        'rows': final List records,
      } =>
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(
            defaultColumnWidth: const FixedColumnWidth(124),
            border: TableBorder.all(color: Theme.of(context).dividerColor),
            children: [
              if (headers.isNotEmpty)
                TableRow(
                  children: [
                    for (final h in headers) line(h, theme.titleSmall),
                  ],
                ),
              if (headers.isNotEmpty)
                for (final record in records.whereType<Map>())
                  if (record['cells'] case final List cells)
                    TableRow(
                      children: [
                        for (final i in headers.indexed)
                          line(cells.elementAtOrNull(i.$1)),
                      ],
                    ),
            ],
          ),
        ),
      {'type': 'kv_list', 'items': final List items} => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final pair in items.whereType<Map>())
            line("${pair['key']} · ${pair['value']}"),
        ],
      ),
      final List list => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final item in list)
            item is String ? line('• $item') : block(item),
        ],
      ),
      final Map map => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final entry in map.entries)
            if (!const [
              'type',
              'mode',
              'style',
              'color',
              'icon',
            ].contains(entry.key))
              if (const ['title', 'label', 'heading'].contains(entry.key))
                line(entry.value, theme.titleSmall)
              else
                block(entry.value),
        ],
      ),
      _ => line(value),
    };
    Widget card(Map value) => Card(
      child: Padding(padding: const EdgeInsets.all(12), child: block(value)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (schema['mode'] == 'rich_doc') ...[
          line(
            data['eyebrow'] ?? schema['title'] ?? 'AI 深度纪要',
            theme.labelLarge,
          ),
          if (data['title'] != null) line(data['title'], theme.headlineSmall),
          if (data['subtitle'] != null) line(data['subtitle']),
          if (data['overview'] case final Map overview) card(overview),
          if (data['parts'] case final List parts)
            for (final part in parts.whereType<Map>().indexed) ...[
              line(part.$2['label'] ?? 'PART ${part.$1 + 1}', theme.labelLarge),
              line(part.$2['title'], theme.titleLarge),
              if (part.$2['subtitle'] != null) line(part.$2['subtitle']),
              if (part.$2['cards'] case final List cards)
                for (final c in cards.whereType<Map>()) card(c),
            ],
        ] else if (schema['fields'] case final List fields) ...[
          line(schema['title'] ?? '会议纪要', theme.titleLarge),
          for (final f in fields.whereType<Map>()) ...[
            if (f['display'] == 'headline')
              line(data[f['key']], theme.headlineSmall)
            else ...[
              if (f['display'] != 'lead') line(f['label'], theme.titleMedium),
              if ((f['columns'], data[f['key']]) case (
                final List columns,
                final List records,
              ))
                for (final row in records.whereType<Map>())
                  for (final col in columns.whereType<Map>())
                    line("${col['label']} · ${row[col['key']] ?? '—'}")
              else
                block(data[f['key']]),
            ],
          ],
        ] else
          block(data),
      ],
    );
  }
}

class _ResultText extends StatelessWidget {
  const _ResultText({required this.label, required this.value, this.content});
  final Widget? content;
  final String label, value;
  @override
  Widget build(BuildContext context) => value.isEmpty
      ? const SizedBox.shrink()
      : Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            content ?? SelectableText(value),
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: value));
                if (context.mounted) {
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(const SnackBar(content: Text('已复制')));
                }
              },
              child: Text(label),
            ),
          ],
        );
}

class _FilterPair extends StatelessWidget {
  const _FilterPair({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (box.maxWidth < 260 ||
          MediaQuery.textScalerOf(context).scale(14) > 17) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        );
      }
      return Row(
        children: [
          for (final child in children)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: child,
              ),
            ),
        ],
      );
    },
  );
}
