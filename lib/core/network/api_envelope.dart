import 'package:thingconnect/core/network/service_kind.dart';

class ApiEnvelope<T> {
  const ApiEnvelope({
    required this.code,
    required this.message,
    required this.data,
    required this.httpStatus,
    required this.serviceKind,
    this.requestId,
  });

  final int code;
  final String message;
  final T data;
  final int? httpStatus;
  final String? requestId;
  final ServiceKind serviceKind;
}
