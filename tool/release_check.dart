import 'dart:convert';
import 'dart:io';

void main() {
  final failures = <String>[];

  String read(String path) {
    final file = File(path);
    if (!file.existsSync()) {
      failures.add('Missing required file: $path');
      return '';
    }
    return file.readAsStringSync();
  }

  void require(bool condition, String message) {
    if (!condition) {
      failures.add(message);
    }
  }

  final pubspec = read('pubspec.yaml');
  final version = _firstGroup(
    RegExp(r'^version:\s*([^\s#]+)', multiLine: true),
    pubspec,
  );
  final tirtcVersion = _firstGroup(
    RegExp(r'^\s*tirtc_flutter:\s*([^\s#]+)', multiLine: true),
    pubspec,
  );
  require(version != null, 'pubspec.yaml must declare an application version.');
  require(
    tirtcVersion != null,
    'pubspec.yaml must pin the TiRTC Flutter SDK version.',
  );
  require(
    pubspec.contains('- config/app_config.json'),
    'config/app_config.json must be bundled as a Flutter asset.',
  );

  final configSource = read('config/app_config.json');
  Map<String, Object?>? config;
  try {
    final decoded = jsonDecode(configSource);
    if (decoded is Map) {
      config = Map<String, Object?>.from(decoded);
    } else {
      failures.add('config/app_config.json must contain a JSON object.');
    }
  } on FormatException catch (error) {
    failures.add('config/app_config.json is invalid JSON: ${error.message}');
  }
  final baseUri = Uri.tryParse(config?['apiBaseUrl']?.toString() ?? '');
  require(
    baseUri != null &&
        baseUri.scheme == 'https' &&
        baseUri.hasAuthority &&
        baseUri.userInfo.isEmpty &&
        !baseUri.hasQuery &&
        !baseUri.hasFragment,
    'Release API base URL must be an absolute HTTPS URL without credentials, query, or fragment.',
  );
  require(
    config?['httpLogEnabled'] is bool,
    'httpLogEnabled must be a boolean in config/app_config.json.',
  );
  if (config != null) {
    final sensitiveConfigKeys = config.keys.where(_isSensitiveKey).toList();
    require(
      sensitiveConfigKeys.isEmpty,
      'Client config contains sensitive keys: ${sensitiveConfigKeys.join(', ')}',
    );
  }

  final androidBuild = read('android/app/build.gradle.kts');
  require(
    androidBuild.contains('applicationId = "com.tangeai.thingconnect"'),
    'Android applicationId is not the expected release identifier.',
  );
  require(
    androidBuild.contains('minSdk = 24'),
    'Android minSdk must be explicitly pinned to API 24.',
  );
  require(
    !androidBuild.contains('signingConfigs.getByName("debug")'),
    'Android release must not use the debug signing key.',
  );

  final podfile = read('ios/Podfile');
  final infoPlist = read('ios/Runner/Info.plist');
  require(
    podfile.contains("platform :ios, '13.0'"),
    'iOS deployment target must be 13.0.',
  );
  require(
    infoPlist.contains('NSMicrophoneUsageDescription'),
    'iOS microphone permission description is missing.',
  );

  final ci = read('.github/workflows/flutter_ci.yml');
  require(
    !ci.contains('--dart-define'),
    'CI builds must read the bundled app config instead of dart-define values.',
  );
  require(
    ci.contains('flutter build apk --release'),
    'CI must compile the Android release target.',
  );
  require(
    ci.contains('flutter build ios --release --no-codesign'),
    'CI must compile the iOS release target without codesigning.',
  );

  for (final file in _releaseSourceFiles()) {
    final source = file.readAsStringSync();
    for (final pattern in _forbiddenLiteralPatterns) {
      if (pattern.hasMatch(source)) {
        failures.add(
          'Sensitive credential-like literal found in ${file.path}.',
        );
        break;
      }
    }
  }

  if (failures.isNotEmpty) {
    stderr.writeln('XiaoTai.Chat release preflight FAILED');
    for (final failure in failures) {
      stderr.writeln('- $failure');
    }
    exitCode = 1;
    return;
  }

  stdout.writeln('XiaoTai.Chat release preflight PASSED');
  stdout.writeln('app_version=$version');
  stdout.writeln('tirtc_flutter=$tirtcVersion');
  stdout.writeln('api_base_url=${baseUri!}');
  stdout.writeln('http_log_enabled=${config!['httpLogEnabled']}');
  stdout.writeln('android_application_id=com.tangeai.thingconnect');
  stdout.writeln('ios_bundle_id=com.tangeai.thingconnect');
}

String? _firstGroup(RegExp pattern, String source) {
  return pattern.firstMatch(source)?.group(1);
}

bool _isSensitiveKey(String key) {
  final normalized = key.replaceAll(RegExp('[^a-zA-Z]'), '').toLowerCase();
  return const <String>{
    'accesskey',
    'accesskeyid',
    'authorization',
    'devicekey',
    'devicesecretkey',
    'mqttpassword',
    'password',
    'secretkey',
    'secretkeyid',
    'servicekey',
    'token',
  }.any(normalized.contains);
}

Iterable<File> _releaseSourceFiles() sync* {
  for (final path in <String>[
    'lib',
    'config',
    'android/app/src',
    'ios/Runner',
  ]) {
    final directory = Directory(path);
    if (!directory.existsSync()) {
      continue;
    }
    yield* directory
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => _scannedExtensions.contains(_extension(file.path)));
  }
}

String _extension(String path) {
  final dot = path.lastIndexOf('.');
  return dot == -1 ? '' : path.substring(dot).toLowerCase();
}

const _scannedExtensions = <String>{
  '.dart',
  '.json',
  '.kt',
  '.plist',
  '.swift',
  '.xml',
};

final _forbiddenLiteralPatterns = <RegExp>[
  RegExp(r'-----BEGIN (?:EC |RSA )?PRIVATE KEY-----'),
  RegExp(r'eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}'),
];
