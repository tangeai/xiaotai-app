import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/features/devices/device_models.dart';
import 'package:thingconnect/features/devices/device_repository.dart';
import 'package:thingconnect/features/group_talk/group_talk_models.dart';
import 'package:thingconnect/features/group_talk/group_talk_repository.dart';

const _notProvided = Object();

enum GroupTalkCommand { create, join, leave }

class GroupTalkPageState {
  const GroupTalkPageState({
    this.device,
    this.snapshot,
    this.isSnapshotVerified = true,
    this.isLoading = false,
    this.isRefreshing = false,
    this.command,
    this.loadErrorMessage,
    this.actionErrorMessage,
    this.syncWarningMessage,
    this.successMessage,
  });

  final DeviceSummary? device;
  final GroupTalkSnapshot? snapshot;
  final bool isSnapshotVerified;
  final bool isLoading;
  final bool isRefreshing;
  final GroupTalkCommand? command;
  final String? loadErrorMessage;
  final String? actionErrorMessage;
  final String? syncWarningMessage;
  final String? successMessage;

  bool get isSubmitting => command != null;
  bool get hasSnapshot => snapshot != null;

  GroupTalkPageState copyWith({
    Object? device = _notProvided,
    Object? snapshot = _notProvided,
    bool? isSnapshotVerified,
    bool? isLoading,
    bool? isRefreshing,
    Object? command = _notProvided,
    Object? loadErrorMessage = _notProvided,
    Object? actionErrorMessage = _notProvided,
    Object? syncWarningMessage = _notProvided,
    Object? successMessage = _notProvided,
  }) {
    return GroupTalkPageState(
      device: identical(device, _notProvided)
          ? this.device
          : device as DeviceSummary?,
      snapshot: identical(snapshot, _notProvided)
          ? this.snapshot
          : snapshot as GroupTalkSnapshot?,
      isSnapshotVerified: isSnapshotVerified ?? this.isSnapshotVerified,
      isLoading: isLoading ?? this.isLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      command: identical(command, _notProvided)
          ? this.command
          : command as GroupTalkCommand?,
      loadErrorMessage: identical(loadErrorMessage, _notProvided)
          ? this.loadErrorMessage
          : loadErrorMessage as String?,
      actionErrorMessage: identical(actionErrorMessage, _notProvided)
          ? this.actionErrorMessage
          : actionErrorMessage as String?,
      syncWarningMessage: identical(syncWarningMessage, _notProvided)
          ? this.syncWarningMessage
          : syncWarningMessage as String?,
      successMessage: identical(successMessage, _notProvided)
          ? this.successMessage
          : successMessage as String?,
    );
  }
}

class GroupTalkPageArgs {
  const GroupTalkPageArgs({required this.deviceId, this.initialDevice});

  final String deviceId;
  final DeviceSummary? initialDevice;

  @override
  bool operator ==(Object other) {
    return other is GroupTalkPageArgs && other.deviceId == deviceId;
  }

  @override
  int get hashCode => deviceId.hashCode;
}

class GroupTalkController extends StateNotifier<GroupTalkPageState> {
  GroupTalkController({
    required String deviceId,
    required GroupTalkRepository groupTalkRepository,
    required DeviceRepository deviceRepository,
    DeviceSummary? initialDevice,
  }) : _deviceId = deviceId,
       _groupTalkRepository = groupTalkRepository,
       _deviceRepository = deviceRepository,
       super(GroupTalkPageState(device: initialDevice, isLoading: true)) {
    unawaited(load());
  }

  final String _deviceId;
  final GroupTalkRepository _groupTalkRepository;
  final DeviceRepository _deviceRepository;
  var _sequence = 0;

  Future<bool> load() async {
    if (state.isSubmitting || state.isRefreshing) {
      return false;
    }
    final request = ++_sequence;
    state = state.copyWith(
      isLoading: !state.hasSnapshot,
      isRefreshing: state.hasSnapshot,
      loadErrorMessage: null,
      actionErrorMessage: null,
      syncWarningMessage: null,
    );
    try {
      final devices = await _deviceRepository.includingReceived(_deviceId);
      if (!_isCurrent(request)) {
        return false;
      }
      final device = _findDevice(devices);
      state = state.copyWith(device: device);
      final snapshot = await _groupTalkRepository.getSnapshot(_deviceId);
      if (!_isCurrent(request)) {
        return false;
      }
      state = state.copyWith(
        snapshot: snapshot,
        isSnapshotVerified: true,
        isLoading: false,
        isRefreshing: false,
        loadErrorMessage: null,
        syncWarningMessage: null,
      );
      return true;
    } on Object catch (error) {
      if (!_isCurrent(request)) {
        return false;
      }
      final message = GroupTalkErrorMessages.from(error);
      state = state.copyWith(
        isLoading: false,
        isRefreshing: false,
        loadErrorMessage: state.hasSnapshot ? null : message,
        syncWarningMessage: state.hasSnapshot
            ? '状态更新失败，当前显示上次结果；请返回设备列表刷新后重试。'
            : null,
      );
      return false;
    }
  }

  Future<bool> refreshSnapshot() async {
    if (state.isSubmitting || state.isRefreshing || state.isLoading) {
      return false;
    }
    final request = ++_sequence;
    state = state.copyWith(
      isRefreshing: true,
      actionErrorMessage: null,
      syncWarningMessage: null,
    );
    try {
      final snapshot = await _groupTalkRepository.getSnapshot(_deviceId);
      if (!_isCurrent(request)) {
        return false;
      }
      state = state.copyWith(
        snapshot: snapshot,
        isSnapshotVerified: true,
        isRefreshing: false,
        syncWarningMessage: null,
      );
      return true;
    } on Object catch (error) {
      if (!_isCurrent(request)) {
        return false;
      }
      state = state.copyWith(
        isRefreshing: false,
        syncWarningMessage: state.hasSnapshot
            ? '状态更新失败，当前显示上次结果；请返回设备列表刷新后重试。'
            : null,
        loadErrorMessage: state.hasSnapshot
            ? null
            : GroupTalkErrorMessages.from(error),
      );
      return false;
    }
  }

  Future<bool> createRoom({
    required bool usePassword,
    required String password,
  }) {
    final value = usePassword ? password : '';
    if (usePassword && !_passwordPattern.hasMatch(value)) {
      return _validationFailure('请输入 4 位数字密码');
    }
    return _runCommand(
      GroupTalkCommand.create,
      () =>
          _groupTalkRepository.createRoom(deviceId: _deviceId, password: value),
    );
  }

  Future<bool> joinRoom({required String roomCode, required String password}) {
    if (!_roomCodePattern.hasMatch(roomCode)) {
      return _validationFailure('请输入 6 位数字房间号');
    }
    if (password.isNotEmpty && !_passwordPattern.hasMatch(password)) {
      return _validationFailure('房间密码必须是 4 位数字');
    }
    return _runCommand(
      GroupTalkCommand.join,
      () => _groupTalkRepository.joinRoom(
        deviceId: _deviceId,
        roomCode: roomCode,
        password: password,
      ),
    );
  }

  GroupTalkAssignment? captureLeaveTarget() {
    final snapshot = state.snapshot;
    if (snapshot == null || !snapshot.wantsToJoin) {
      return null;
    }
    return snapshot.assignment;
  }

  Future<bool> leaveRoom(GroupTalkAssignment target) {
    final current = state.snapshot;
    if (current == null || !target.matches(current)) {
      return _validationFailure('房间状态已变化，请刷新后重新确认');
    }
    return _runCommand(
      GroupTalkCommand.leave,
      () => _groupTalkRepository.leaveRoom(
        deviceId: _deviceId,
        assignment: target,
      ),
    );
  }

  Future<bool> _runCommand(
    GroupTalkCommand command,
    Future<GroupTalkSnapshot> Function() operation,
  ) async {
    if (state.isSubmitting || state.isLoading || state.isRefreshing) {
      return false;
    }
    final request = ++_sequence;
    state = state.copyWith(
      command: command,
      actionErrorMessage: null,
      syncWarningMessage: null,
      successMessage: null,
    );
    try {
      final commandSnapshot = await operation();
      if (!_isCurrent(request)) {
        return false;
      }
      state = state.copyWith(
        snapshot: commandSnapshot,
        isSnapshotVerified: false,
        successMessage: _successMessage(command),
      );
      try {
        final verified = await _groupTalkRepository.getSnapshot(_deviceId);
        if (!_isCurrent(request)) {
          return false;
        }
        state = state.copyWith(
          snapshot: verified,
          isSnapshotVerified: true,
          syncWarningMessage: null,
        );
      } on Object {
        if (!_isCurrent(request)) {
          return false;
        }
        state = state.copyWith(
          syncWarningMessage: '操作已成功，状态更新失败；请返回设备列表刷新后重试。',
        );
      }
      if (_isCurrent(request)) {
        state = state.copyWith(command: null);
      }
      return true;
    } on Object catch (error) {
      if (_isCurrent(request)) {
        state = state.copyWith(
          command: null,
          actionErrorMessage: GroupTalkErrorMessages.from(error),
        );
      }
      return false;
    }
  }

  Future<bool> _validationFailure(String message) {
    if (!mounted) {
      return Future<bool>.value(false);
    }
    state = state.copyWith(actionErrorMessage: message, successMessage: null);
    return Future<bool>.value(false);
  }

  DeviceSummary _findDevice(List<DeviceSummary> devices) {
    for (final device in devices) {
      if (device.deviceId == _deviceId) {
        return device;
      }
    }
    throw const AppFailure(
      kind: FailureKind.forbidden,
      message: '设备不属于当前账号，请返回设备列表',
    );
  }

  bool _isCurrent(int request) => mounted && request == _sequence;

  static String _successMessage(GroupTalkCommand command) {
    return switch (command) {
      GroupTalkCommand.create => '房间已创建，设备加入进度见下方。',
      GroupTalkCommand.join => '加入请求已保存，设备加入进度见下方。',
      GroupTalkCommand.leave => '已退出房间，可重新创建或加入其他房间。',
    };
  }
}

final _passwordPattern = RegExp(r'^[0-9]{4}$');
final _roomCodePattern = RegExp(r'^[0-9]{6}$');

final groupTalkControllerProvider = StateNotifierProvider.autoDispose
    .family<GroupTalkController, GroupTalkPageState, GroupTalkPageArgs>((
      ref,
      args,
    ) {
      return GroupTalkController(
        deviceId: args.deviceId,
        initialDevice: args.initialDevice,
        groupTalkRepository: ref.watch(groupTalkRepositoryProvider),
        deviceRepository: ref.watch(deviceRepositoryProvider),
      );
    });
