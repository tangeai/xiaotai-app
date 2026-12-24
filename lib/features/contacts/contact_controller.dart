import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/core/logging/app_logger.dart';
import 'package:thingconnect/features/contacts/contact_models.dart';
import 'package:thingconnect/features/contacts/contact_repository.dart';
import 'package:thingconnect/features/devices/device_models.dart';
import 'package:thingconnect/features/devices/device_repository.dart';

const _notProvided = Object();

class ContactState {
  const ContactState({
    required this.selectedDeviceId,
    this.devices,
    this.contacts,
    this.pendingContacts,
    this.isLoadingDevices = false,
    this.isLoadingContacts = false,
    this.isLoadingPending = false,
    this.isRefreshing = false,
    this.mutationKey,
    this.devicesError,
    this.contactsError,
    this.pendingError,
    this.actionError,
  });

  final String selectedDeviceId;
  final List<DeviceSummary>? devices;
  final List<Contact>? contacts;
  final List<PendingContact>? pendingContacts;
  final bool isLoadingDevices;
  final bool isLoadingContacts;
  final bool isLoadingPending;
  final bool isRefreshing;
  final String? mutationKey;
  final String? devicesError;
  final String? contactsError;
  final String? pendingError;
  final String? actionError;

  bool get guest =>
      devices?.any((d) => d.deviceId == selectedDeviceId && d.shared) ?? false;
  bool get owner =>
      !isLoadingDevices &&
      devicesError == null &&
      (devices?.any((d) => d.deviceId == selectedDeviceId && !d.shared) ??
          false);
  bool get isMutating => mutationKey != null;
  bool get hasDevices => devices?.isNotEmpty ?? false;

  ContactState copyWith({
    String? selectedDeviceId,
    Object? devices = _notProvided,
    Object? contacts = _notProvided,
    Object? pendingContacts = _notProvided,
    bool? isLoadingDevices,
    bool? isLoadingContacts,
    bool? isLoadingPending,
    bool? isRefreshing,
    Object? mutationKey = _notProvided,
    Object? devicesError = _notProvided,
    Object? contactsError = _notProvided,
    Object? pendingError = _notProvided,
    Object? actionError = _notProvided,
  }) {
    return ContactState(
      selectedDeviceId: selectedDeviceId ?? this.selectedDeviceId,
      devices: identical(devices, _notProvided)
          ? this.devices
          : devices as List<DeviceSummary>?,
      contacts: identical(contacts, _notProvided)
          ? this.contacts
          : contacts as List<Contact>?,
      pendingContacts: identical(pendingContacts, _notProvided)
          ? this.pendingContacts
          : pendingContacts as List<PendingContact>?,
      isLoadingDevices: isLoadingDevices ?? this.isLoadingDevices,
      isLoadingContacts: isLoadingContacts ?? this.isLoadingContacts,
      isLoadingPending: isLoadingPending ?? this.isLoadingPending,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      mutationKey: identical(mutationKey, _notProvided)
          ? this.mutationKey
          : mutationKey as String?,
      devicesError: identical(devicesError, _notProvided)
          ? this.devicesError
          : devicesError as String?,
      contactsError: identical(contactsError, _notProvided)
          ? this.contactsError
          : contactsError as String?,
      pendingError: identical(pendingError, _notProvided)
          ? this.pendingError
          : pendingError as String?,
      actionError: identical(actionError, _notProvided)
          ? this.actionError
          : actionError as String?,
    );
  }
}

class ContactController extends StateNotifier<ContactState> {
  ContactController({
    required ContactRepository contactRepository,
    required DeviceRepository deviceRepository,
    required String initialDeviceId,
  }) : _contactRepository = contactRepository,
       _deviceRepository = deviceRepository,
       super(ContactState(selectedDeviceId: initialDeviceId.trim())) {
    unawaited(loadInitial());
  }

  final ContactRepository _contactRepository;
  final DeviceRepository _deviceRepository;

  var _contactsGeneration = 0;

  bool get canManage => state.owner;
  String? get actionError => state.actionError;

  Future<void> loadInitial() async {
    await _loadDevices();
    if (!mounted) return;
    await Future.wait([loadContacts(clearPrevious: true), loadPending()]);
  }

  Future<void> _loadDevices() async {
    state = state.copyWith(isLoadingDevices: true, devicesError: null);
    try {
      final devices = (await _deviceRepository.includingReceived(
        state.selectedDeviceId,
      )).where((device) => device.status == 1).toList(growable: false);
      if (!mounted) {
        return;
      }
      final currentStillExists = devices.any(
        (device) => device.deviceId == state.selectedDeviceId,
      );
      if (!currentStillExists &&
          state.selectedDeviceId.isNotEmpty &&
          _deviceRepository.services != null) {
        state = state.copyWith(
          devices: devices,
          selectedDeviceId: '',
          contacts: null,
          pendingContacts: null,
          devicesError: '设备不可用，请返回设备列表刷新',
          isLoadingDevices: false,
        );
        return;
      }
      state = state.copyWith(
        devices: devices,
        selectedDeviceId: currentStillExists
            ? state.selectedDeviceId
            : devices.firstOrNull?.deviceId ?? '',
        isLoadingDevices: false,
      );
    } on Object catch (error) {
      if (mounted) {
        state = state.copyWith(
          isLoadingDevices: false,
          devicesError: DeviceErrorMessages.from(error),
        );
      }
    }
  }

  Future<void> loadContacts({bool clearPrevious = false}) async {
    final generation = ++_contactsGeneration;
    final deviceId = state.selectedDeviceId;
    if (deviceId.isEmpty) {
      state = state.copyWith(
        contacts: const <Contact>[],
        isLoadingContacts: false,
        contactsError: null,
      );
      return;
    }
    state = state.copyWith(
      contacts: clearPrevious ? null : state.contacts,
      isLoadingContacts: true,
      contactsError: null,
    );
    try {
      final contacts = await _contactRepository.getContacts(deviceId);
      if (!mounted ||
          generation != _contactsGeneration ||
          state.selectedDeviceId != deviceId) {
        return;
      }
      state = state.copyWith(contacts: contacts, isLoadingContacts: false);
    } on Object catch (error, stackTrace) {
      AppLogger.error(
        'Failed to load contacts',
        error: error,
        stackTrace: stackTrace,
        data: <String, Object?>{'device_id': deviceId},
      );
      if (mounted &&
          generation == _contactsGeneration &&
          state.selectedDeviceId == deviceId) {
        state = state.copyWith(
          isLoadingContacts: false,
          contactsError: ContactErrorMessages.from(error),
        );
      }
    }
  }

  Future<void> loadPending() async {
    if (!state.owner) {
      state = state.copyWith(
        pendingContacts: null,
        isLoadingPending: false,
        pendingError: null,
      );
      return;
    }
    state = state.copyWith(isLoadingPending: true, pendingError: null);
    try {
      final pending = await _contactRepository.getPendingContacts();
      if (!mounted) {
        return;
      }
      state = state.copyWith(pendingContacts: pending, isLoadingPending: false);
    } on Object catch (error, stackTrace) {
      AppLogger.error(
        'Failed to load pending contacts',
        error: error,
        stackTrace: stackTrace,
      );
      if (mounted) {
        state = state.copyWith(
          isLoadingPending: false,
          pendingError: ContactErrorMessages.from(error),
        );
      }
    }
  }

  Future<void> selectDevice(String deviceId) async {
    final nextDeviceId = deviceId.trim();
    if (nextDeviceId.isEmpty || nextDeviceId == state.selectedDeviceId) {
      return;
    }
    if (state.devices?.any((device) => device.deviceId == nextDeviceId) !=
        true) {
      return;
    }
    state = state.copyWith(
      selectedDeviceId: nextDeviceId,
      contacts: null,
      contactsError: null,
      actionError: null,
    );
    await Future.wait([
      loadContacts(clearPrevious: true),
      if (state.owner && state.pendingContacts == null) loadPending(),
    ]);
  }

  Future<bool> refresh() async {
    if (state.isRefreshing) {
      return false;
    }
    state = state.copyWith(isRefreshing: true);
    await _loadDevices();
    if (!mounted) return false;
    await Future.wait([loadContacts(clearPrevious: true), loadPending()]);
    if (mounted) {
      state = state.copyWith(isRefreshing: false);
    }
    return true;
  }

  Future<ContactRequestResult?> requestContact(String targetDeviceId) async {
    if (!state.owner) return null;
    final target = targetDeviceId.trim();
    final self = state.selectedDeviceId;
    if (self.isEmpty) {
      _setActionError('请先选择当前设备');
      return null;
    }
    if (target.isEmpty) {
      _setActionError('请输入对方设备 ID');
      return null;
    }
    if (target.toUpperCase() == self.toUpperCase()) {
      _setActionError('不能添加自己为联系人');
      return null;
    }
    if (!_beginMutation('request')) {
      return null;
    }
    try {
      final result = await _contactRepository.requestContact(
        deviceId: self,
        targetDeviceId: target,
      );
      await _refreshAfterMutation();
      _finishMutation();
      return result;
    } on Object catch (error) {
      _failMutation(error);
      return null;
    }
  }

  Future<bool> respondToRequest(
    PendingContact pending,
    ContactResponseAction action,
  ) async {
    if (!state.owner || !_beginMutation('pending:${pending.id}')) {
      return false;
    }
    try {
      await _contactRepository.respondToRequest(id: pending.id, action: action);
      await _refreshAfterMutation();
      _finishMutation();
      return true;
    } on Object catch (error) {
      _failMutation(error);
      return false;
    }
  }

  Future<bool> updateRemark(Contact contact, String remark) async {
    if (!state.owner && (!state.guest || contact.isVoip)) return false;
    final value = remark.trim();
    if (value.runes.length > 64) {
      _setActionError('备注最多 64 个字符');
      return false;
    }
    if (!contact.canEditRemark || !_beginMutation('contact:${contact.id}')) {
      return false;
    }
    try {
      await _contactRepository.updateRemark(
        deviceId: state.selectedDeviceId,
        peerId: contact.deviceId,
        remark: value,
      );
      await _refreshAfterMutation();
      _finishMutation();
      return true;
    } on Object catch (error) {
      _failMutation(error);
      return false;
    }
  }

  Future<bool> deleteContact(Contact contact) async {
    if (!state.owner || !contact.canDelete) {
      _setActionError(contact.isAuto ? '同账号联系人受保护，不能删除' : '该联系人不能在 App 内删除');
      return false;
    }
    if (!_beginMutation('contact:${contact.id}')) {
      return false;
    }
    try {
      await _contactRepository.deleteContact(contact);
      await _refreshAfterMutation();
      _finishMutation();
      return true;
    } on Object catch (error) {
      _failMutation(error);
      return false;
    }
  }

  Future<void> _refreshAfterMutation() {
    return Future.wait<void>(<Future<void>>[loadContacts(), loadPending()]);
  }

  bool _beginMutation(String key) {
    if (state.isMutating) {
      return false;
    }
    state = state.copyWith(mutationKey: key, actionError: null);
    return true;
  }

  void _finishMutation() {
    if (mounted) {
      state = state.copyWith(mutationKey: null);
    }
  }

  void _failMutation(Object error) {
    if (mounted) {
      state = state.copyWith(
        mutationKey: null,
        actionError: ContactErrorMessages.from(error),
      );
    }
  }

  void _setActionError(String message) {
    state = state.copyWith(actionError: message);
  }
}

final contactControllerProvider = StateNotifierProvider.autoDispose
    .family<ContactController, ContactState, String>((ref, initialDeviceId) {
      return ContactController(
        contactRepository: ref.watch(contactRepositoryProvider),
        deviceRepository: ref.watch(deviceRepositoryProvider),
        initialDeviceId: initialDeviceId,
      );
    });
