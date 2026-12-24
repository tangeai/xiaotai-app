import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:thingconnect/app/app.dart';
import 'package:thingconnect/app/app_config.dart';
import 'package:thingconnect/app/app_router.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/storage/session_store.dart';
import 'package:thingconnect/features/agents/agent_controllers.dart';
import 'package:thingconnect/features/agents/agent_models.dart';
import 'package:thingconnect/features/agents/agent_repository.dart';
import 'package:thingconnect/features/agents/ai_resource_controllers.dart';
import 'package:thingconnect/features/agents/ai_resource_models.dart';
import 'package:thingconnect/features/agents/ai_resource_repository.dart';
import 'package:thingconnect/features/agents/role_import.dart';
import 'package:thingconnect/features/agents/voice_preview_player.dart';
import 'package:thingconnect/features/devices/device_models.dart';
import 'package:thingconnect/features/devices/device_repository.dart';
import 'package:thingconnect/features/group_talk/group_talk_models.dart';
import 'package:thingconnect/features/group_talk/group_talk_repository.dart';

import '../../helpers/device_fixtures.dart';
import '../../helpers/in_memory_session_store.dart';
import '../../helpers/mocks.dart';

Future<void> expandResources(WidgetTester tester) async {
  expect(find.byKey(const Key('agent-manage-knowledge-action')), findsNothing);
  for (final label in ['知识库', 'MCP 工具', '设备插件']) {
    final tile = find.widgetWithText(ExpansionTile, label);
    await tester.ensureVisible(tile);
    await tester.tap(find.descendant(of: tile, matching: find.text(label)));
    await tester.pumpAndSettle();
  }
}

void main() {
  setUpAll(() {
    registerFallbackValue(_roleInput('fallback'));
  });

  testWidgets('list can switch directly and rechecks pending copies', (
    tester,
  ) async {
    _configureDisplay(tester, const Size(390, 844));
    final harness = _AgentHarness();
    FlutterSecureStorage.setMockInitialValues({});
    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('device-agent-summary')));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ThingConnectApp)),
    );
    await container.read(copyGuardProvider).begin();
    expect(find.text('导出'), findsWidgets);
    await tester.tap(find.text('创建副本').last);
    await tester.pumpAndSettle();
    expect(find.text('确认已核对副本'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(await container.read(copyGuardProvider).pending(), isTrue);
    await tester.tap(find.text('切换'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '切换'));
    await tester.pumpAndSettle();
    expect(harness.binding.roleId, 'role-existing');
  });
  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets(
      'role controls remain accessible at $width with enlarged text',
      (tester) async {
        _configureDisplay(tester, Size(width, 844), textScaleFactor: 1.6);
        final harness = _AgentHarness();
        await tester.pumpWidget(harness.app());
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('device-agent-summary')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const Key('agent-new-action')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          tester.getTopLeft(find.byKey(const Key('agent-save-action'))).dy,
          lessThan(tester.getTopLeft(find.text('从文件导入')).dy),
        );
        expect(
          tester.getCenter(find.byKey(const Key('agent-name-new'))).dx,
          lessThan(tester.getCenter(find.text('国内')).dx),
        );
      },
    );
  }
  testWidgets('public device flow creates, saves, and binds an AI role', (
    tester,
  ) async {
    _configureDisplay(tester, const Size(390, 844));
    final harness = _AgentHarness();

    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('device-agent-summary')));
    await tester.pumpAndSettle();
    expect(find.text('系统默认'), findsWidgets);
    expect(find.byKey(const Key('agent-new-action')), findsOneWidget);

    await tester.tap(find.byKey(const Key('agent-new-action')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('agent-name-new')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('agent-name-new')), '旅行助手');
    await tester.enterText(
      find.byKey(const Key('agent-prompt-new')),
      '用简洁中文回答旅行问题',
    );
    await tester.ensureVisible(find.byKey(const Key('agent-save-action')));
    await tester.tap(find.byKey(const Key('agent-save-action')));
    await tester.pumpAndSettle();

    expect(find.text('智能体已保存'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('agent-bind-action')));
    await tester.tap(find.byKey(const Key('agent-bind-action')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('切换'));
    await tester.pumpAndSettle();

    expect(find.text('已绑定到当前设备'), findsOneWidget);
    expect(harness.binding.roleId, 'role-new');
    verify(() => harness.agents.createRole(any())).called(1);
    verify(() => harness.agents.bindRole('TIRZ00000001', 'role-new')).called(1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide canonical deep link keeps the default role read-only', (
    tester,
  ) async {
    _configureDisplay(tester, const Size(1024, 900), textScaleFactor: 2);
    final harness = _AgentHarness();

    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ThingConnectApp)),
    );
    container
        .read(appRouterProvider)
        .go(AppRoutes.agentEditPath('TIRZ00000001', 'default-role'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('agent-role-list')), findsOneWidget);
    expect(find.text('这是系统默认角色，只能查看。要自定义请新建角色。'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('设备 TIRZ00000001')).style?.fontSize,
      18,
    );
    final defaultRoleTitle = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const Key('agent-role-default-role')),
        matching: find.text('系统默认'),
      ),
    );
    expect(defaultRoleTitle.style?.fontSize, 14);
    expect(defaultRoleTitle.style?.color, AppColors.inkSoft);
    final defaultRoleDescription = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const Key('agent-role-default-role')),
        matching: find.text('测试角色'),
      ),
    );
    expect(defaultRoleDescription.style?.fontSize, 12);
    expect(defaultRoleDescription.style?.color, AppColors.subtle);
    expect(
      find.byKey(const Key('agent-restore-default-action')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('agent-save-action')), findsNothing);

    await tester.enterText(
      find.byKey(const Key('agent-search-field')),
      '不存在的角色',
    );
    await tester.pump();
    expect(find.text('系统默认'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('read-only default role displays its stored voice id', (
    tester,
  ) async {
    _configureDisplay(tester, const Size(390, 844));
    final harness = _AgentHarness();
    harness.defaultRole = _role(
      'default-role',
      '系统默认',
      voiceId: 'voice-default',
    );

    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ThingConnectApp)),
    );
    container
        .read(appRouterProvider)
        .go(AppRoutes.agentEditPath('TIRZ00000001', 'default-role'));
    await tester.pumpAndSettle();
    expect(find.text('voice-default'), findsNothing);
    await tester.ensureVisible(find.text('语音设置'));
    await tester.tap(find.text('语音设置'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('voice-default'));

    expect(find.text('voice-default'), findsOneWidget);
    expect(find.text('这是系统默认角色，只能查看。要自定义请新建角色。'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide role switch confirms dirty draft before replacing editor', (
    tester,
  ) async {
    _configureDisplay(tester, const Size(1024, 900));
    final harness = _AgentHarness();

    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ThingConnectApp)),
    );
    container
        .read(appRouterProvider)
        .go(AppRoutes.agentEditPath('TIRZ00000001', 'role-existing'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('agent-name-role-existing')),
      '尚未保存的名称',
    );
    await tester.tap(find.byKey(const Key('agent-role-default-role')));
    await tester.pumpAndSettle();
    expect(find.text('放弃未保存修改？'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('尚未保存的名称'), findsOneWidget);
    expect(find.byKey(const Key('agent-save-action')), findsOneWidget);

    await tester.tap(find.byKey(const Key('agent-role-default-role')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('放弃修改'));
    await tester.pumpAndSettle();
    expect(find.text('这是系统默认角色，只能查看。要自定义请新建角色。'), findsOneWidget);
    expect(find.byKey(const Key('agent-save-action')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide refresh keeps a dirty editor when its role disappears', (
    tester,
  ) async {
    _configureDisplay(tester, const Size(1024, 900));
    final harness = _AgentHarness();

    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ThingConnectApp)),
    );
    container
        .read(appRouterProvider)
        .go(AppRoutes.agentEditPath('TIRZ00000001', 'role-existing'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('agent-name-role-existing')),
      '刷新后仍保留的草稿',
    );
    harness.roles.clear();
    await tester.tap(find.byTooltip('刷新 AI 角色'));
    await tester.pumpAndSettle();

    expect(find.text('刷新后仍保留的草稿'), findsOneWidget);
    expect(find.byKey(const Key('agent-save-action')), findsOneWidget);
    expect(find.text('选择或新建智能体'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('resource round trip preserves unsaved role draft', (
    tester,
  ) async {
    _configureDisplay(tester, const Size(390, 844));
    final harness = _AgentHarness();

    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ThingConnectApp)),
    );
    container
        .read(appRouterProvider)
        .go(AppRoutes.agentNewPath('TIRZ00000001'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('agent-name-new')), '未保存角色');
    await tester.enterText(
      find.byKey(const Key('agent-prompt-new')),
      '这段设定必须跨资源页保留',
    );
    await tester.ensureVisible(find.text('扩展能力'));
    await tester.tap(find.text('扩展能力'));
    await tester.pumpAndSettle();
    await expandResources(tester);
    await tester.ensureVisible(
      find.byKey(const Key('agent-manage-knowledge-action')),
    );
    await tester.tap(find.byKey(const Key('agent-manage-knowledge-action')));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('新建知识库'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('knowledge-index-name-field')),
      '资源知识',
    );
    await tester.tap(find.byKey(const Key('knowledge-index-save-action')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('knowledge-use-action')));
    await tester.pumpAndSettle();
    expect(find.text('资源知识'), findsWidgets);
    await tester.ensureVisible(find.text('角色'));
    await tester.tap(find.text('角色'));
    await tester.pumpAndSettle();
    expect(find.text('未保存角色'), findsOneWidget);
    expect(find.text('这段设定必须跨资源页保留'), findsOneWidget);
    verifyNever(() => harness.agents.createRole(any()));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'knowledge return preserves the draft when refresh rejects the selected id',
    (tester) async {
      _configureDisplay(tester, const Size(390, 844));
      final harness = _AgentHarness();
      harness.roles[0] = _role(
        'role-existing',
        '学习伙伴',
        knowledgeIndexId: 'knowledge-original',
      );
      harness.knowledgeIndexes.addAll(<KnowledgeIndex>[
        KnowledgeIndex(
          id: 'knowledge-original',
          name: '原知识库',
          description: '',
          documentIds: <String>[],
        ),
        KnowledgeIndex(
          id: 'knowledge-candidate',
          name: '候选知识库',
          description: '',
          documentIds: <String>[],
        ),
      ]);

      await tester.pumpWidget(harness.app());
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ThingConnectApp)),
      );
      container
          .read(appRouterProvider)
          .go(AppRoutes.agentEditPath('TIRZ00000001', 'role-existing'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('扩展能力'));
      await tester.tap(find.text('扩展能力'));
      await tester.pumpAndSettle();
      await expandResources(tester);
      await tester.ensureVisible(
        find.byKey(const Key('agent-manage-knowledge-action')),
      );
      await tester.tap(find.byKey(const Key('agent-manage-knowledge-action')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('knowledge-select-knowledge-original')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('候选知识库').last);
      await tester.pumpAndSettle();

      final useKnowledge = tester
          .widget<TextButton>(find.byKey(const Key('knowledge-use-action')))
          .onPressed!;
      harness.knowledgeIndexes.clear();
      useKnowledge();
      await tester.pumpAndSettle();

      expect(find.text('知识库目录未确认该选择，已保留原选择'), findsOneWidget);
      expect(find.text('knowledge-original（已失效，可清除）'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('agent-save-action')));
      await tester.tap(find.byKey(const Key('agent-save-action')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '保存').last);
      await tester.pumpAndSettle();

      final input =
          verify(
                () => harness.agents.updateRole('role-existing', captureAny()),
              ).captured.single
              as RoleInput;
      expect(
        input.agentConfig['ali_rag'],
        containsPair('index_id', 'knowledge-original'),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'missing selected editable resources stay visible and can be removed',
    (tester) async {
      _configureDisplay(tester, const Size(390, 844));
      final harness = _AgentHarness();
      harness.roles[0] = _role(
        'role-existing',
        '学习伙伴',
        knowledgeIndexId: 'missing-knowledge',
        mcpToolIds: const <String>['missing-mcp'],
        devicePluginIds: const <String>['missing-plugin'],
      );

      await tester.pumpWidget(harness.app());
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ThingConnectApp)),
      );
      container
          .read(appRouterProvider)
          .go(AppRoutes.agentEditPath('TIRZ00000001', 'role-existing'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('扩展能力'));
      await tester.tap(find.text('扩展能力'));
      await tester.pumpAndSettle();
      await expandResources(tester);
      expect(find.text('missing-mcp（已失效，可移除）'), findsOneWidget);
      expect(find.text('设备插件'), findsOneWidget);
      expect(find.text('查看设备插件'), findsNothing);
      expect(find.text('missing-plugin（已失效，可移除）'), findsOneWidget);
      expect(find.text('missing-knowledge（已失效，可清除）'), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const Key('agent-clear-missing-knowledge-action')),
      );
      await tester.tap(
        find.byKey(const Key('agent-clear-missing-knowledge-action')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('清除'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('agent-missing-resource-missing-mcp')),
      );
      await tester.tap(
        find.byKey(const Key('agent-missing-resource-missing-mcp')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('解除关联'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('agent-save-action')));
      await tester.tap(find.byKey(const Key('agent-save-action')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '保存').last);
      await tester.pumpAndSettle();

      final input =
          verify(
                () => harness.agents.updateRole('role-existing', captureAny()),
              ).captured.single
              as RoleInput;
      expect(input.agentConfig['mcp_tools'], isEmpty);
      expect(input.agentConfig['device_plugins'], const <String>[
        'missing-plugin',
      ]);
      expect(input.agentConfig['ali_rag'], isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('unavailable resource catalogs preserve existing selections', (
    tester,
  ) async {
    _configureDisplay(tester, const Size(390, 844));
    final harness = _AgentHarness();
    harness.roles[0] = _role(
      'role-existing',
      '学习伙伴',
      knowledgeIndexId: 'knowledge-kept',
      mcpToolIds: const <String>['mcp-kept'],
      devicePluginIds: const <String>['plugin-kept'],
    );
    when(
      () => harness.resources.listKnowledgeIndexes(),
    ).thenThrow(Exception('knowledge unavailable'));
    when(
      () => harness.resources.listMcpTools(),
    ).thenThrow(Exception('mcp unavailable'));
    when(
      () => harness.resources.listPlugins(),
    ).thenThrow(Exception('plugins unavailable'));

    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ThingConnectApp)),
    );
    container
        .read(appRouterProvider)
        .go(AppRoutes.agentEditPath('TIRZ00000001', 'role-existing'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('扩展能力'));
    await tester.tap(find.text('扩展能力'));
    await tester.pumpAndSettle();
    await expandResources(tester);
    expect(find.text('knowledge-kept（目录未确认，已保留）'), findsOneWidget);
    expect(find.text('mcp-kept（目录未确认，已保留）'), findsOneWidget);
    expect(find.text('设备插件'), findsOneWidget);
    expect(find.text('查看设备插件'), findsNothing);
    expect(find.text('plugin-kept（目录未确认，已保留）'), findsOneWidget);
    expect(find.textContaining('已失效'), findsNothing);
    expect(
      find.byKey(const Key('agent-clear-missing-knowledge-action')),
      findsNothing,
    );

    await tester.ensureVisible(find.byKey(const Key('agent-save-action')));
    await tester.tap(find.byKey(const Key('agent-save-action')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '保存').last);
    await tester.pumpAndSettle();

    final input =
        verify(
              () => harness.agents.updateRole('role-existing', captureAny()),
            ).captured.single
            as RoleInput;
    expect(input.agentConfig['mcp_tools'], const <String>['mcp-kept']);
    expect(input.agentConfig['device_plugins'], const <String>['plugin-kept']);
    expect(
      input.agentConfig['ali_rag'],
      containsPair('index_id', 'knowledge-kept'),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('stale catalogs cannot clear selections while refresh fails', (
    tester,
  ) async {
    _configureDisplay(tester, const Size(390, 844));
    final harness = _AgentHarness();
    harness.roles[0] = _role(
      'role-existing',
      '学习伙伴',
      knowledgeIndexId: 'knowledge-stale',
      mcpToolIds: const <String>['mcp-stale'],
      devicePluginIds: const <String>['plugin-stale'],
    );
    final knowledgeRefresh = Completer<List<KnowledgeIndex>>();
    final mcpRefresh = Completer<List<McpToolSummary>>();
    var knowledgeCalls = 0;
    var mcpCalls = 0;
    when(() => harness.resources.listKnowledgeIndexes()).thenAnswer((_) {
      knowledgeCalls++;
      return knowledgeCalls == 1
          ? Future<List<KnowledgeIndex>>.value(const <KnowledgeIndex>[])
          : knowledgeRefresh.future;
    });
    when(() => harness.resources.listMcpTools()).thenAnswer((_) {
      mcpCalls++;
      return mcpCalls == 1
          ? Future<List<McpToolSummary>>.value(const <McpToolSummary>[])
          : mcpRefresh.future;
    });

    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ThingConnectApp)),
    );
    container
        .read(appRouterProvider)
        .go(AppRoutes.agentEditPath('TIRZ00000001', 'role-existing'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('扩展能力'));
    await tester.tap(find.text('扩展能力'));
    await tester.pumpAndSettle();
    await expandResources(tester);
    expect(find.text('knowledge-stale（已失效，可清除）'), findsOneWidget);
    expect(find.text('mcp-stale（已失效，可移除）'), findsOneWidget);
    expect(find.text('plugin-stale（已失效，可移除）'), findsOneWidget);

    final catalog = container.read(
      aiResourceCatalogControllerProvider.notifier,
    );
    final knowledgeFuture = catalog.refreshKnowledge();
    final mcpFuture = catalog.refreshMcp();
    await tester.pump();

    expect(find.text('knowledge-stale（目录未确认，已保留）'), findsOneWidget);
    expect(find.text('mcp-stale（目录未确认，已保留）'), findsOneWidget);
    expect(find.text('plugin-stale（目录未确认，已保留）'), findsNothing);
    expect(
      find.byKey(const Key('agent-clear-missing-knowledge-action')),
      findsNothing,
    );
    expect(
      tester
          .widget<InkWell>(
            find.descendant(
              of: find.byKey(const Key('agent-unverified-resource-mcp-stale')),
              matching: find.byType(InkWell),
            ),
          )
          .onTap,
      isNull,
    );

    knowledgeRefresh.completeError(Exception('knowledge refresh failed'));
    mcpRefresh.completeError(Exception('mcp refresh failed'));
    await Future.wait<void>(<Future<void>>[knowledgeFuture, mcpFuture]);
    await tester.pump();

    expect(find.text('knowledge-stale（目录未确认，已保留）'), findsOneWidget);
    expect(find.text('mcp-stale（目录未确认，已保留）'), findsOneWidget);
    expect(find.text('plugin-stale（目录未确认，已保留）'), findsNothing);

    await tester.ensureVisible(find.byKey(const Key('agent-save-action')));
    await tester.tap(find.byKey(const Key('agent-save-action')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '保存').last);
    await tester.pumpAndSettle();

    final input =
        verify(
              () => harness.agents.updateRole('role-existing', captureAny()),
            ).captured.single
            as RoleInput;
    expect(input.agentConfig['mcp_tools'], const <String>['mcp-stale']);
    expect(input.agentConfig['device_plugins'], const <String>['plugin-stale']);
    expect(
      input.agentConfig['ali_rag'],
      containsPair('index_id', 'knowledge-stale'),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('accepted catalogs reject old-frame resource toggles', (
    tester,
  ) async {
    _configureDisplay(tester, const Size(390, 844));
    final harness = _AgentHarness();
    final knowledgeRefresh = Completer<List<KnowledgeIndex>>();
    final mcpRefresh = Completer<List<McpToolSummary>>();
    var knowledgeCalls = 0;
    var mcpCalls = 0;
    when(() => harness.resources.listKnowledgeIndexes()).thenAnswer((_) {
      knowledgeCalls++;
      return knowledgeCalls == 1
          ? Future<List<KnowledgeIndex>>.value(<KnowledgeIndex>[
              KnowledgeIndex(
                id: 'knowledge-old',
                name: '旧知识库',
                description: '',
                documentIds: const <String>[],
              ),
            ])
          : knowledgeRefresh.future;
    });
    when(() => harness.resources.listMcpTools()).thenAnswer((_) {
      mcpCalls++;
      return mcpCalls == 1
          ? Future<List<McpToolSummary>>.value(const <McpToolSummary>[
              McpToolSummary(
                id: 'mcp-old',
                name: '旧 MCP',
                source: McpToolSource.application,
              ),
            ])
          : mcpRefresh.future;
    });

    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ThingConnectApp)),
    );
    container
        .read(appRouterProvider)
        .go(AppRoutes.agentEditPath('TIRZ00000001', 'role-existing'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('扩展能力'));
    await tester.tap(find.text('扩展能力'));
    await tester.pumpAndSettle();
    await expandResources(tester);
    final oldKnowledgeChange = tester
        .widget<DropdownButtonFormField<String>>(
          find.byKey(const Key('knowledge-null')),
        )
        .onChanged!;
    final oldMcpToggle = tester
        .widget<InkWell>(
          find.descendant(
            of: find.byKey(const Key('agent-resource-mcp-old')),
            matching: find.byType(InkWell),
          ),
        )
        .onTap!;
    expect(find.byKey(const Key('agent-resource-plugin-old')), findsNothing);
    final catalog = container.read(
      aiResourceCatalogControllerProvider.notifier,
    );
    final knowledgeFuture = catalog.refreshKnowledge();
    final mcpFuture = catalog.refreshMcp();
    knowledgeRefresh.complete(const <KnowledgeIndex>[]);
    mcpRefresh.complete(const <McpToolSummary>[]);
    await Future.wait<void>(<Future<void>>[knowledgeFuture, mcpFuture]);

    oldKnowledgeChange('knowledge-old');
    oldMcpToggle();
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('agent-save-action')));
    await tester.tap(find.byKey(const Key('agent-save-action')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '保存').last);
    await tester.pumpAndSettle();

    final input =
        verify(
              () => harness.agents.updateRole('role-existing', captureAny()),
            ).captured.single
            as RoleInput;
    expect(input.agentConfig['ali_rag'], isNull);
    expect(input.agentConfig['mcp_tools'], isEmpty);
    expect(input.agentConfig['device_plugins'], isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('MCP tool chips use equal widths with a fixed gap', (
    tester,
  ) async {
    _configureDisplay(tester, const Size(390, 844));
    final harness = _AgentHarness();
    when(() => harness.resources.listMcpTools()).thenAnswer(
      (_) async => const <McpToolSummary>[
        McpToolSummary(
          id: 'mcp-left',
          name: '左侧工具',
          source: McpToolSource.application,
        ),
        McpToolSummary(
          id: 'mcp-right',
          name: '右侧工具',
          source: McpToolSource.application,
        ),
      ],
    );

    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ThingConnectApp)),
    );
    container
        .read(appRouterProvider)
        .go(AppRoutes.agentEditPath('TIRZ00000001', 'role-existing'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('扩展能力'));
    await tester.tap(find.text('扩展能力'));
    await tester.pumpAndSettle();
    await expandResources(tester);
    await tester.ensureVisible(
      find.byKey(const Key('agent-resource-mcp-left')),
    );
    await tester.pumpAndSettle();

    final selector = find.byKey(const Key('agent-mcp-tool-selector'));
    final chipWrap = tester.widget<Wrap>(
      find.descendant(of: selector, matching: find.byType(Wrap)),
    );
    expect(chipWrap.alignment, WrapAlignment.start);
    expect(chipWrap.spacing, AppSpacing.xs);

    final selectorRect = tester.getRect(selector);
    final leftChipRect = tester.getRect(
      find.descendant(
        of: find.byKey(const Key('agent-resource-mcp-left')),
        matching: find.byType(Material),
      ),
    );
    final rightChipRect = tester.getRect(
      find.descendant(
        of: find.byKey(const Key('agent-resource-mcp-right')),
        matching: find.byType(Material),
      ),
    );
    expect(leftChipRect.width, closeTo(rightChipRect.width, 1));
    expect(rightChipRect.left - leftChipRect.right, closeTo(AppSpacing.xs, 1));
    expect(leftChipRect.left, closeTo(selectorRect.left, 1));
    expect(rightChipRect.right, closeTo(selectorRect.right, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('deleting a custom role returns to the refreshed role list', (
    tester,
  ) async {
    _configureDisplay(tester, const Size(390, 844));
    final harness = _AgentHarness();

    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ThingConnectApp)),
    );
    container
        .read(appRouterProvider)
        .go(AppRoutes.agentEditPath('TIRZ00000001', 'role-existing'));
    await tester.pumpAndSettle();

    final editorSectionTitle = tester.widget<Text>(find.text('基础与行为'));
    expect(editorSectionTitle.style?.fontSize, 14);
    expect(editorSectionTitle.style?.color, AppColors.inkSoft);
    expect(
      tester
          .widget<EditableText>(
            find.descendant(
              of: find.byKey(const Key('agent-name-role-existing')),
              matching: find.byType(EditableText),
            ),
          )
          .style
          .fontSize,
      14,
    );
    expect(find.text('删除智能体'), findsNothing);
    expect(find.widgetWithText(OutlinedButton, '删除'), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('agent-delete-action')))
          .style
          ?.side
          ?.resolve(<WidgetState>{})
          ?.color,
      AppColors.danger,
    );
    final saveAction = tester.getRect(
      find.byKey(const Key('agent-save-action')),
    );
    final deleteAction = tester.getRect(
      find.byKey(const Key('agent-delete-action')),
    );
    expect(deleteAction.top, greaterThan(saveAction.bottom));

    await tester.ensureVisible(find.byKey(const Key('agent-delete-action')));
    await tester.tap(find.byKey(const Key('agent-delete-action')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, '删除'),
      ),
    );
    await tester.pumpAndSettle();

    verify(() => harness.agents.deleteRole('role-existing')).called(1);
    expect(find.byKey(const Key('agent-role-list')), findsOneWidget);
    expect(find.byKey(const Key('agent-save-action')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('saving a role disables bind and delete until refresh finishes', (
    tester,
  ) async {
    _configureDisplay(tester, const Size(390, 844));
    final harness = _AgentHarness();
    final saveRelease = Completer<void>();
    when(() => harness.agents.updateRole('role-existing', any())).thenAnswer((
      invocation,
    ) async {
      await saveRelease.future;
      final input = invocation.positionalArguments[1] as RoleInput;
      return AgentRole.fromJson(<String, Object?>{
        'id': 'role-existing',
        ...input.toJson(),
        'name': '服务端规范名',
      });
    });

    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ThingConnectApp)),
    );
    container
        .read(appRouterProvider)
        .go(AppRoutes.agentEditPath('TIRZ00000001', 'role-existing'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('agent-name-role-existing')),
      '保存中的角色',
    );
    await tester.ensureVisible(find.byKey(const Key('agent-save-action')));
    await tester.tap(find.byKey(const Key('agent-save-action')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '保存').last);
    await tester.pump();

    final editorKey = const AgentEditorKey(
      deviceId: 'TIRZ00000001',
      roleId: 'role-existing',
    );
    final nameEditor = tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(const Key('agent-name-role-existing')),
        matching: find.byType(EditableText),
      ),
    );
    expect(nameEditor.readOnly, isTrue);
    await tester.ensureVisible(
      find.byKey(const Key('agent-name-role-existing')),
    );
    await tester.tap(find.byKey(const Key('agent-name-role-existing')));
    tester.testTextInput.enterText('保存时不应接受的新值');
    await tester.pump();
    expect(
      container.read(agentEditorControllerProvider(editorKey)).draft.name,
      '保存中的角色',
    );

    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('agent-save-action')))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('agent-bind-action')))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('agent-delete-action')))
          .onPressed,
      isNull,
    );
    verifyNever(() => harness.agents.bindRole('TIRZ00000001', 'role-existing'));
    verifyNever(() => harness.agents.deleteRole('role-existing'));

    saveRelease.complete();
    await tester.pumpAndSettle();
    verify(() => harness.agents.updateRole('role-existing', any())).called(1);
    expect(
      tester
          .widget<EditableText>(
            find.descendant(
              of: find.byKey(const Key('agent-name-role-existing')),
              matching: find.byType(EditableText),
            ),
          )
          .controller
          .text,
      '服务端规范名',
    );
    expect(
      container.read(agentEditorControllerProvider(editorKey)).draft.name,
      '服务端规范名',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide role navigation stays locked during a delayed save', (
    tester,
  ) async {
    _configureDisplay(tester, const Size(1024, 900));
    final harness = _AgentHarness();
    final saveRelease = Completer<void>();
    when(() => harness.agents.updateRole('role-existing', any())).thenAnswer((
      invocation,
    ) async {
      await saveRelease.future;
      final input = invocation.positionalArguments[1] as RoleInput;
      return AgentRole.fromJson(<String, Object?>{
        'id': 'role-existing',
        ...input.toJson(),
      });
    });

    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ThingConnectApp)),
    );
    container
        .read(appRouterProvider)
        .go(AppRoutes.agentEditPath('TIRZ00000001', 'role-existing'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('agent-name-role-existing')),
      '宽屏保存中',
    );
    await tester.ensureVisible(find.byKey(const Key('agent-save-action')));
    await tester.tap(find.byKey(const Key('agent-save-action')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '保存').last);
    await tester.pump();

    expect(
      tester
          .widget<ListTile>(find.byKey(const Key('agent-role-default-role')))
          .onTap,
      isNull,
    );
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('agent-new-action')))
          .onPressed,
      isNull,
    );
    expect(find.byKey(const Key('agent-name-role-existing')), findsOneWidget);

    saveRelease.complete();
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ListTile>(find.byKey(const Key('agent-role-default-role')))
          .onTap,
      isNotNull,
    );
    verify(() => harness.agents.updateRole('role-existing', any())).called(1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('voice preview stops on lifecycle pause and editor disposal', (
    tester,
  ) async {
    _configureDisplay(tester, const Size(390, 844));
    final previewPlayer = _WidgetVoicePreviewPlayer();
    final harness = _AgentHarness(previewPlayer: previewPlayer)
      ..voices.add(
        AgentVoice(
          id: 'voice-1',
          name: '试听音色',
          languages: const <String>['zh-CN'],
          sampleUrl: 'https://example.com/voice-1.mp3',
        ),
      );
    harness.roles[0] = _role('role-existing', '学习伙伴', voiceId: 'voice-1');

    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ThingConnectApp)),
    );
    container
        .read(appRouterProvider)
        .go(AppRoutes.agentEditPath('TIRZ00000001', 'role-existing'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('voice-preview-action')), findsNothing);
    await tester.ensureVisible(find.text('语音设置'));
    await tester.tap(find.text('语音设置'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('voice-preview-action')));
    await tester.tap(find.byKey(const Key('voice-preview-action')));
    await tester.pump();
    expect(
      previewPlayer.calls,
      containsAllInOrder(<String>[
        'stop',
        'play:https://example.com/voice-1.mp3',
      ]),
    );

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pumpAndSettle();
    expect(
      previewPlayer.calls.where((call) => call == 'stop').length,
      greaterThanOrEqualTo(2),
    );

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.tap(find.byKey(const Key('voice-preview-action')));
    await tester.pump();
    expect(
      previewPlayer.calls.where((call) => call.startsWith('play:')).length,
      2,
    );

    container.read(appRouterProvider).go(AppRoutes.devices);
    await tester.pumpAndSettle();
    expect(previewPlayer.calls, contains('dispose'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('opening a resource page stops the active voice preview', (
    tester,
  ) async {
    _configureDisplay(tester, const Size(390, 844));
    final previewPlayer = _WidgetVoicePreviewPlayer();
    final harness = _AgentHarness(previewPlayer: previewPlayer)
      ..voices.add(
        AgentVoice(
          id: 'voice-1',
          name: '试听音色',
          languages: const <String>['zh-CN'],
          sampleUrl: 'https://example.com/voice-1.mp3',
        ),
      );
    harness.roles[0] = _role('role-existing', '学习伙伴', voiceId: 'voice-1');

    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ThingConnectApp)),
    );
    container
        .read(appRouterProvider)
        .go(AppRoutes.agentEditPath('TIRZ00000001', 'role-existing'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('voice-preview-action')), findsNothing);
    await tester.ensureVisible(find.text('语音设置'));
    await tester.tap(find.text('语音设置'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('voice-preview-action')));
    await tester.tap(find.byKey(const Key('voice-preview-action')));
    await tester.pump();
    await tester.ensureVisible(find.text('扩展能力'));
    await tester.tap(find.text('扩展能力'));
    await tester.pumpAndSettle();
    await expandResources(tester);
    await tester.ensureVisible(
      find.byKey(const Key('agent-manage-knowledge-action')),
    );
    await tester.tap(find.byKey(const Key('agent-manage-knowledge-action')));
    await tester.pumpAndSettle();

    expect(find.text('知识库与文件'), findsOneWidget);
    expect(
      previewPlayer.calls.where((call) => call == 'stop').length,
      greaterThanOrEqualTo(2),
    );
    expect(previewPlayer.calls, isNot(contains('dispose')));
    expect(tester.takeException(), isNull);
  });
}

class _AgentHarness {
  _AgentHarness({this.previewPlayer}) {
    when(
      () => devices.getDevices(),
    ).thenAnswer((_) async => <DeviceSummary>[deviceFixture()]);
    when(() => groupTalk.getSnapshot(any())).thenAnswer(
      (_) async => GroupTalkSnapshot.fromJson(const <String, Object?>{
        'online': true,
        'desired_state': 'left',
        'state': 'left',
      }),
    );
    when(() => agents.getDefaultRole()).thenAnswer((_) async => defaultRole);
    when(() => agents.listRoles()).thenAnswer((_) async => List.of(roles));
    when(() => agents.getBinding(any())).thenAnswer((_) async => binding);
    when(
      () => agents.listVoices(),
    ).thenAnswer((_) async => List<AgentVoice>.of(voices));
    when(() => agents.getRole(any())).thenAnswer((invocation) async {
      final id = invocation.positionalArguments.single as String;
      return roles.firstWhere((role) => role.id == id);
    });
    when(() => agents.createRole(any())).thenAnswer((invocation) async {
      final input = invocation.positionalArguments.single as RoleInput;
      final role = AgentRole.fromJson(<String, Object?>{
        'id': 'role-new',
        ...input.toJson(),
      });
      roles.add(role);
      return role;
    });
    when(() => agents.bindRole(any(), any())).thenAnswer((invocation) async {
      binding = DeviceRoleBinding(
        defaultRoleId: binding.defaultRoleId,
        roleId: invocation.positionalArguments[1] as String,
      );
    });
    when(() => agents.restoreDefaultRole(any())).thenAnswer((_) async {
      binding = DeviceRoleBinding(defaultRoleId: binding.defaultRoleId);
    });
    when(() => agents.deleteRole(any())).thenAnswer((invocation) async {
      final id = invocation.positionalArguments.single as String;
      roles.removeWhere((role) => role.id == id);
    });
    when(() => agents.updateRole(any(), any())).thenAnswer((invocation) async {
      final id = invocation.positionalArguments[0] as String;
      final input = invocation.positionalArguments[1] as RoleInput;
      return AgentRole.fromJson(<String, Object?>{'id': id, ...input.toJson()});
    });

    when(
      () => resources.listKnowledgeIndexes(),
    ).thenAnswer((_) async => List<KnowledgeIndex>.of(knowledgeIndexes));
    when(
      () => resources.listKnowledgeFiles(),
    ).thenAnswer((_) async => <KnowledgeDocument>[]);
    when(
      () => resources.listKnowledgeDocuments(any()),
    ).thenAnswer((_) async => <KnowledgeDocument>[]);
    when(
      () => resources.createKnowledgeIndex(
        name: any(named: 'name'),
        description: any(named: 'description'),
      ),
    ).thenAnswer((invocation) async {
      const id = 'knowledge-new';
      knowledgeIndexes.add(
        KnowledgeIndex(
          id: id,
          name: invocation.namedArguments[#name]! as String,
          description: invocation.namedArguments[#description]! as String,
          documentIds: const <String>[],
        ),
      );
      return id;
    });
    when(
      () => resources.listMcpTools(),
    ).thenAnswer((_) async => <McpToolSummary>[]);
    when(
      () => resources.listPlugins(),
    ).thenAnswer((_) async => <DevicePluginSummary>[]);
  }

  final devices = MockDeviceRepository();
  final groupTalk = MockGroupTalkRepository();
  final agents = MockAgentRepository();
  final resources = MockAiResourceRepository();
  final VoicePreviewPlayer? previewPlayer;
  final voices = <AgentVoice>[];
  final knowledgeIndexes = <KnowledgeIndex>[];
  AgentRole defaultRole = _role('default-role', '系统默认');
  final roles = <AgentRole>[_role('role-existing', '学习伙伴')];
  DeviceRoleBinding binding = const DeviceRoleBinding(
    defaultRoleId: 'default-role',
  );

  Widget app() {
    return ProviderScope(
      overrides: <Override>[
        appConfigProvider.overrideWithValue(
          AppConfig(
            apiBaseUri: Uri.parse('https://example.com'),
            httpLogEnabled: false,
          ),
        ),
        sessionStoreProvider.overrideWithValue(
          InMemorySessionStore(
            credentials: const SessionCredentials(
              token: 'jwt',
              userId: 'user-1',
            ),
          ),
        ),
        deviceRepositoryProvider.overrideWithValue(devices),
        groupTalkRepositoryProvider.overrideWithValue(groupTalk),
        agentRepositoryProvider.overrideWithValue(agents),
        aiResourceRepositoryProvider.overrideWithValue(resources),
        ...(previewPlayer == null
            ? const <Override>[]
            : <Override>[
                voicePreviewPlayerFactoryProvider.overrideWithValue(
                  () => previewPlayer!,
                ),
              ]),
      ],
      child: const ThingConnectApp(),
    );
  }
}

AgentRole _role(
  String id,
  String name, {
  String? voiceId,
  String? knowledgeIndexId,
  List<String> mcpToolIds = const <String>[],
  List<String> devicePluginIds = const <String>[],
}) {
  return AgentRole.fromJson(<String, Object?>{
    'id': id,
    'name': name,
    'avatar': '',
    'agent_config': <String, Object?>{
      'prompt': '友好地回答问题',
      'welcome_text': '你好',
      'ali_memory': <String, Object?>{'enable': false},
      'ali_rag': knowledgeIndexId == null
          ? null
          : <String, Object?>{'index_id': knowledgeIndexId},
      'mcp_tools': mcpToolIds,
      'device_plugins': devicePluginIds,
    },
    'service_config': <String, Object?>{
      'name': name,
      'type': 'custom-compose',
      'config': <String, Object?>{
        'llm': <String, Object?>{
          'provider': 'ali-llm',
          'provider_params': <String, Object?>{'model': 'qwen3.5-flash'},
        },
        'tts': <String, Object?>{
          'provider': 'ali-tts',
          'provider_params': <String, Object?>{
            'voice': ?voiceId,
            'rate': 1.0,
            'pitch': 1.0,
          },
        },
      },
    },
    'user_params': <String, Object?>{'description': '测试角色'},
  });
}

RoleInput _roleInput(String name) => _role('fallback-id', name).toInput();

class _WidgetVoicePreviewPlayer implements VoicePreviewPlayer {
  final calls = <String>[];
  Completer<void>? _playing;

  @override
  Future<void> play(Uri sampleUri) {
    calls.add('play:$sampleUri');
    _playing = Completer<void>();
    return _playing!.future;
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
    _playing?.complete();
    _playing = null;
  }

  @override
  Future<void> dispose() async {
    calls.add('dispose');
    _playing?.complete();
    _playing = null;
  }
}

void _configureDisplay(
  WidgetTester tester,
  Size size, {
  double textScaleFactor = 1,
}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = textScaleFactor;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}
