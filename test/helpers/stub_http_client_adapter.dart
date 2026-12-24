import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

typedef StubResponse = ({int statusCode, Object? body});

class StubHttpClientAdapter implements HttpClientAdapter {
  StubHttpClientAdapter(this.handler);

  final StubResponse Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final response = handler(options);
    return ResponseBody.fromString(
      jsonEncode(response.body),
      response.statusCode,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
        'x-request-id': <String>['request-1'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
