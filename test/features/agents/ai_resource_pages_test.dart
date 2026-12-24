import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/core/network/service_kind.dart';
import 'package:thingconnect/features/agents/ai_resource_controllers.dart';
import 'package:thingconnect/features/agents/ai_resource_models.dart';
import 'package:thingconnect/features/agents/ai_resource_repository.dart';
import 'package:thingconnect/features/agents/device_plugins_page.dart';
import 'package:thingconnect/features/agents/knowledge_page.dart';
import 'package:thingconnect/features/agents/mcp_tools_page.dart';

import '../../helpers/mocks.dart';

void main() {
  testWidgets('global tool opens read only detail', (tester) async {
    final repository = MockAiResourceRepository();
    when(() => repository.listMcpTools()).thenAnswer(
      (_) async => const [
        McpToolSummary(id: 'demo', name: '公共查询', source: McpToolSource.global),
      ],
    );
    when(() => repository.getMcpTool('demo', global: true)).thenAnswer(
      (_) async => McpToolDetail(
        id: 'demo',
        source: McpToolSource.global,
        name: '公共查询',
        description: '演示查询工具',
        enabled: true,
        config: const {'type': 'sse'},
      ),
    );
    await tester.pumpWidget(
      _testApp(repository, const McpToolsPage(deviceId: 'device-1')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('查看'));
    await tester.pumpAndSettle();
    expect(find.text('演示查询工具'), findsOneWidget);
    expect(find.text('管理工具'), findsNothing);
  });

  setUpAll(() {
    registerFallbackValue(
      McpToolInput(
        name: 'fallback',
        url: 'https://example.com/mcp',
        description: '',
        transportType: McpTransportType.streamableHttp,
        enabled: true,
      ),
    );
  });

  testWidgets('MCP edit never pre-fills a server-returned Bearer token', (
    tester,
  ) async {
    final repository = MockAiResourceRepository();
    when(() => repository.listMcpTools()).thenAnswer(
      (_) async => const <McpToolSummary>[
        McpToolSummary(
          id: 'mcp-1',
          name: '天气工具',
          source: McpToolSource.application,
        ),
      ],
    );
    when(() => repository.getMcpTool('mcp-1')).thenAnswer(
      (_) async => McpToolDetail(
        id: 'mcp-1',
        source: McpToolSource.application,
        name: '天气工具',
        description: '查询天气',
        enabled: true,
        appId: 'app-current',
        config: <String, Object?>{
          'name': '天气工具',
          'url': 'https://example.com/mcp',
          'type': 'streamableHttp',
          'authentication': <String, Object?>{
            'type': 'BearerToken',
            'bearer_token': 'must-not-render',
          },
        },
      ),
    );
    when(() => repository.updateMcpTool('mcp-1', any())).thenAnswer(
      (_) async => McpToolDetail(
        id: 'mcp-1',
        source: McpToolSource.application,
        name: '天气工具',
        description: '查询天气',
        enabled: true,
        appId: 'app-current',
        config: const <String, Object?>{
          'name': '天气工具',
          'url': 'https://example.com/mcp',
          'type': 'streamableHttp',
          'authentication': null,
        },
      ),
    );

    await tester.pumpWidget(
      _testApp(repository, const McpToolsPage(deviceId: 'device-1')),
    );
    await tester.pumpAndSettle();
    final toolTitle = tester.widget<Text>(find.text('天气工具'));
    expect(toolTitle.style?.fontSize, 14);
    expect(toolTitle.style?.color, AppColors.inkSoft);
    await tester.tap(find.byTooltip('查看/管理'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑工具'));
    await tester.pumpAndSettle();

    final tokenField = tester.widget<TextField>(
      find.byKey(const Key('mcp-token-field')),
    );
    expect(tokenField.obscureText, isTrue);
    expect(tokenField.controller?.text, isEmpty);
    expect(tokenField.style?.fontSize, 14);
    expect(find.textContaining('must-not-render'), findsNothing);
    expect(find.text('继续使用需重新输入 token；也可以关闭鉴权'), findsOneWidget);

    await tester.tap(find.byKey(const Key('mcp-save-action')));
    await tester.pump();
    expect(find.text('请输入新的 Bearer Token'), findsOneWidget);

    await tester.tap(find.text('Bearer Token 鉴权'));
    await tester.pump();
    expect(find.byKey(const Key('mcp-token-field')), findsNothing);
    await tester.tap(find.byKey(const Key('mcp-save-action')));
    await tester.pumpAndSettle();

    final input =
        verify(
              () => repository.updateMcpTool('mcp-1', captureAny()),
            ).captured.single
            as McpToolInput;
    expect(input.bearerToken, isNull);
    expect(input.toJson()['config'], containsPair('authentication', null));
  });

  testWidgets('only the latest MCP detail request can open an editor', (
    tester,
  ) async {
    final repository = MockAiResourceRepository();
    final firstDetail = Completer<McpToolDetail>();
    final secondDetail = Completer<McpToolDetail>();
    when(() => repository.listMcpTools()).thenAnswer(
      (_) async => const <McpToolSummary>[
        McpToolSummary(
          id: 'mcp-a',
          name: '工具 A',
          source: McpToolSource.application,
        ),
        McpToolSummary(
          id: 'mcp-b',
          name: '工具 B',
          source: McpToolSource.application,
        ),
      ],
    );
    when(
      () => repository.getMcpTool('mcp-a'),
    ).thenAnswer((_) => firstDetail.future);
    when(
      () => repository.getMcpTool('mcp-b'),
    ).thenAnswer((_) => secondDetail.future);

    await tester.pumpWidget(
      _testApp(repository, const McpToolsPage(deviceId: 'device-1')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mcp-open-mcp-a')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('mcp-open-mcp-b')));
    await tester.pump();

    secondDetail.complete(_writableMcpDetail('mcp-b', '工具 B'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑工具'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('mcp-name-field')))
          .controller
          ?.text,
      '工具 B',
    );

    firstDetail.complete(_writableMcpDetail('mcp-a', '工具 A'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('mcp-name-field')))
          .controller
          ?.text,
      '工具 B',
    );
    expect(find.text('工具 A'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('MCP refresh synchronously rejects an old-card detail', (
    tester,
  ) async {
    final repository = MockAiResourceRepository();
    final refreshedTools = Completer<List<McpToolSummary>>();
    final oldDetail = Completer<McpToolDetail>();
    var listCalls = 0;
    when(() => repository.listMcpTools()).thenAnswer((_) {
      listCalls++;
      if (listCalls == 1) {
        return Future<List<McpToolSummary>>.value(const <McpToolSummary>[
          McpToolSummary(
            id: 'mcp-old',
            name: '旧工具',
            source: McpToolSource.application,
          ),
        ]);
      }
      return refreshedTools.future;
    });
    when(
      () => repository.getMcpTool('mcp-old'),
    ).thenAnswer((_) => oldDetail.future);

    await tester.pumpWidget(
      _testApp(repository, const McpToolsPage(deviceId: 'device-1')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('刷新 MCP 工具'));
    await tester.tap(find.byKey(const Key('mcp-open-mcp-old')));
    await tester.pump();

    oldDetail.complete(_writableMcpDetail('mcp-old', '旧工具'));
    await tester.pump();
    expect(find.byKey(const Key('mcp-name-field')), findsNothing);
    verifyNever(() => repository.getMcpTool('mcp-old'));

    refreshedTools.complete(const <McpToolSummary>[]);
    await tester.pumpAndSettle();

    expect(find.text('旧工具'), findsNothing);
    expect(find.byKey(const Key('mcp-name-field')), findsNothing);
    expect(find.text('暂无 MCP 工具'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('MCP refresh failure leaves the old catalog read-only', (
    tester,
  ) async {
    final repository = MockAiResourceRepository();
    final refresh = Completer<List<McpToolSummary>>();
    var listCalls = 0;
    when(() => repository.listMcpTools()).thenAnswer((_) {
      listCalls++;
      return listCalls == 1
          ? Future<List<McpToolSummary>>.value(const <McpToolSummary>[
              McpToolSummary(
                id: 'mcp-old',
                name: '旧工具',
                source: McpToolSource.application,
              ),
            ])
          : refresh.future;
    });

    await tester.pumpWidget(
      _testApp(repository, const McpToolsPage(deviceId: 'device-1')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('刷新 MCP 工具'));
    await tester.pump();

    expect(find.byKey(const Key('mcp-stale-catalog-notice')), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(find.byKey(const Key('mcp-open-mcp-old')))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<FloatingActionButton>(find.byKey(const Key('mcp-add-action')))
          .onPressed,
      isNull,
    );

    refresh.completeError(Exception('refresh failed'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('mcp-stale-catalog-notice')), findsOneWidget);
    expect(find.text('旧工具'), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(find.byKey(const Key('mcp-open-mcp-old')))
          .onPressed,
      isNull,
    );
    verifyNever(() => repository.getMcpTool('mcp-old'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('accepted MCP catalog rejects an old-frame callback', (
    tester,
  ) async {
    final repository = MockAiResourceRepository();
    final refresh = Completer<List<McpToolSummary>>();
    var listCalls = 0;
    when(() => repository.listMcpTools()).thenAnswer((_) {
      listCalls++;
      return listCalls == 1
          ? Future<List<McpToolSummary>>.value(const <McpToolSummary>[
              McpToolSummary(
                id: 'mcp-old',
                name: '旧工具',
                source: McpToolSource.application,
              ),
            ])
          : refresh.future;
    });

    await tester.pumpWidget(
      _testApp(repository, const McpToolsPage(deviceId: 'device-1')),
    );
    await tester.pumpAndSettle();
    final oldOpen = tester
        .widget<IconButton>(find.byKey(const Key('mcp-open-mcp-old')))
        .onPressed!;
    final container = ProviderScope.containerOf(
      tester.element(find.byType(McpToolsPage)),
    );
    final refreshFuture = container
        .read(mcpToolsControllerProvider.notifier)
        .load();
    refresh.complete(const <McpToolSummary>[]);
    await refreshFuture;

    oldOpen();
    await tester.pump();

    verifyNever(() => repository.getMcpTool('mcp-old'));
    expect(find.byKey(const Key('mcp-name-field')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opening MCP create invalidates an older detail failure', (
    tester,
  ) async {
    final repository = MockAiResourceRepository();
    final oldDetail = Completer<McpToolDetail>();
    when(() => repository.listMcpTools()).thenAnswer(
      (_) async => const <McpToolSummary>[
        McpToolSummary(
          id: 'mcp-old',
          name: '旧工具',
          source: McpToolSource.application,
        ),
      ],
    );
    when(
      () => repository.getMcpTool('mcp-old'),
    ).thenAnswer((_) => oldDetail.future);

    await tester.pumpWidget(
      _testApp(repository, const McpToolsPage(deviceId: 'device-1')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mcp-open-mcp-old')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('mcp-add-action')));
    await tester.pumpAndSettle();

    final nameField = tester.widget<TextField>(
      find.byKey(const Key('mcp-name-field')),
    );
    expect(nameField.controller?.text, isEmpty);
    oldDetail.completeError(
      AppFailure.business(
        code: 50200,
        message: 'old failure',
        serviceKind: ServiceKind.ai,
      ),
    );
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<TextField>(find.byKey(const Key('mcp-name-field')))
          .controller
          ?.text,
      isEmpty,
    );
    expect(find.text('新建 MCP 工具'), findsOneWidget);
    expect(find.text('旧工具'), findsOneWidget);
    expect(find.text('AI 服务暂时不可用，请稍后重试'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('device plugin page is read-only and tolerates unknown fields', (
    tester,
  ) async {
    final repository = MockAiResourceRepository();
    when(() => repository.listPlugins()).thenAnswer(
      (_) async => const <DevicePluginSummary>[
        DevicePluginSummary(id: 'plugin-1', name: '设备控制'),
      ],
    );
    when(() => repository.getPlugin('plugin-1')).thenAnswer(
      (_) async => DevicePluginDetail.fromJson(<String, Object?>{
        'id': 'plugin-1',
        'name': '设备控制',
        'description': '只读合同样本。${'示例说明' * 31}',
        'action': 'future_action',
        'input_params': <Object?>[
          <String, Object?>{
            'name': 'mode',
            'type': 'future_type',
            'description': '选择设备模式',
            'required': true,
            'unknown_field': 'preserved',
          },
        ],
        'return_params': <Object?>[],
      }, fallbackId: 'plugin-1'),
    );

    await tester.pumpWidget(
      _testApp(repository, const DevicePluginsPage(deviceId: 'device-1')),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('新建设备插件'), findsOneWidget);
    expect(find.text('新建'), findsNothing);
    final pluginTitle = tester.widget<Text>(find.text('设备控制'));
    expect(pluginTitle.style?.fontSize, 14);
    expect(pluginTitle.style?.color, AppColors.inkSoft);
    final readOnlySubtitle = tester.widget<Text>(find.text('查看说明'));
    expect(readOnlySubtitle.style?.fontSize, 12);
    await tester.tap(find.text('设备控制'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byType(Table), findsOneWidget);
    expect(find.text('无返回字段'), findsOneWidget);
    expect(find.textContaining('future_action'), findsOneWidget);
    expect(find.textContaining('mode\nfuture_type · 必填'), findsOneWidget);
    expect(find.textContaining('示例说明'), findsNothing);
    await tester.tap(find.text('只读合同样本。'));
    await tester.pumpAndSettle();
    expect(find.textContaining('示例说明'), findsOneWidget);
  });

  testWidgets('only the latest device plugin detail opens', (tester) async {
    final repository = MockAiResourceRepository();
    final firstDetail = Completer<DevicePluginDetail>();
    final secondDetail = Completer<DevicePluginDetail>();
    when(() => repository.listPlugins()).thenAnswer(
      (_) async => const <DevicePluginSummary>[
        DevicePluginSummary(id: 'plugin-a', name: '插件 A'),
        DevicePluginSummary(id: 'plugin-b', name: '插件 B'),
      ],
    );
    when(
      () => repository.getPlugin('plugin-a'),
    ).thenAnswer((_) => firstDetail.future);
    when(
      () => repository.getPlugin('plugin-b'),
    ).thenAnswer((_) => secondDetail.future);

    await tester.pumpWidget(
      _testApp(repository, const DevicePluginsPage(deviceId: 'device-1')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('plugin-open-plugin-a')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('plugin-open-plugin-b')));
    await tester.pump();

    secondDetail.complete(_pluginDetail('plugin-b', '插件 B'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('插件 B'),
      ),
      findsOneWidget,
    );

    firstDetail.complete(_pluginDetail('plugin-a', '插件 A'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('插件 B'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('插件 A'),
      ),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('plugin refresh synchronously rejects an old-card detail', (
    tester,
  ) async {
    final repository = MockAiResourceRepository();
    final refreshedPlugins = Completer<List<DevicePluginSummary>>();
    final oldDetail = Completer<DevicePluginDetail>();
    var listCalls = 0;
    when(() => repository.listPlugins()).thenAnswer((_) {
      listCalls++;
      if (listCalls == 1) {
        return Future<List<DevicePluginSummary>>.value(
          const <DevicePluginSummary>[
            DevicePluginSummary(id: 'plugin-old', name: '旧插件'),
          ],
        );
      }
      return refreshedPlugins.future;
    });
    when(
      () => repository.getPlugin('plugin-old'),
    ).thenAnswer((_) => oldDetail.future);

    await tester.pumpWidget(
      _testApp(repository, const DevicePluginsPage(deviceId: 'device-1')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('刷新设备插件'));
    await tester.tap(find.byKey(const Key('plugin-open-plugin-old')));
    await tester.pump();

    oldDetail.complete(_pluginDetail('plugin-old', '旧插件'));
    await tester.pump();
    expect(find.byType(BottomSheet), findsNothing);
    verifyNever(() => repository.getPlugin('plugin-old'));

    refreshedPlugins.complete(const <DevicePluginSummary>[]);
    await tester.pumpAndSettle();

    expect(find.text('旧插件'), findsNothing);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('暂无设备插件'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('plugin refresh failure leaves the old catalog read-only', (
    tester,
  ) async {
    final repository = MockAiResourceRepository();
    final refresh = Completer<List<DevicePluginSummary>>();
    var listCalls = 0;
    when(() => repository.listPlugins()).thenAnswer((_) {
      listCalls++;
      return listCalls == 1
          ? Future<List<DevicePluginSummary>>.value(const <DevicePluginSummary>[
              DevicePluginSummary(id: 'plugin-old', name: '旧插件'),
            ])
          : refresh.future;
    });

    await tester.pumpWidget(
      _testApp(repository, const DevicePluginsPage(deviceId: 'device-1')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('刷新设备插件'));
    await tester.pump();

    expect(
      find.byKey(const Key('plugin-stale-catalog-notice')),
      findsOneWidget,
    );
    expect(
      tester
          .widget<ListTile>(find.byKey(const Key('plugin-open-plugin-old')))
          .onTap,
      isNull,
    );

    refresh.completeError(Exception('refresh failed'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('plugin-stale-catalog-notice')),
      findsOneWidget,
    );
    expect(find.text('旧插件'), findsOneWidget);
    expect(
      tester
          .widget<ListTile>(find.byKey(const Key('plugin-open-plugin-old')))
          .onTap,
      isNull,
    );
    verifyNever(() => repository.getPlugin('plugin-old'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('accepted plugin catalog rejects an old-frame callback', (
    tester,
  ) async {
    final repository = MockAiResourceRepository();
    final refresh = Completer<List<DevicePluginSummary>>();
    var listCalls = 0;
    when(() => repository.listPlugins()).thenAnswer((_) {
      listCalls++;
      return listCalls == 1
          ? Future<List<DevicePluginSummary>>.value(const <DevicePluginSummary>[
              DevicePluginSummary(id: 'plugin-old', name: '旧插件'),
            ])
          : refresh.future;
    });

    await tester.pumpWidget(
      _testApp(repository, const DevicePluginsPage(deviceId: 'device-1')),
    );
    await tester.pumpAndSettle();
    final oldOpen = tester
        .widget<ListTile>(find.byKey(const Key('plugin-open-plugin-old')))
        .onTap!;
    final container = ProviderScope.containerOf(
      tester.element(find.byType(DevicePluginsPage)),
    );
    final refreshFuture = container
        .read(devicePluginsControllerProvider.notifier)
        .load();
    refresh.complete(const <DevicePluginSummary>[]);
    await refreshFuture;

    oldOpen();
    await tester.pump();

    verifyNever(() => repository.getPlugin('plugin-old'));
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('stale device plugin detail refreshes and removes its card', (
    tester,
  ) async {
    final repository = MockAiResourceRepository();
    var listCalls = 0;
    when(() => repository.listPlugins()).thenAnswer((_) async {
      listCalls++;
      return listCalls == 1
          ? const <DevicePluginSummary>[
              DevicePluginSummary(id: 'plugin-stale', name: '已删除插件'),
            ]
          : const <DevicePluginSummary>[];
    });
    when(() => repository.getPlugin('plugin-stale')).thenThrow(
      AppFailure.business(
        code: 40400,
        message: 'gone',
        serviceKind: ServiceKind.ai,
      ),
    );

    await tester.pumpWidget(
      _testApp(repository, const DevicePluginsPage(deviceId: 'device-1')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('plugin-open-plugin-stale')));
    await tester.pumpAndSettle();

    expect(find.text('已删除插件'), findsNothing);
    expect(find.text('暂无设备插件'), findsOneWidget);
    expect(listCalls, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ambiguous application MCP detail fails closed as read-only', (
    tester,
  ) async {
    final repository = MockAiResourceRepository();
    when(() => repository.listMcpTools()).thenAnswer(
      (_) async => const <McpToolSummary>[
        McpToolSummary(
          id: 'default-app-tool',
          name: '默认应用工具',
          source: McpToolSource.application,
        ),
      ],
    );
    when(() => repository.getMcpTool('default-app-tool')).thenAnswer(
      (_) async => McpToolDetail(
        id: 'default-app-tool',
        source: McpToolSource.application,
        name: '默认应用工具',
        description: '无法证明属于当前用户',
        enabled: true,
        config: const <String, Object?>{
          'name': '默认应用工具',
          'url': 'https://example.com/mcp',
          'type': 'sse',
        },
      ),
    );

    await tester.pumpWidget(
      _testApp(repository, const McpToolsPage(deviceId: 'device-1')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('查看/管理'));
    await tester.pumpAndSettle();

    expect(find.text('无法证明属于当前用户'), findsOneWidget);
    expect(find.byKey(const Key('mcp-save-action')), findsNothing);
    expect(find.byKey(const Key('mcp-delete-action')), findsNothing);
  });

  testWidgets('MCP quota failure keeps the draft and disables resubmission', (
    tester,
  ) async {
    final repository = MockAiResourceRepository();
    when(
      () => repository.listMcpTools(),
    ).thenAnswer((_) async => const <McpToolSummary>[]);
    when(() => repository.createMcpTool(any())).thenThrow(
      AppFailure.business(
        code: 42900,
        message: 'quota reached',
        serviceKind: ServiceKind.ai,
      ),
    );

    await tester.pumpWidget(
      _testApp(repository, const McpToolsPage(deviceId: 'device-1')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mcp-add-action')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('mcp-name-field')), '额度草稿');
    await tester.enterText(
      find.byKey(const Key('mcp-url-field')),
      'https://example.com/mcp',
    );
    await tester.tap(find.byKey(const Key('mcp-save-action')));
    await tester.pumpAndSettle();

    expect(find.text('额度草稿'), findsOneWidget);
    expect(find.text('资源额度已用尽，暂时无法继续创建'), findsWidgets);
    final save = tester.widget<FilledButton>(
      find.byKey(const Key('mcp-save-action')),
    );
    expect(save.onPressed, isNull);
    verify(() => repository.createMcpTool(any())).called(1);
  });

  testWidgets('MCP stale update closes the editor and refreshes the list', (
    tester,
  ) async {
    final repository = MockAiResourceRepository();
    var listCalls = 0;
    when(() => repository.listMcpTools()).thenAnswer((_) async {
      listCalls++;
      return listCalls == 1
          ? const <McpToolSummary>[
              McpToolSummary(
                id: 'mcp-stale',
                name: '旧工具',
                source: McpToolSource.application,
              ),
            ]
          : const <McpToolSummary>[];
    });
    when(() => repository.getMcpTool('mcp-stale')).thenAnswer(
      (_) async => McpToolDetail(
        id: 'mcp-stale',
        source: McpToolSource.application,
        name: '旧工具',
        description: '',
        enabled: true,
        appId: 'current-app',
        config: <String, Object?>{
          'url': 'https://example.com/mcp',
          'type': 'streamableHttp',
        },
      ),
    );
    when(() => repository.updateMcpTool('mcp-stale', any())).thenThrow(
      AppFailure.business(
        code: 40400,
        message: 'gone',
        serviceKind: ServiceKind.ai,
      ),
    );

    await tester.pumpWidget(
      _testApp(repository, const McpToolsPage(deviceId: 'device-1')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('查看/管理'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑工具'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mcp-save-action')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('mcp-save-action')), findsNothing);
    expect(find.text('旧工具'), findsNothing);
    expect(find.text('MCP 工具已不可编辑，目录已刷新'), findsOneWidget);
    expect(listCalls, 2);
  });

  testWidgets('knowledge page exposes index selection and upload stages', (
    tester,
  ) async {
    final repository = MockAiResourceRepository();
    when(() => repository.listKnowledgeIndexes()).thenAnswer(
      (_) async => <KnowledgeIndex>[
        KnowledgeIndex(
          id: 'knowledge-1',
          name: '产品知识',
          description: '说明书',
          documentIds: const <String>['document-1'],
        ),
      ],
    );
    when(() => repository.listKnowledgeDocuments('knowledge-1')).thenAnswer(
      (_) async => const <KnowledgeDocument>[
        KnowledgeDocument(
          documentId: 'document-1',
          name: 'guide.md',
          size: 1024,
        ),
      ],
    );
    when(() => repository.listKnowledgeFiles()).thenAnswer(
      (_) async => const <KnowledgeDocument>[
        KnowledgeDocument(
          documentId: 'document-1',
          name: 'guide.md',
          size: 1024,
        ),
      ],
    );

    await tester.pumpWidget(_testApp(repository, const KnowledgePage()));
    await tester.pumpAndSettle();

    expect(tester.widget<Text>(find.text('知识库')).style?.fontSize, 18);
    expect(find.text('产品知识'), findsOneWidget);
    expect(find.text('guide.md'), findsOneWidget);
    expect(find.text('1.0 KB'), findsOneWidget);
    expect(find.byKey(const Key('knowledge-use-action')), findsOneWidget);
    expect(find.byKey(const Key('knowledge-upload-action')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('knowledge refresh failure leaves the old catalog read-only', (
    tester,
  ) async {
    final repository = MockAiResourceRepository();
    final refresh = Completer<List<KnowledgeIndex>>();
    var listCalls = 0;
    when(() => repository.listKnowledgeIndexes()).thenAnswer((_) {
      listCalls++;
      return listCalls == 1
          ? Future<List<KnowledgeIndex>>.value(<KnowledgeIndex>[
              KnowledgeIndex(
                id: 'knowledge-1',
                name: '旧知识库',
                description: '',
                documentIds: const <String>[],
              ),
              KnowledgeIndex(
                id: 'knowledge-2',
                name: '另一个旧知识库',
                description: '',
                documentIds: const <String>[],
              ),
            ])
          : refresh.future;
    });
    when(
      () => repository.listKnowledgeFiles(),
    ).thenAnswer((_) async => const <KnowledgeDocument>[]);
    when(
      () => repository.listKnowledgeDocuments(any()),
    ).thenAnswer((_) async => const <KnowledgeDocument>[]);

    await tester.pumpWidget(_testApp(repository, const KnowledgePage()));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(KnowledgePage)),
    );
    final controller = container.read(knowledgeControllerProvider.notifier);
    final refreshFuture = controller.loadIndexes();
    await tester.pump();

    expect(
      find.byKey(const Key('knowledge-stale-catalog-notice')),
      findsOneWidget,
    );
    expect(
      tester
          .widget<TextButton>(find.byKey(const Key('knowledge-use-action')))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<OutlinedButton>(find.widgetWithText(OutlinedButton, '编辑'))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const Key('knowledge-upload-action')),
          )
          .onPressed,
      isNull,
    );

    refresh.completeError(Exception('refresh failed'));
    await refreshFuture;
    await tester.pump();

    expect(
      find.byKey(const Key('knowledge-stale-catalog-notice')),
      findsOneWidget,
    );
    await controller.selectIndex('knowledge-2');
    expect(
      container.read(knowledgeControllerProvider).selectedIndexId,
      'knowledge-1',
    );
    expect(
      tester
          .widget<TextButton>(find.byKey(const Key('knowledge-use-action')))
          .onPressed,
      isNull,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('accepted knowledge catalog rejects old-frame callbacks', (
    tester,
  ) async {
    final repository = MockAiResourceRepository();
    final refresh = Completer<List<KnowledgeIndex>>();
    var listCalls = 0;
    when(() => repository.listKnowledgeIndexes()).thenAnswer((_) {
      listCalls++;
      return listCalls == 1
          ? Future<List<KnowledgeIndex>>.value(<KnowledgeIndex>[
              KnowledgeIndex(
                id: 'knowledge-old',
                name: '旧知识库',
                description: '',
                documentIds: const <String>[],
              ),
            ])
          : refresh.future;
    });
    when(
      () => repository.listKnowledgeFiles(),
    ).thenAnswer((_) async => const <KnowledgeDocument>[]);
    when(
      () => repository.listKnowledgeDocuments(any()),
    ).thenAnswer((_) async => const <KnowledgeDocument>[]);

    await tester.pumpWidget(_testApp(repository, const KnowledgePage()));
    await tester.pumpAndSettle();
    final oldUse = tester
        .widget<TextButton>(find.byKey(const Key('knowledge-use-action')))
        .onPressed!;
    final oldSelect = tester
        .widget<DropdownButtonFormField<String>>(
          find.byKey(const Key('knowledge-select-knowledge-old')),
        )
        .onChanged!;
    final container = ProviderScope.containerOf(
      tester.element(find.byType(KnowledgePage)),
    );
    final controller = container.read(knowledgeControllerProvider.notifier);
    final refreshFuture = controller.loadIndexes();
    refresh.complete(const <KnowledgeIndex>[]);
    await refreshFuture;

    oldUse();
    oldSelect('knowledge-old');
    await tester.pump();

    expect(find.byType(KnowledgePage), findsOneWidget);
    expect(container.read(knowledgeControllerProvider).selectedIndexId, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('knowledge child catalogs keep stale rows read-only', (
    tester,
  ) async {
    final repository = MockAiResourceRepository();
    final documentsRefresh = Completer<List<KnowledgeDocument>>();
    final filesRefresh = Completer<List<KnowledgeDocument>>();
    var documentCalls = 0;
    var fileCalls = 0;
    when(() => repository.listKnowledgeIndexes()).thenAnswer(
      (_) async => <KnowledgeIndex>[
        KnowledgeIndex(
          id: 'knowledge-1',
          name: '知识库',
          description: '',
          documentIds: const <String>['document-old'],
        ),
      ],
    );
    when(() => repository.listKnowledgeDocuments('knowledge-1')).thenAnswer((
      _,
    ) {
      documentCalls++;
      if (documentCalls == 1) {
        return Future<List<KnowledgeDocument>>.value(const <KnowledgeDocument>[
          KnowledgeDocument(
            documentId: 'document-old',
            name: 'old.md',
            size: 1,
          ),
        ]);
      }
      if (documentCalls == 2) return documentsRefresh.future;
      return Future<List<KnowledgeDocument>>.value(const <KnowledgeDocument>[]);
    });
    when(() => repository.listKnowledgeFiles()).thenAnswer((_) {
      fileCalls++;
      if (fileCalls == 1) {
        return Future<List<KnowledgeDocument>>.value(const <KnowledgeDocument>[
          KnowledgeDocument(
            documentId: 'document-old',
            name: 'old.md',
            size: 1,
          ),
        ]);
      }
      if (fileCalls == 2) return filesRefresh.future;
      return Future<List<KnowledgeDocument>>.value(const <KnowledgeDocument>[]);
    });

    await tester.pumpWidget(_testApp(repository, const KnowledgePage()));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(KnowledgePage)),
    );
    final controller = container.read(knowledgeControllerProvider.notifier);
    final documentsFuture = controller.loadDocuments();
    final filesFuture = controller.loadFiles();
    await tester.pump();

    expect(
      find.byKey(const Key('knowledge-stale-documents-notice')),
      findsOneWidget,
    );
    expect(
      tester
          .widget<PopupMenuButton<String>>(
            find.byKey(const Key('knowledge-document-actions-document-old')),
          )
          .enabled,
      isFalse,
    );
    await tester.drag(find.byType(ListView), const Offset(0, -700));
    await tester.pump();
    expect(
      find.byKey(const Key('knowledge-stale-files-notice')),
      findsOneWidget,
    );
    expect(
      tester
          .widget<PopupMenuButton<String>>(
            find.byKey(const Key('knowledge-file-actions-document-old')),
          )
          .enabled,
      isFalse,
    );

    documentsRefresh.completeError(Exception('documents refresh failed'));
    filesRefresh.completeError(Exception('files refresh failed'));
    await Future.wait<void>(<Future<void>>[documentsFuture, filesFuture]);
    await tester.pump();

    expect(
      find.byKey(const Key('knowledge-stale-files-notice')),
      findsOneWidget,
    );
    final oldFileAction = tester
        .widget<PopupMenuButton<String>>(
          find.byKey(const Key('knowledge-file-actions-document-old')),
        )
        .onSelected!;
    await tester.drag(find.byType(ListView), const Offset(0, 700));
    await tester.pump();
    expect(
      find.byKey(const Key('knowledge-stale-documents-notice')),
      findsOneWidget,
    );
    final oldDocumentAction = tester
        .widget<PopupMenuButton<String>>(
          find.byKey(const Key('knowledge-document-actions-document-old')),
        )
        .onSelected!;

    await Future.wait<void>(<Future<void>>[
      controller.loadDocuments(),
      controller.loadFiles(),
    ]);
    oldDocumentAction('remove');
    oldFileAction('associate');
    await tester.pump();

    verifyNever(() => repository.getKnowledgeIndex(any()));
    verifyNever(() => repository.setKnowledgeDocuments(any(), any()));
    expect(tester.takeException(), isNull);
  });

  testWidgets('knowledge create failure keeps the dialog draft in place', (
    tester,
  ) async {
    final repository = MockAiResourceRepository();
    when(
      () => repository.listKnowledgeIndexes(),
    ).thenAnswer((_) async => <KnowledgeIndex>[]);
    when(
      () => repository.listKnowledgeFiles(),
    ).thenAnswer((_) async => <KnowledgeDocument>[]);
    when(
      () => repository.createKnowledgeIndex(
        name: any(named: 'name'),
        description: any(named: 'description'),
      ),
    ).thenThrow(
      AppFailure.business(
        code: 50200,
        message: 'upstream',
        serviceKind: ServiceKind.ai,
      ),
    );

    await tester.pumpWidget(_testApp(repository, const KnowledgePage()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('新建知识库'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('knowledge-index-name-field')),
      '失败后仍保留',
    );
    await tester.tap(find.byKey(const Key('knowledge-index-save-action')));
    await tester.pumpAndSettle();

    expect(find.text('失败后仍保留'), findsOneWidget);
    expect(find.text('AI 服务暂时不可用，请稍后重试'), findsWidgets);
    expect(
      find.byKey(const Key('knowledge-index-save-action')),
      findsOneWidget,
    );
  });

  testWidgets(
    'knowledge quota failure keeps the draft and disables resubmission',
    (tester) async {
      final repository = MockAiResourceRepository();
      when(
        () => repository.listKnowledgeIndexes(),
      ).thenAnswer((_) async => <KnowledgeIndex>[]);
      when(
        () => repository.listKnowledgeFiles(),
      ).thenAnswer((_) async => <KnowledgeDocument>[]);
      when(
        () => repository.createKnowledgeIndex(
          name: any(named: 'name'),
          description: any(named: 'description'),
        ),
      ).thenThrow(
        AppFailure.business(
          code: 42900,
          message: 'quota reached',
          serviceKind: ServiceKind.ai,
        ),
      );

      await tester.pumpWidget(_testApp(repository, const KnowledgePage()));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('新建知识库'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('knowledge-index-name-field')),
        '额度知识库',
      );
      await tester.tap(find.byKey(const Key('knowledge-index-save-action')));
      await tester.pumpAndSettle();

      expect(find.text('额度知识库'), findsOneWidget);
      expect(find.text('资源额度已用尽，暂时无法继续创建'), findsWidgets);
      final save = tester.widget<FilledButton>(
        find.byKey(const Key('knowledge-index-save-action')),
      );
      expect(save.onPressed, isNull);
      verify(
        () => repository.createKnowledgeIndex(
          name: any(named: 'name'),
          description: any(named: 'description'),
        ),
      ).called(1);
    },
  );

  testWidgets(
    'knowledge submitted without directory confirmation cannot be reposted',
    (tester) async {
      final repository = MockAiResourceRepository();
      var listCalls = 0;
      when(() => repository.listKnowledgeIndexes()).thenAnswer((_) async {
        listCalls++;
        if (listCalls == 1) return <KnowledgeIndex>[];
        throw Exception('refresh failed');
      });
      when(
        () => repository.listKnowledgeFiles(),
      ).thenAnswer((_) async => <KnowledgeDocument>[]);
      when(
        () => repository.createKnowledgeIndex(
          name: any(named: 'name'),
          description: any(named: 'description'),
        ),
      ).thenAnswer((_) async => 'knowledge-created');

      await tester.pumpWidget(_testApp(repository, const KnowledgePage()));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('新建知识库'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('knowledge-index-name-field')),
        '已提交知识库',
      );
      await tester.tap(find.byKey(const Key('knowledge-index-save-action')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('knowledge-index-save-action')),
        findsNothing,
      );
      expect(find.text('知识库已提交创建，目录尚未确认，请刷新后再使用'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.ancestor(
                of: find.byIcon(Icons.add_rounded),
                matching: find.byType(IconButton),
              ),
            )
            .onPressed,
        isNull,
      );
      verify(
        () => repository.createKnowledgeIndex(
          name: any(named: 'name'),
          description: any(named: 'description'),
        ),
      ).called(1);
    },
  );

  testWidgets('knowledge stale update closes the editor and refreshes', (
    tester,
  ) async {
    final repository = MockAiResourceRepository();
    var listCalls = 0;
    when(() => repository.listKnowledgeIndexes()).thenAnswer((_) async {
      listCalls++;
      return listCalls == 1
          ? <KnowledgeIndex>[
              KnowledgeIndex(
                id: 'knowledge-stale',
                name: '旧知识库',
                description: '',
                documentIds: const <String>[],
              ),
            ]
          : <KnowledgeIndex>[];
    });
    when(
      () => repository.listKnowledgeFiles(),
    ).thenAnswer((_) async => <KnowledgeDocument>[]);
    when(
      () => repository.listKnowledgeDocuments('knowledge-stale'),
    ).thenAnswer((_) async => <KnowledgeDocument>[]);
    when(
      () => repository.updateKnowledgeIndex(
        'knowledge-stale',
        name: any(named: 'name'),
        description: any(named: 'description'),
      ),
    ).thenThrow(
      AppFailure.business(
        code: 40400,
        message: 'gone',
        serviceKind: ServiceKind.ai,
      ),
    );

    await tester.pumpWidget(_testApp(repository, const KnowledgePage()));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, '编辑'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('knowledge-index-save-action')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('knowledge-index-save-action')), findsNothing);
    expect(find.text('旧知识库'), findsNothing);
    expect(find.text('知识库已不可编辑，目录已刷新'), findsOneWidget);
    expect(listCalls, 2);
  });

  testWidgets('default knowledge index is visible but not writable', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final repository = MockAiResourceRepository();
    when(() => repository.listKnowledgeIndexes()).thenAnswer(
      (_) async => <KnowledgeIndex>[
        KnowledgeIndex(
          id: 'default-index',
          name: '平台知识库',
          description: '',
          documentIds: const <String>[],
          isDefault: true,
        ),
      ],
    );
    when(
      () => repository.listKnowledgeFiles(),
    ).thenAnswer((_) async => const <KnowledgeDocument>[]);
    when(() => repository.listKnowledgeDocuments('default-index')).thenAnswer(
      (_) async => const <KnowledgeDocument>[
        KnowledgeDocument(
          documentId: 'platform-doc',
          name: 'platform.md',
          size: 1,
        ),
      ],
    );

    await tester.pumpWidget(_testApp(repository, const KnowledgePage()));
    await tester.pumpAndSettle();

    expect(find.text('平台默认 · 只读'), findsOneWidget);
    final edit = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, '编辑'),
    );
    final delete = tester.widget<TextButton>(
      find.widgetWithText(TextButton, '删除'),
    );
    expect(edit.onPressed, isNull);
    expect(delete.onPressed, isNull);
    final upload = tester.widget<FilledButton>(
      find.byKey(const Key('knowledge-upload-action')),
    );
    expect(upload.onPressed, isNull);
    expect(find.byType(PopupMenuButton<String>), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

Widget _testApp(AiResourceRepository repository, Widget home) {
  return ProviderScope(
    overrides: <Override>[
      aiResourceRepositoryProvider.overrideWithValue(repository),
    ],
    child: MaterialApp(theme: AppTheme.light, home: home),
  );
}

McpToolDetail _writableMcpDetail(String id, String name) {
  return McpToolDetail(
    id: id,
    source: McpToolSource.application,
    name: name,
    description: '',
    enabled: true,
    appId: 'app-current',
    config: <String, Object?>{
      'name': name,
      'url': 'https://example.com/mcp',
      'type': 'streamableHttp',
    },
  );
}

DevicePluginDetail _pluginDetail(String id, String name) {
  return DevicePluginDetail.fromJson(<String, Object?>{
    'id': id,
    'name': name,
    'description': '',
    'action': 'read_only',
    'input_params': <Object?>[],
    'return_params': <Object?>[],
  }, fallbackId: id);
}
