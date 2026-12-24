import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AppConfig {
  const AppConfig({required this.apiBaseUri, required this.httpLogEnabled});

  static const assetPath = 'config/app_config.json';

  static Future<AppConfig> load({AssetBundle? bundle}) async {
    final source = await (bundle ?? rootBundle).loadString(assetPath);
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException(
        'config/app_config.json must contain a JSON object.',
      );
    }
    return AppConfig.fromJson(decoded);
  }

  factory AppConfig.fromJson(Map<String, dynamic> json) {
    final httpLogEnabled = json['httpLogEnabled'];
    if (httpLogEnabled is! bool) {
      throw const FormatException(
        'httpLogEnabled in config/app_config.json must be true or false.',
      );
    }
    return AppConfig.parse(
      apiBaseUrl: json['apiBaseUrl']?.toString() ?? '',
      httpLogEnabled: httpLogEnabled,
    );
  }

  factory AppConfig.parse({
    required String apiBaseUrl,
    required bool httpLogEnabled,
  }) {
    final normalizedBaseUrl = apiBaseUrl.trim();
    if (normalizedBaseUrl.isEmpty) {
      throw const FormatException(
        'apiBaseUrl is required in config/app_config.json.',
      );
    }

    final uri = Uri.tryParse(normalizedBaseUrl);
    if (uri == null ||
        !uri.hasScheme ||
        !uri.hasAuthority ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      throw const FormatException(
        'apiBaseUrl in config/app_config.json must be an absolute HTTP(S) URL without credentials, query, or fragment.',
      );
    }

    final normalizedUri = uri.replace(
      path: uri.path == '/' ? '' : uri.path.replaceFirst(RegExp(r'/$'), ''),
    );

    return AppConfig(apiBaseUri: normalizedUri, httpLogEnabled: httpLogEnabled);
  }

  final Uri apiBaseUri;
  final bool httpLogEnabled;

  Map<String, Object?> get safeLogData => <String, Object?>{
    'api_base_url': apiBaseUri.toString(),
    'http_log_enabled': httpLogEnabled,
  };
}

final appConfigProvider = Provider<AppConfig>((ref) {
  throw StateError('AppConfig must be overridden during bootstrap.');
});
