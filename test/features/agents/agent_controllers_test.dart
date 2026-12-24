import 'dart:async';
import 'dart:collection';

import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/core/network/service_kind.dart';
import 'package:thingconnect/features/agents/agent_controllers.dart';
import 'package:thingconnect/features/agents/agent_models.dart';
import 'package:thingconnect/features/agents/agent_repository.dart';
import 'package:thingconnect/features/agents/voice_preview_player.dart';

void main() {
  group('AgentWorkspaceController', () {
    test(
      'loads the main trunk concurrently and drops stale responses',
      () async {
        final firstBinding = Completer<DeviceRoleBinding>();
        final firstDefault = Completer<AgentRole>();
        final firstRoles = Completer<List<AgentRole>>();
        final repository = _FakeAgentRepository()
          ..bindingResponses.add(firstBinding.future)
          ..bindingResponses.add(
            Future<DeviceRoleBinding>.value(
              const DeviceRoleBinding(
                defaultRoleId: 'default',
                roleId: 'new-role',
              ),
            ),
          )
          ..defaultResponses.add(firstDefault.future)
          ..defaultResponses.add(Future<AgentRole>.value(_role('default')))
          ..roleResponses.add(firstRoles.future)
          ..roleResponses.add(
            Future<List<AgentRole>>.value(<AgentRole>[_role('new-role')]),
          );

        final controller = AgentWorkspaceController(
          deviceId: 'device-1',
          repository: repository,
        );
        await Future<void>.delayed(Duration.zero);

        expect(repository.getBindingCalls, 1);
        expect(repository.getDefaultCalls, 1);
        expect(repository.listRolesCalls, 1);

        expect(await controller.refresh(), isTrue);
        expect(controller.state.binding?.roleId, 'new-role');
        expect(controller.state.roles?.single.id, 'new-role');

        firstBinding.complete(
          const DeviceRoleBinding(defaultRoleId: 'default', roleId: 'old-role'),
        );
        firstDefault.complete(_role('default'));
        firstRoles.complete(<AgentRole>[_role('old-role')]);
        await _flush();

        expect(controller.state.binding?.roleId, 'new-role');
        expect(controller.state.roles?.single.id, 'new-role');
        controller.dispose();
      },
    );

    test('filters roles by name or description', () async {
      final repository = _FakeAgentRepository()
        ..roles = <AgentRole>[
          _role('one', name: '学习助手', description: '数学辅导'),
          _role('two', name: '天气', description: '生活服务'),
        ];
      final controller = AgentWorkspaceController(
        deviceId: 'device-1',
        repository: repository,
      );
      await _flush();

      controller.setSearchQuery('数学');
      expect(controller.state.filteredRoles.single.id, 'one');
      controller.setSearchQuery('天气');
      expect(controller.state.filteredRoles.single.id, 'two');
      controller.dispose();
    });

    test('prevents a duplicate mutation', () async {
      final bindCompleter = Completer<void>();
      final repository = _FakeAgentRepository();
      repository.bindOperation = (_, roleId) async {
        await bindCompleter.future;
        _repositoryBinding(repository, roleId);
      };
      final controller = AgentWorkspaceController(
        deviceId: 'device-1',
        repository: repository,
      );
      await _flush();

      final first = controller.bindRole('role-1');
      expect(await controller.bindRole('role-1'), isFalse);
      expect(repository.bindCalls, 1);

      bindCompleter.complete();
      expect(await first, isTrue);
      expect(controller.state.binding?.roleId, 'role-1');
      controller.dispose();
    });

    test(
      'delete re-reads binding, restores default, and re-reads again',
      () async {
        final repository = _FakeAgentRepository()
          ..roles = <AgentRole>[_role('role-1')]
          ..bindingResponses.add(
            Future<DeviceRoleBinding>.value(
              const DeviceRoleBinding(
                defaultRoleId: 'default',
                roleId: 'role-1',
              ),
            ),
          )
          ..bindingResponses.add(
            Future<DeviceRoleBinding>.value(
              const DeviceRoleBinding(
                defaultRoleId: 'default',
                roleId: 'role-1',
              ),
            ),
          )
          ..bindingResponses.add(
            Future<DeviceRoleBinding>.value(
              const DeviceRoleBinding(defaultRoleId: 'default'),
            ),
          );
        final controller = AgentWorkspaceController(
          deviceId: 'device-1',
          repository: repository,
        );
        await _flush();

        expect(await controller.deleteRole('role-1'), isTrue);
        expect(repository.deleteCalls, 1);
        expect(repository.restoreCalls, 1);
        expect(repository.getBindingCalls, 3);
        expect(controller.state.binding?.roleId, isNull);
        controller.dispose();
      },
    );

    test(
      'does not claim default when the server still returns deleted role',
      () async {
        final repository = _FakeAgentRepository()
          ..roles = <AgentRole>[_role('role-1')]
          ..bindingResponses.addAll(<Future<DeviceRoleBinding>>[
            Future<DeviceRoleBinding>.value(
              const DeviceRoleBinding(
                defaultRoleId: 'default',
                roleId: 'role-1',
              ),
            ),
            Future<DeviceRoleBinding>.value(
              const DeviceRoleBinding(
                defaultRoleId: 'default',
                roleId: 'role-1',
              ),
            ),
            Future<DeviceRoleBinding>.value(
              const DeviceRoleBinding(
                defaultRoleId: 'default',
                roleId: 'role-1',
              ),
            ),
          ]);
        final controller = AgentWorkspaceController(
          deviceId: 'device-1',
          repository: repository,
        );
        await _flush();

        expect(await controller.deleteRole('role-1'), isFalse);
        expect(controller.state.binding?.roleId, 'role-1');
        expect(controller.state.actionError, contains('仍返回原绑定'));
        controller.dispose();
      },
    );
  });

  group('AgentDraft', () {
    test('preserves unknown config while editing known fields', () {
      final role = AgentRole.fromJson(<String, Object?>{
        'id': 'role-1',
        'name': '原角色',
        'agent_config': <String, Object?>{
          'prompt': '旧设定',
          'future_agent_field': <String, Object?>{'kept': true},
          'ali_rag': <String, Object?>{'index_id': 'old-index'},
        },
        'service_config': <String, Object?>{
          'future_service_field': 7,
          'config': <String, Object?>{
            'llm': <String, Object?>{
              'provider_params': <String, Object?>{
                'model': 'qwen3.5-flash',
                'future_llm_field': 'kept',
              },
            },
            'tts': <String, Object?>{
              'provider_params': <String, Object?>{'rate': 1, 'pitch': 1},
            },
          },
        },
        'user_params': <String, Object?>{
          'description': '旧描述',
          'future_user_field': true,
        },
      });
      final draft = AgentDraft.fromRole(role).copyWith(
        name: '新角色',
        prompt: '新设定',
        knowledgeIndexId: null,
        rate: 1.2,
        pitch: 0.8,
        model: 'qwen3.7-plus',
      );

      final json = draft.toRoleInput().toJson();
      final agent = Map<String, Object?>.from(json['agent_config']! as Map);
      final service = Map<String, Object?>.from(json['service_config']! as Map);
      final user = Map<String, Object?>.from(json['user_params']! as Map);
      final config = Map<String, Object?>.from(service['config']! as Map);
      final llm = Map<String, Object?>.from(config['llm']! as Map);
      final llmParams = Map<String, Object?>.from(
        llm['provider_params']! as Map,
      );

      expect(agent['future_agent_field'], <String, Object?>{'kept': true});
      expect(agent['ali_rag'], isNull);
      expect(service['future_service_field'], 7);
      expect(llmParams['future_llm_field'], 'kept');
      expect(user['future_user_field'], isTrue);
      expect(json['name'], '新角色');
    });

    test('validates required, speech step, and model fields', () {
      final draft = AgentDraft.newRole().copyWith(
        name: '',
        prompt: '',
        rate: 0.55,
        pitch: 2.1,
        model: 'unsupported',
      );

      expect(
        draft.validate().keys,
        containsAll(<String>['name', 'prompt', 'rate', 'pitch', 'model']),
      );
    });
  });

  group('AgentEditorController', () {
    test('keeps voice catalog errors independent from role loading', () async {
      final repository = _FakeAgentRepository()
        ..roles = <AgentRole>[_role('role-1')]
        ..voicesError = StateError('voice catalog unavailable');
      final controller = AgentEditorController(
        key: const AgentEditorKey(deviceId: 'device-1', roleId: 'role-1'),
        repository: repository,
        previewPlayer: _FakeVoicePreviewPlayer(),
        onSaved: () async {},
      );
      await _flush();

      expect(controller.state.role?.id, 'role-1');
      expect(controller.state.loadError, isNull);
      expect(controller.state.voicesError, isNotNull);
      expect(controller.state.voices, isNull);
      controller.dispose();
    });

    test('keeps a dirty draft when save fails', () async {
      final repository = _FakeAgentRepository()
        ..createError = AppFailure.business(
          code: 50200,
          message: 'upstream timeout',
          serviceKind: ServiceKind.ai,
        );
      final player = _FakeVoicePreviewPlayer();
      final controller = AgentEditorController(
        key: const AgentEditorKey(deviceId: 'device-1'),
        repository: repository,
        previewPlayer: player,
        onSaved: () async {},
      );
      final draft = AgentDraft.newRole().copyWith(
        name: '新角色',
        prompt: '保持这份设定',
      );
      controller.updateDraft(draft);

      expect(await controller.save(), isNull);
      expect(controller.state.draft, same(draft));
      expect(controller.isDirty, isTrue);
      expect(controller.state.actionError, contains('AI 服务'));
      controller.dispose();
    });

    test('latches create quota failure and preserves the draft', () async {
      final repository = _FakeAgentRepository()
        ..createError = AppFailure.business(
          code: 42900,
          message: 'quota reached',
          serviceKind: ServiceKind.ai,
        );
      final controller = AgentEditorController(
        key: const AgentEditorKey(deviceId: 'device-1'),
        repository: repository,
        previewPlayer: _FakeVoicePreviewPlayer(),
        onSaved: () async {},
      );
      final draft = AgentDraft.newRole().copyWith(name: '额度草稿', prompt: '仍需保留');
      controller.updateDraft(draft);

      expect(await controller.save(), isNull);
      expect(controller.state.actionBusinessCode, 42900);
      expect(controller.state.createQuotaReached, isTrue);
      expect(controller.state.draft, same(draft));
      expect(await controller.save(), isNull);
      expect(repository.createCalls, 1);
      controller.dispose();
    });

    test('preserves stale detail code for recoverable navigation', () async {
      final repository = _FakeAgentRepository()
        ..getRoleError = AppFailure.business(
          code: 40400,
          message: 'gone',
          serviceKind: ServiceKind.ai,
        );
      final controller = AgentEditorController(
        key: const AgentEditorKey(deviceId: 'device-1', roleId: 'deleted-role'),
        repository: repository,
        previewPlayer: _FakeVoicePreviewPlayer(),
        onSaved: () async {},
      );
      await _flush();

      expect(controller.state.loadBusinessCode, 40400);
      expect(controller.state.loadError, contains('已不存在'));
      controller.dispose();
    });

    test('refreshes the workspace callback after save', () async {
      var refreshCalls = 0;
      final repository = _FakeAgentRepository();
      final controller = AgentEditorController(
        key: const AgentEditorKey(deviceId: 'device-1'),
        repository: repository,
        previewPlayer: _FakeVoicePreviewPlayer(),
        onSaved: () async => refreshCalls++,
      );
      controller.updateDraft(
        AgentDraft.newRole().copyWith(name: '新角色', prompt: '角色设定'),
      );

      final saved = await controller.save();
      expect(saved?.id, 'created-role');
      expect(refreshCalls, 1);
      expect(controller.state.savedRoleId, 'created-role');
      expect(controller.isDirty, isFalse);
      controller.dispose();
    });

    test('keeps save locked until the workspace refresh finishes', () async {
      final refresh = Completer<void>();
      final repository = _FakeAgentRepository();
      final controller = AgentEditorController(
        key: const AgentEditorKey(deviceId: 'device-1'),
        repository: repository,
        previewPlayer: _FakeVoicePreviewPlayer(),
        onSaved: () => refresh.future,
      );
      controller.updateDraft(
        AgentDraft.newRole().copyWith(name: '新角色', prompt: '角色设定'),
      );

      final firstSave = controller.save();
      await _flush();

      expect(controller.state.isSaving, isTrue);
      expect(await controller.save(), isNull);
      expect(repository.createCalls, 1);

      refresh.complete();
      expect((await firstSave)?.id, 'created-role');
      expect(controller.state.isSaving, isFalse);
      controller.dispose();
    });

    test('stops old preview on switch and disposes the page player', () async {
      final player = _FakeVoicePreviewPlayer();
      final controller = AgentEditorController(
        key: const AgentEditorKey(deviceId: 'device-1'),
        repository: _FakeAgentRepository(),
        previewPlayer: player,
        onSaved: () async {},
      );
      final first = controller.previewVoice(
        _voice('voice-1', 'https://example.com/one.mp3'),
      );
      await _flush();
      expect(controller.state.previewVoiceId, 'voice-1');

      final second = controller.previewVoice(
        _voice('voice-2', 'https://example.com/two.mp3'),
      );
      await _flush();
      expect(await first, isTrue);
      expect(controller.state.previewVoiceId, 'voice-2');

      await controller.stopVoicePreview();
      expect(await second, isTrue);
      expect(controller.state.isPreviewing, isFalse);
      controller.dispose();
      await _flush();

      expect(player.calls, <String>[
        'stop',
        'play:https://example.com/one.mp3',
        'stop',
        'play:https://example.com/two.mp3',
        'stop',
        'dispose',
      ]);
    });

    test('a delayed old stop cannot clear a newer preview', () async {
      final player = _DelayedStopVoicePreviewPlayer();
      final controller = AgentEditorController(
        key: const AgentEditorKey(deviceId: 'device-1'),
        repository: _FakeAgentRepository(),
        previewPlayer: player,
        onSaved: () async {},
      );
      final firstPreview = controller.previewVoice(
        _voice('voice-1', 'https://example.com/one.mp3'),
      );
      await _flush();
      expect(controller.state.previewVoiceId, 'voice-1');

      player.delayStops = true;
      final oldStop = controller.stopVoicePreview();
      await _flush();
      final secondPreview = controller.previewVoice(
        _voice('voice-2', 'https://example.com/two.mp3'),
      );
      await _flush();
      expect(player.pendingStops, hasLength(2));

      player.completeStop(1);
      await _flush();
      expect(controller.state.previewVoiceId, 'voice-2');
      expect(controller.state.isPreviewing, isTrue);

      player.completeStop(0);
      await oldStop;
      expect(controller.state.previewVoiceId, 'voice-2');
      expect(controller.state.isPreviewing, isTrue);

      player.delayStops = false;
      await controller.stopVoicePreview();
      expect(await firstPreview, isTrue);
      expect(await secondPreview, isTrue);
      expect(controller.state.isPreviewing, isFalse);
      controller.dispose();
    });
  });
}

void _repositoryBinding(_FakeAgentRepository repository, String roleId) {
  repository.binding = DeviceRoleBinding(
    defaultRoleId: repository.defaultRole.id,
    roleId: roleId,
  );
}

AgentRole _role(String id, {String? name, String description = ''}) {
  return AgentRole.fromJson(<String, Object?>{
    'id': id,
    'name': name ?? id,
    'agent_config': <String, Object?>{'prompt': '角色设定'},
    'service_config': <String, Object?>{},
    'user_params': <String, Object?>{'description': description},
  });
}

AgentVoice _voice(String id, String sampleUrl) {
  return AgentVoice.fromJson(<String, Object?>{
    'id': id,
    'name': id,
    'languages': <String>['zh'],
    'sample_url': sampleUrl,
  });
}

class _FakeAgentRepository implements AgentRepository {
  AgentRole defaultRole = _role('default');
  List<AgentRole> roles = <AgentRole>[];
  DeviceRoleBinding binding = const DeviceRoleBinding(defaultRoleId: 'default');
  final Queue<Future<DeviceRoleBinding>> bindingResponses = Queue();
  final Queue<Future<AgentRole>> defaultResponses = Queue();
  final Queue<Future<List<AgentRole>>> roleResponses = Queue();
  final Queue<Future<List<AgentVoice>>> voiceResponses = Queue();
  Future<void> Function(String deviceId, String roleId)? bindOperation;
  Object? createError;
  Object? getRoleError;
  Object? voicesError;
  var getBindingCalls = 0;
  var getDefaultCalls = 0;
  var listRolesCalls = 0;
  var bindCalls = 0;
  var restoreCalls = 0;
  var deleteCalls = 0;
  var createCalls = 0;

  @override
  Future<void> bindRole(String deviceId, String roleId) async {
    bindCalls++;
    final operation = bindOperation;
    if (operation != null) {
      await operation(deviceId, roleId);
    } else {
      _repositoryBinding(this, roleId);
    }
  }

  @override
  Future<AgentRole> createRole(RoleInput input) async {
    createCalls++;
    final error = createError;
    if (error != null) {
      throw error;
    }
    final role = AgentRole(
      id: 'created-role',
      name: input.name,
      avatar: input.avatar,
      agentConfig: input.agentConfig,
      serviceConfig: input.serviceConfig,
      userParams: input.userParams,
    );
    roles = <AgentRole>[...roles, role];
    return role;
  }

  @override
  Future<void> deleteRole(String id) async {
    deleteCalls++;
    roles = roles.where((role) => role.id != id).toList(growable: false);
  }

  @override
  Future<DeviceRoleBinding> getBinding(String deviceId) {
    getBindingCalls++;
    return bindingResponses.isEmpty
        ? Future<DeviceRoleBinding>.value(binding)
        : bindingResponses.removeFirst();
  }

  @override
  Future<AgentRole> getDefaultRole() {
    getDefaultCalls++;
    return defaultResponses.isEmpty
        ? Future<AgentRole>.value(defaultRole)
        : defaultResponses.removeFirst();
  }

  @override
  Future<AgentRole> getRole(String id) async {
    final error = getRoleError;
    if (error != null) {
      throw error;
    }
    return roles.firstWhere((role) => role.id == id);
  }

  @override
  Future<List<AgentRole>> listRoles() {
    listRolesCalls++;
    return roleResponses.isEmpty
        ? Future<List<AgentRole>>.value(roles)
        : roleResponses.removeFirst();
  }

  @override
  Future<List<AgentVoice>> listVoices({String? language}) {
    final error = voicesError;
    if (error != null) {
      return Future<List<AgentVoice>>.error(error);
    }
    return voiceResponses.isEmpty
        ? Future<List<AgentVoice>>.value(const <AgentVoice>[])
        : voiceResponses.removeFirst();
  }

  @override
  Future<void> restoreDefaultRole(String deviceId) async {
    restoreCalls++;
    binding = DeviceRoleBinding(defaultRoleId: defaultRole.id);
  }

  @override
  Future<AgentRole> updateRole(String id, RoleInput input) async {
    final role = AgentRole(
      id: id,
      name: input.name,
      avatar: input.avatar,
      agentConfig: input.agentConfig,
      serviceConfig: input.serviceConfig,
      userParams: input.userParams,
    );
    roles = <AgentRole>[
      for (final item in roles)
        if (item.id == id) role else item,
    ];
    return role;
  }
}

class _FakeVoicePreviewPlayer implements VoicePreviewPlayer {
  final calls = <String>[];
  Completer<void>? _playing;

  @override
  Future<void> dispose() async {
    calls.add('dispose');
    _playing?.complete();
    _playing = null;
  }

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
}

class _DelayedStopVoicePreviewPlayer implements VoicePreviewPlayer {
  final pendingStops = <Completer<void>>[];
  Completer<void>? _playing;
  bool delayStops = false;

  void completeStop(int index) {
    pendingStops[index].complete();
  }

  @override
  Future<void> play(Uri sampleUri) {
    _playing = Completer<void>();
    return _playing!.future;
  }

  @override
  Future<void> stop() {
    _playing?.complete();
    _playing = null;
    if (!delayStops) {
      return Future<void>.value();
    }
    final stop = Completer<void>();
    pendingStops.add(stop);
    return stop.future;
  }

  @override
  Future<void> dispose() async {
    _playing?.complete();
    _playing = null;
    for (final stop in pendingStops) {
      if (!stop.isCompleted) {
        stop.complete();
      }
    }
  }
}

Future<void> _flush() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}
