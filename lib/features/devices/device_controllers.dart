import 'dart:async';
import 'dart:collection';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/features/agents/agent_models.dart';
import 'package:thingconnect/features/agents/agent_repository.dart';
import 'package:thingconnect/features/devices/device_models.dart';
import 'package:thingconnect/features/devices/device_repository.dart';
import 'package:thingconnect/features/devices/device_services.dart';
import 'package:thingconnect/features/group_talk/group_talk_models.dart';
import 'package:thingconnect/features/group_talk/group_talk_repository.dart';

const _notProvided = Object();

class DeviceListState {
  const DeviceListState({
    this.devices,
    this.recognition = const {},
    this.quota,
    this.isLoading = false,
    this.isRefreshing = false,
    this.isCheckingQuota = false,
    this.mutatingDeviceId,
    this.errorMessage,
    this.refreshErrorMessage,
    this.actionErrorMessage,
    this.agentRoleSummaries = const <String, AgentRoleCardSummary>{},
    this.groupTalkSummaries = const <String, GroupTalkCardSummary>{},
  });

  final Map<String, bool> recognition;
  final List<DeviceSummary>? devices;
  final DeviceQuota? quota;
  final bool isLoading;
  final bool isRefreshing;
  final bool isCheckingQuota;
  final String? mutatingDeviceId;
  final String? errorMessage;
  final String? refreshErrorMessage;
  final String? actionErrorMessage;
  final Map<String, AgentRoleCardSummary> agentRoleSummaries;
  final Map<String, GroupTalkCardSummary> groupTalkSummaries;

  bool get hasLoaded => devices != null;

  DeviceListState copyWith({
    Map<String, bool>? recognition,
    Object? devices = _notProvided,
    Object? quota = _notProvided,
    bool? isLoading,
    bool? isRefreshing,
    bool? isCheckingQuota,
    Object? mutatingDeviceId = _notProvided,
    Object? errorMessage = _notProvided,
    Object? refreshErrorMessage = _notProvided,
    Object? actionErrorMessage = _notProvided,
    Map<String, AgentRoleCardSummary>? agentRoleSummaries,
    Map<String, GroupTalkCardSummary>? groupTalkSummaries,
  }) {
    return DeviceListState(
      recognition: recognition ?? this.recognition,
      devices: identical(devices, _notProvided)
          ? this.devices
          : devices as List<DeviceSummary>?,
      quota: identical(quota, _notProvided)
          ? this.quota
          : quota as DeviceQuota?,
      isLoading: isLoading ?? this.isLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      isCheckingQuota: isCheckingQuota ?? this.isCheckingQuota,
      mutatingDeviceId: identical(mutatingDeviceId, _notProvided)
          ? this.mutatingDeviceId
          : mutatingDeviceId as String?,
      errorMessage: identical(errorMessage, _notProvided)
          ? this.errorMessage
          : errorMessage as String?,
      refreshErrorMessage: identical(refreshErrorMessage, _notProvided)
          ? this.refreshErrorMessage
          : refreshErrorMessage as String?,
      actionErrorMessage: identical(actionErrorMessage, _notProvided)
          ? this.actionErrorMessage
          : actionErrorMessage as String?,
      agentRoleSummaries: agentRoleSummaries ?? this.agentRoleSummaries,
      groupTalkSummaries: groupTalkSummaries ?? this.groupTalkSummaries,
    );
  }
}

class DeviceListController extends StateNotifier<DeviceListState> {
  DeviceListController(
    this._repository, [
    this._groupTalkRepository,
    this._agentRepository,
    this._services,
  ]) : super(const DeviceListState()) {
    unawaited(load());
  }

  final DeviceRepository _repository;
  final GroupTalkRepository? _groupTalkRepository;
  final AgentRepository? _agentRepository;
  final DeviceServices? _services;
  final Map<String, int> _summaryRequestIds = <String, int>{};
  final Map<String, int> _agentSummaryRequestIds = <String, int>{};
  final Queue<Completer<void>> _summarySlotWaiters = Queue<Completer<void>>();
  var _summaryGeneration = 0;
  var _activeSummaryRequests = 0;

  String? get actionErrorMessage => state.actionErrorMessage;

  bool _ownedFailed = false;
  bool _sharedFailed = false;
  final _departures = <String>{};

  Future<bool> retryFailed() => load(retryOnly: true);

  Future<void> afterLeavingShare(String id) async {
    // A guest can leave as soon as their card appears, even if the other
    // request is still running. Its delayed result must not restore the card.
    _departures.add(id);
    state = state.copyWith(
      devices: state.devices?.where((d) => d.shareId != id).toList(),
    );
    await load();
  }

  Future<bool> load({bool retryOnly = false}) async {
    if (state.isLoading || state.isRefreshing) {
      return false;
    }
    final hasPreviousData = state.hasLoaded;
    final service = _services;
    final full = !retryOnly || (!_ownedFailed && !_sharedFailed);
    final readOwned = full || _ownedFailed;
    final readShared = service != null && (full || _sharedFailed);
    final previous = state.devices ?? const <DeviceSummary>[];
    var owned = readOwned && service != null
        ? <DeviceSummary>[]
        : previous.where((d) => !d.shared).toList();
    // Never treat an earlier sharing grant as permission during a new read.
    var shared = readShared || service == null
        ? <DeviceSummary>[]
        : previous.where((d) => d.shared).toList();
    List<DeviceSummary> combine() {
      final ids = <String>{};
      return [
        for (final device in [...owned, ...shared])
          if (!_departures.contains(device.shareId) && ids.add(device.deviceId))
            device,
      ];
    }

    state = state.copyWith(
      devices: hasPreviousData ? combine() : null,
      isLoading: !hasPreviousData,
      isRefreshing: hasPreviousData,
      errorMessage: null,
      refreshErrorMessage: null,
    );
    String? ownedError, sharedError;
    void showAvailable() {
      if (!mounted) return;
      final devices = combine();
      if (devices.isNotEmpty || state.hasLoaded) {
        state = state.copyWith(devices: devices);
      }
    }

    Future<void> readBindings() async {
      try {
        owned = await _repository.getDevices();
      } catch (_) {
        if (service == null) rethrow;
        ownedError = '自有设备加载失败，请重试';
      }
      showAvailable();
    }

    Future<void> readGrants(DeviceServices api) async {
      try {
        shared = await api.shared(
          onInvalid: () => sharedError = '部分分享设备信息不完整，请重试',
        );
      } catch (_) {
        sharedError = '分享设备加载失败，请重试';
      }
      showAvailable();
    }

    try {
      await Future.wait([
        if (readOwned) readBindings(),
        if (readShared) readGrants(service),
      ]);
      if (!mounted) return false;
      _ownedFailed = ownedError != null;
      _sharedFailed = sharedError != null;
      final devices = combine();
      final warning = [ownedError, sharedError].nonNulls.join('；');
      final generation = ++_summaryGeneration;
      state = state.copyWith(
        devices: devices,
        recognition: const {},
        refreshErrorMessage: warning.isEmpty ? null : warning,
        isLoading: false,
        isRefreshing: false,
        agentRoleSummaries: <String, AgentRoleCardSummary>{
          for (final device in devices)
            device.deviceId: const AgentRoleCardSummary.loading(),
        },
        groupTalkSummaries: <String, GroupTalkCardSummary>{
          for (final device in devices)
            device.deviceId: const GroupTalkCardSummary.loading(),
        },
      );
      await Future.wait<void>(<Future<void>>[
        _loadAgentRoleSummaries(
          devices.where((d) => !d.shared).toList(),
          generation,
        ),
        _loadDashboard(devices, generation),
        _loadGroupTalkSummaries(devices, generation),
      ]);
      return mounted && generation == _summaryGeneration && warning.isEmpty;
    } on Object catch (error) {
      if (!mounted) {
        return false;
      }
      final message = DeviceErrorMessages.from(error);
      state = state.copyWith(
        isLoading: false,
        isRefreshing: false,
        errorMessage: hasPreviousData ? null : message,
        refreshErrorMessage: hasPreviousData ? message : null,
      );
      return false;
    }
  }

  Future<void> _loadDashboard(
    List<DeviceSummary> devices,
    int generation,
  ) async {
    final service = _services;
    if (service == null) return;
    var next = 0;
    Future<void> worker() async {
      while (mounted &&
          generation == _summaryGeneration &&
          next < devices.length) {
        final device = devices[next++];
        final id = device.deviceId;
        if (device.shared) {
          try {
            final value = await service.read(
              '/v1/ai/device/${segment(id)}/role/summary',
            );
            if (!mounted || generation != _summaryGeneration) return;
            final name = value['role_name'] as String?;
            state = state.copyWith(
              agentRoleSummaries: {
                ...state.agentRoleSummaries,
                id: AgentRoleCardSummary.loaded(
                  roleName: name ?? '',
                  isDefault: false,
                ),
              },
            );
          } catch (_) {
            if (!mounted || generation != _summaryGeneration) return;
            state = state.copyWith(
              agentRoleSummaries: {
                ...state.agentRoleSummaries,
                id: const AgentRoleCardSummary.failed(),
              },
            );
          }
        }
        try {
          final config = await service.read(recognitionPath(id));
          if (!mounted || generation != _summaryGeneration) return;
          state = state.copyWith(
            recognition: {
              ...state.recognition,
              id: object(config['policy'])['enabled'] == true,
            },
          );
        } catch (_) {
          continue;
        }
      }
    }

    await Future.wait(List.generate(3, (_) => worker()));
  }

  Future<void> _loadAgentRoleSummaries(
    List<DeviceSummary> devices,
    int generation,
  ) async {
    final repository = _agentRepository;
    if (repository == null || devices.isEmpty) {
      return;
    }
    try {
      final results = await Future.wait<Object>(<Future<Object>>[
        repository.getDefaultRole(),
        repository.listRoles(),
      ]);
      if (!mounted || generation != _summaryGeneration) {
        return;
      }
      final defaultRole = results[0] as AgentRole;
      final roles = <String, AgentRole>{
        defaultRole.id: defaultRole,
        for (final role in results[1] as List<AgentRole>) role.id: role,
      };
      await Future.wait<void>(
        devices.map(
          (device) => _loadAgentRoleSummary(
            device.deviceId,
            generation,
            roles,
            defaultRole,
          ),
        ),
      );
    } on Object {
      if (!mounted || generation != _summaryGeneration) {
        return;
      }
      state = state.copyWith(
        agentRoleSummaries: <String, AgentRoleCardSummary>{
          for (final device in devices)
            device.deviceId: const AgentRoleCardSummary.failed(),
        },
      );
    }
  }

  Future<void> _loadAgentRoleSummary(
    String deviceId,
    int generation,
    Map<String, AgentRole> roles,
    AgentRole defaultRole,
  ) async {
    final repository = _agentRepository;
    if (repository == null || !mounted || generation != _summaryGeneration) {
      return;
    }
    final requestId = (_agentSummaryRequestIds[deviceId] ?? 0) + 1;
    _agentSummaryRequestIds[deviceId] = requestId;
    try {
      final binding = await repository.getBinding(deviceId);
      if (!_canApplyAgentSummary(deviceId, generation, requestId)) {
        return;
      }
      final roleId = binding.roleId;
      final role = roleId == null ? defaultRole : roles[roleId];
      final summary = role == null
          ? const AgentRoleCardSummary.failed()
          : AgentRoleCardSummary.loaded(
              roleName: role.name,
              isDefault: roleId == null,
            );
      final summaries = Map<String, AgentRoleCardSummary>.of(
        state.agentRoleSummaries,
      )..[deviceId] = summary;
      state = state.copyWith(agentRoleSummaries: summaries);
    } on Object {
      if (!_canApplyAgentSummary(deviceId, generation, requestId)) {
        return;
      }
      final summaries = Map<String, AgentRoleCardSummary>.of(
        state.agentRoleSummaries,
      )..[deviceId] = const AgentRoleCardSummary.failed();
      state = state.copyWith(agentRoleSummaries: summaries);
    }
  }

  bool _canApplyAgentSummary(String deviceId, int generation, int requestId) {
    return mounted &&
        generation == _summaryGeneration &&
        _agentSummaryRequestIds[deviceId] == requestId &&
        (state.devices?.any((device) => device.deviceId == deviceId) ?? false);
  }

  Future<bool> refreshGroupTalkSummary(String deviceId) async {
    final repository = _groupTalkRepository;
    final devices = state.devices;
    if (repository == null ||
        devices == null ||
        !devices.any((device) => device.deviceId == deviceId)) {
      return false;
    }
    final summaries = Map<String, GroupTalkCardSummary>.of(
      state.groupTalkSummaries,
    )..[deviceId] = const GroupTalkCardSummary.loading();
    state = state.copyWith(groupTalkSummaries: summaries);
    return _loadGroupTalkSummary(deviceId, _summaryGeneration);
  }

  Future<void> _loadGroupTalkSummaries(
    List<DeviceSummary> devices,
    int generation,
  ) async {
    if (_groupTalkRepository == null || devices.isEmpty) {
      return;
    }
    var next = 0;
    Future<void> worker() async {
      while (next < devices.length) {
        if (!mounted || generation != _summaryGeneration) {
          return;
        }
        final index = next++;
        await _loadGroupTalkSummary(devices[index].deviceId, generation);
      }
    }

    final workerCount = devices.length < 4 ? devices.length : 4;
    await Future.wait<void>(
      List<Future<void>>.generate(workerCount, (_) => worker()),
    );
  }

  Future<bool> _loadGroupTalkSummary(String deviceId, int generation) async {
    final repository = _groupTalkRepository;
    if (repository == null || !mounted || generation != _summaryGeneration) {
      return false;
    }
    final requestId = (_summaryRequestIds[deviceId] ?? 0) + 1;
    _summaryRequestIds[deviceId] = requestId;
    await _acquireSummarySlot();
    try {
      if (!_canApplySummary(deviceId, generation, requestId)) {
        return false;
      }
      final snapshot = await repository.getSnapshot(deviceId);
      if (!_canApplySummary(deviceId, generation, requestId)) {
        return false;
      }
      final summaries = Map<String, GroupTalkCardSummary>.of(
        state.groupTalkSummaries,
      )..[deviceId] = GroupTalkCardSummary.loaded(snapshot);
      state = state.copyWith(groupTalkSummaries: summaries);
      return true;
    } on Object {
      if (!_canApplySummary(deviceId, generation, requestId)) {
        return false;
      }
      final summaries = Map<String, GroupTalkCardSummary>.of(
        state.groupTalkSummaries,
      )..[deviceId] = const GroupTalkCardSummary.failed();
      state = state.copyWith(groupTalkSummaries: summaries);
      return false;
    } finally {
      _releaseSummarySlot();
    }
  }

  Future<void> _acquireSummarySlot() async {
    if (_activeSummaryRequests < 4) {
      _activeSummaryRequests++;
      return;
    }
    final waiter = Completer<void>();
    _summarySlotWaiters.addLast(waiter);
    await waiter.future;
  }

  void _releaseSummarySlot() {
    if (_summarySlotWaiters.isNotEmpty) {
      _summarySlotWaiters.removeFirst().complete();
      return;
    }
    _activeSummaryRequests--;
  }

  bool _canApplySummary(String deviceId, int generation, int requestId) {
    return mounted &&
        generation == _summaryGeneration &&
        _summaryRequestIds[deviceId] == requestId &&
        (state.devices?.any((device) => device.deviceId == deviceId) ?? false);
  }

  Future<DeviceQuota?> checkQuota({bool silent = false}) async {
    if (state.isCheckingQuota) {
      return null;
    }
    state = state.copyWith(isCheckingQuota: true, actionErrorMessage: null);
    try {
      final quota = await _repository.getQuota();
      if (!mounted) {
        return null;
      }
      state = state.copyWith(quota: quota, isCheckingQuota: false);
      return quota;
    } on Object catch (error) {
      if (!mounted) {
        return null;
      }
      state = state.copyWith(
        isCheckingQuota: false,
        actionErrorMessage: silent ? null : DeviceErrorMessages.from(error),
      );
      return null;
    }
  }

  Future<bool> renameDevice(DeviceSummary device, String deviceName) async {
    if (state.mutatingDeviceId != null) {
      return false;
    }
    state = state.copyWith(
      mutatingDeviceId: device.deviceId,
      actionErrorMessage: null,
    );
    try {
      await _repository.renameDevice(
        deviceId: device.deviceId,
        deviceName: deviceName,
      );
      if (!mounted) {
        return false;
      }
      final updatedDevices = state.devices
          ?.map(
            (item) => item.deviceId == device.deviceId
                ? item.copyWith(deviceName: deviceName.trim())
                : item,
          )
          .toList(growable: false);
      state = state.copyWith(devices: updatedDevices, mutatingDeviceId: null);
      await load();
      return true;
    } on Object catch (error) {
      if (mounted) {
        state = state.copyWith(
          mutatingDeviceId: null,
          actionErrorMessage: DeviceErrorMessages.from(error),
        );
      }
      return false;
    }
  }

  Future<bool> resetDevice(DeviceSummary device) async {
    if (device.shared || state.mutatingDeviceId != null) {
      return false;
    }
    state = state.copyWith(
      mutatingDeviceId: device.deviceId,
      actionErrorMessage: null,
    );
    try {
      await _repository.resetDevice(device.deviceId);
      if (!mounted) {
        return false;
      }
      final remainingDevices = state.devices
          ?.where((item) => item.deviceId != device.deviceId)
          .toList(growable: false);
      state = state.copyWith(
        devices: remainingDevices,
        quota: null,
        mutatingDeviceId: null,
      );
      await refreshAfterMutation();
      return true;
    } on Object catch (error) {
      if (mounted) {
        state = state.copyWith(
          mutatingDeviceId: null,
          actionErrorMessage: DeviceErrorMessages.from(error),
        );
      }
      return false;
    }
  }

  Future<void> refreshAfterMutation() async {
    await Future.wait<Object?>(<Future<Object?>>[
      load(),
      checkQuota(silent: true),
    ]);
  }
}

enum DeviceBindMode { code, deviceId }

class BindDeviceState {
  const BindDeviceState({
    this.isSubmitting = false,
    this.mode = DeviceBindMode.code,
    this.result,
    this.errorMessage,
    this.errorCode,
  });

  final bool isSubmitting;
  final DeviceBindMode mode;
  final DeviceBindingResult? result;
  final String? errorMessage;
  final int? errorCode;

  bool get hasOutcome => result != null || errorMessage != null;
  bool get succeeded => result != null;
}

class BindDeviceController extends StateNotifier<BindDeviceState> {
  BindDeviceController(this._repository) : super(const BindDeviceState());

  final DeviceRepository _repository;

  void selectMode(DeviceBindMode mode) {
    if (state.isSubmitting || state.mode == mode) {
      return;
    }
    state = BindDeviceState(mode: mode);
  }

  void retry() {
    state = BindDeviceState(mode: state.mode);
  }

  Future<bool> bindWithCode(String code) {
    final normalized = code.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(normalized)) {
      state = const BindDeviceState(errorMessage: '请输入 6 位数字验证码');
      return Future<bool>.value(false);
    }
    return _submit(
      DeviceBindMode.code,
      () => _repository.bindWithCode(normalized),
    );
  }

  Future<bool> bindById(String deviceId) {
    final normalized = deviceId.trim().toUpperCase();
    if (!RegExp(r'^[A-Z0-9_-]{4,64}$').hasMatch(normalized)) {
      state = const BindDeviceState(
        mode: DeviceBindMode.deviceId,
        errorMessage: '请输入正确的设备 ID',
      );
      return Future<bool>.value(false);
    }
    return _submit(
      DeviceBindMode.deviceId,
      () => _repository.bindById(normalized),
    );
  }

  Future<bool> _submit(
    DeviceBindMode mode,
    Future<DeviceBindingResult> Function() operation,
  ) async {
    if (state.isSubmitting) {
      return false;
    }
    state = BindDeviceState(isSubmitting: true, mode: mode);
    try {
      final result = await operation();
      if (!mounted) {
        return false;
      }
      state = BindDeviceState(mode: mode, result: result);
      return true;
    } on Object catch (error) {
      if (mounted) {
        state = BindDeviceState(
          mode: mode,
          errorMessage: DeviceErrorMessages.from(error),
          errorCode: error is AppFailure ? error.businessCode : null,
        );
      }
      return false;
    }
  }
}

final deviceListControllerProvider =
    StateNotifierProvider.autoDispose<DeviceListController, DeviceListState>((
      ref,
    ) {
      return DeviceListController(
        ref.watch(deviceRepositoryProvider),
        ref.watch(groupTalkRepositoryProvider),
        ref.watch(agentRepositoryProvider),
        ref.watch(deviceRepositoryProvider).services,
      );
    });

final bindDeviceControllerProvider =
    StateNotifierProvider.autoDispose<BindDeviceController, BindDeviceState>((
      ref,
    ) {
      return BindDeviceController(ref.watch(deviceRepositoryProvider));
    });
