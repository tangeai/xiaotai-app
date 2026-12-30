import 'dart:convert';
import 'dart:io';

void main(List<String> arguments) {
  try {
    final options = ReleaseCheckOptions.parse(arguments);
    final result = ReleaseChecker(
      projectRoot: options.projectRoot,
      androidDependencyReport: options.androidDependencyReport,
    ).run();

    if (!result.passed) {
      stderr.writeln('XiaoTai.Chat release preflight FAILED');
      for (final failure in result.failures) {
        stderr.writeln('- $failure');
      }
      exitCode = 1;
      return;
    }

    stdout.writeln('XiaoTai.Chat release preflight PASSED');
    for (final entry in result.facts.entries) {
      stdout.writeln('${entry.key}=${entry.value}');
    }
  } on FormatException catch (error) {
    stderr.writeln('XiaoTai.Chat release preflight FAILED');
    stderr.writeln('- ${error.message}');
    exitCode = 64;
  }
}

final class ReleaseCheckOptions {
  const ReleaseCheckOptions({
    required this.projectRoot,
    this.androidDependencyReport,
  });

  final Directory projectRoot;
  final File? androidDependencyReport;

  static ReleaseCheckOptions parse(List<String> arguments) {
    var projectRoot = Directory.current;
    File? androidDependencyReport;

    for (var index = 0; index < arguments.length; index++) {
      final argument = arguments[index];
      switch (argument) {
        case '--project-root':
          if (++index >= arguments.length) {
            throw const FormatException('--project-root requires a path.');
          }
          projectRoot = Directory(arguments[index]);
        case '--android-dependency-report':
          if (++index >= arguments.length) {
            throw const FormatException(
              '--android-dependency-report requires a path.',
            );
          }
          androidDependencyReport = File(arguments[index]);
        default:
          throw FormatException('Unknown argument: $argument');
      }
    }

    return ReleaseCheckOptions(
      projectRoot: projectRoot.absolute,
      androidDependencyReport: androidDependencyReport?.absolute,
    );
  }
}

final class ReleaseCheckResult {
  const ReleaseCheckResult({required this.failures, required this.facts});

  final List<String> failures;
  final Map<String, String> facts;

  bool get passed => failures.isEmpty;
}

final class ReleaseChecker {
  ReleaseChecker({
    required Directory projectRoot,
    File? androidDependencyReport,
  }) : _projectRoot = projectRoot.absolute,
       _androidDependencyReport = androidDependencyReport;

  static const _appId = 'chat.xiaotai.app';
  final Directory _projectRoot;
  final File? _androidDependencyReport;
  final _failures = <String>[];
  final _facts = <String, String>{};

  ReleaseCheckResult run() {
    final pubspec = _read('pubspec.yaml');
    final appVersion = _yamlTopLevelValue(pubspec, 'version');
    final flutterVersion = _yamlDependencyVersion(pubspec, 'tirtc_flutter');

    _require(
      appVersion != null,
      'pubspec.yaml must declare an application version.',
    );
    _require(
      flutterVersion != null,
      'pubspec.yaml must pin the TiRTC Flutter SDK version.',
    );
    if (flutterVersion != null) {
      _require(
        _exactVersion.hasMatch(flutterVersion),
        'pubspec.yaml must use an exact tirtc_flutter version; actual=$flutterVersion.',
      );
    }
    _require(
      pubspec.contains('- config/app_config.json'),
      'config/app_config.json must be bundled as a Flutter asset.',
    );

    final lockVersion = _lockPackageVersion(
      _read('pubspec.lock'),
      'tirtc_flutter',
    );
    _require(lockVersion != null, 'pubspec.lock must resolve tirtc_flutter.');
    if (flutterVersion != null && lockVersion != null) {
      _requireEqual(
        owner: 'Flutter dependency',
        expected: flutterVersion,
        actual: lockVersion,
      );
    }

    final packageRoot = _resolveTiRtcPackageRoot();
    String? packageVersion;
    String? androidNativeVersion;
    String? iosNativeVersion;
    if (packageRoot != null) {
      packageVersion = _yamlTopLevelValue(
        _readAbsolute(File(_join(packageRoot.path, 'pubspec.yaml'))),
        'version',
      );
      _require(
        packageVersion != null,
        'Resolved tirtc_flutter package must declare its version.',
      );
      if (lockVersion != null && packageVersion != null) {
        _requireEqual(
          owner: 'Resolved package metadata',
          expected: lockVersion,
          actual: packageVersion,
        );
      }

      final androidBuild = _readAbsolute(
        File(_join(packageRoot.path, 'android/build.gradle')),
      );
      androidNativeVersion = _firstGroup(
        RegExp(r'''defaultTiRtcAndroidVersion\s*=\s*["']([^"']+)["']'''),
        androidBuild,
      );
      _require(
        androidNativeVersion != null,
        'Resolved tirtc_flutter package must declare its default Android TiRTC version.',
      );

      final iosPodspec = _readAbsolute(
        File(_join(packageRoot.path, 'ios/tirtc_flutter.podspec')),
      );
      iosNativeVersion = _firstGroup(
        RegExp(r'''s\.dependency\s+["']TiRTC["']\s*,\s*["']([^"']+)["']'''),
        iosPodspec,
      );
      _require(
        iosNativeVersion != null,
        'Resolved tirtc_flutter package must declare its iOS TiRTC version.',
      );
      if (androidNativeVersion != null && iosNativeVersion != null) {
        _requireEqual(
          owner: 'Package Android/iOS native dependency',
          expected: androidNativeVersion,
          actual: iosNativeVersion,
        );
      }
    }

    final podLock = _read('ios/Podfile.lock');
    final podVersion = _firstGroup(
      RegExp(r'^  - TiRTC \(([^)=\s]+)\)$', multiLine: true),
      podLock,
    );
    final pluginPodVersion = _firstGroup(
      RegExp(r'^    - TiRTC \(= ([^)]+)\)$', multiLine: true),
      podLock,
    );
    _require(
      podVersion != null,
      'ios/Podfile.lock must resolve the TiRTC pod.',
    );
    _require(
      pluginPodVersion != null,
      'ios/Podfile.lock must record the tirtc_flutter TiRTC constraint.',
    );
    if (iosNativeVersion != null && podVersion != null) {
      _requireEqual(
        owner: 'iOS resolved TiRTC pod',
        expected: iosNativeVersion,
        actual: podVersion,
      );
    }
    if (iosNativeVersion != null && pluginPodVersion != null) {
      _requireEqual(
        owner: 'iOS plugin TiRTC constraint',
        expected: iosNativeVersion,
        actual: pluginPodVersion,
      );
    }

    _checkReleaseChecklist(
      appVersion: appVersion,
      flutterVersion: flutterVersion,
      androidNativeVersion: androidNativeVersion,
      iosNativeVersion: iosNativeVersion,
    );
    _checkAndroidDependencyReport(androidNativeVersion);
    _checkProjectConfiguration();
    _checkWorkflow();
    _checkSensitiveLiterals();

    if (appVersion != null) {
      _facts['app_version'] = appVersion;
    }
    if (flutterVersion != null) {
      _facts['tirtc_flutter'] = flutterVersion;
    }
    if (androidNativeVersion != null) {
      _facts['tirtc_android_native'] = androidNativeVersion;
    }
    if (iosNativeVersion != null) {
      _facts['tirtc_ios_native'] = iosNativeVersion;
    }
    _facts['android_application_id'] = _appId;
    _facts['ios_bundle_id'] = _appId;

    return ReleaseCheckResult(
      failures: List<String>.unmodifiable(_failures),
      facts: Map<String, String>.unmodifiable(_facts),
    );
  }

  Directory? _resolveTiRtcPackageRoot() {
    final packageConfigFile = _file('.dart_tool/package_config.json');
    final source = _readAbsolute(packageConfigFile);
    if (source.trim().isEmpty) {
      if (packageConfigFile.existsSync()) {
        _failures.add('.dart_tool/package_config.json must not be empty.');
      }
      return null;
    }
    try {
      final decoded = jsonDecode(source);
      if (decoded is! Map<String, Object?>) {
        _failures.add('.dart_tool/package_config.json must contain an object.');
        return null;
      }
      final packages = decoded['packages'];
      if (packages is! List) {
        _failures.add(
          '.dart_tool/package_config.json must contain a packages list.',
        );
        return null;
      }
      for (final package in packages) {
        if (package is Map && package['name'] == 'tirtc_flutter') {
          final rootUri = package['rootUri'];
          if (rootUri is! String || rootUri.isEmpty) {
            _failures.add(
              'tirtc_flutter package_config entry must contain rootUri.',
            );
            return null;
          }
          final resolved = packageConfigFile.uri.resolve(rootUri);
          if (resolved.scheme != 'file') {
            _failures.add(
              'tirtc_flutter package root must resolve to a local file URI.',
            );
            return null;
          }
          final root = Directory.fromUri(resolved).absolute;
          _require(
            root.existsSync(),
            'Resolved tirtc_flutter package root does not exist: ${root.path}.',
          );
          return root;
        }
      }
      _failures.add(
        '.dart_tool/package_config.json must resolve tirtc_flutter.',
      );
    } on FormatException catch (error) {
      _failures.add(
        '.dart_tool/package_config.json is invalid JSON: ${error.message}',
      );
    }
    return null;
  }

  void _checkReleaseChecklist({
    required String? appVersion,
    required String? flutterVersion,
    required String? androidNativeVersion,
    required String? iosNativeVersion,
  }) {
    final checklist = _read('docs/release-checklist.md');
    final identities = {
      'App 版本': ?appVersion,
      'Android applicationId': _appId,
      'iOS Bundle ID': _appId,
    };
    for (final entry in identities.entries) {
      _requireEqual(
        owner: 'Release checklist ${entry.key}',
        expected: entry.value,
        actual: _markdownTableValue(checklist, entry.key) ?? 'missing',
      );
    }
    final declaredFlutter = _markdownTableValue(checklist, 'TiRTC Flutter SDK');
    final declaredAndroid = _markdownTableValue(
      checklist,
      'TiRTC Android native SDK',
    );
    final declaredIos = _markdownTableValue(checklist, 'TiRTC iOS native SDK');
    _require(
      declaredFlutter != null,
      'docs/release-checklist.md must declare TiRTC Flutter SDK.',
    );
    _require(
      declaredAndroid != null,
      'docs/release-checklist.md must declare TiRTC Android native SDK.',
    );
    _require(
      declaredIos != null,
      'docs/release-checklist.md must declare TiRTC iOS native SDK.',
    );
    if (flutterVersion != null && declaredFlutter != null) {
      _requireEqual(
        owner: 'Release checklist Flutter identity',
        expected: flutterVersion,
        actual: declaredFlutter,
      );
    }
    if (androidNativeVersion != null && declaredAndroid != null) {
      _requireEqual(
        owner: 'Release checklist Android native identity',
        expected: androidNativeVersion,
        actual: declaredAndroid,
      );
    }
    if (iosNativeVersion != null && declaredIos != null) {
      _requireEqual(
        owner: 'Release checklist iOS native identity',
        expected: iosNativeVersion,
        actual: declaredIos,
      );
    }
  }

  void _checkAndroidDependencyReport(String? expectedVersion) {
    final report = _androidDependencyReport;
    if (report == null) {
      _facts['android_dependency_report'] = 'not_provided';
      return;
    }
    _facts['android_dependency_report'] = 'unverified';
    final source = _readAbsolute(report);
    final configurations = RegExp(
      r'\b(\w+RuntimeClasspath)\b',
    ).allMatches(source).map((match) => match.group(1)!).toSet();
    if (configurations.length != 1 ||
        !configurations.contains('releaseRuntimeClasspath')) {
      _failures.add(
        'Android dependency report must target releaseRuntimeClasspath only.',
      );
      return;
    }
    if (RegExp(r'\bFAILED\b').hasMatch(source)) {
      _failures.add(
        'Android dependency report contains a failed resolution or build.',
      );
      return;
    }
    final selected = _selectedAndroidTiRtcVersion(source);
    if (selected == null) {
      _failures.add(
        'Android dependency report must contain one selected version of com.tange.ai:tirtc.',
      );
      return;
    }
    if (expectedVersion == null) {
      return;
    }
    _requireEqual(
      owner: 'Android resolved TiRTC dependency',
      expected: expectedVersion,
      actual: selected,
    );
    if (selected == expectedVersion) {
      _facts['android_dependency_report'] = 'verified';
    }
  }

  void _checkProjectConfiguration() {
    final configSource = _read('config/app_config.json');
    Map<String, Object?>? config;
    try {
      final decoded = jsonDecode(configSource);
      if (decoded is Map) {
        config = Map<String, Object?>.from(decoded);
      } else {
        _failures.add('config/app_config.json must contain a JSON object.');
      }
    } on FormatException catch (error) {
      _failures.add('config/app_config.json is invalid JSON: ${error.message}');
    }
    final baseUri = Uri.tryParse(config?['apiBaseUrl']?.toString() ?? '');
    _require(
      baseUri != null &&
          baseUri.scheme == 'https' &&
          baseUri.hasAuthority &&
          baseUri.userInfo.isEmpty &&
          !baseUri.hasQuery &&
          !baseUri.hasFragment,
      'Release API base URL must be an absolute HTTPS URL without credentials, query, or fragment.',
    );
    _require(
      config?['httpLogEnabled'] is bool,
      'httpLogEnabled must be a boolean in config/app_config.json.',
    );
    if (config != null) {
      final sensitiveConfigKeys = config.keys.where(_isSensitiveKey).toList();
      _require(
        sensitiveConfigKeys.isEmpty,
        'Client config contains sensitive keys: ${sensitiveConfigKeys.join(', ')}',
      );
      if (baseUri != null) {
        _facts['api_base_url'] = baseUri.toString();
      }
      final httpLogEnabled = config['httpLogEnabled'];
      if (httpLogEnabled is bool) {
        _facts['http_log_enabled'] = httpLogEnabled.toString();
      }
    }

    final androidBuild = _read('android/app/build.gradle.kts');
    _require(
      androidBuild.contains('namespace = "$_appId"'),
      'Android namespace must match the application ID.',
    );
    _require(
      androidBuild.contains('applicationId = "$_appId"'),
      'Android applicationId is not the expected release identifier.',
    );
    _require(
      androidBuild.contains('minSdk = 24'),
      'Android minSdk must be explicitly pinned to API 24.',
    );
    _require(
      !androidBuild.contains('signingConfigs.getByName("debug")'),
      'Android release must not use the debug signing key.',
    );

    _require(
      _read(
        'android/app/src/main/AndroidManifest.xml',
      ).contains('android:label="@string/app_name"'),
      'Missing localized launcher reference',
    );
    for (final lang in ['en', 'zh']) {
      final name = lang == 'zh' ? '探鸽小钛' : 'XiaoTai';
      final suffix = lang == 'zh' ? '-zh' : '';
      _require(
        _read(
          'android/app/src/main/res/values$suffix/strings.xml',
        ).contains('<string name="app_name">$name</string>'),
        'Android launcher name $lang',
      );
      final strings = _read('ios/Runner/$lang.lproj/InfoPlist.strings');
      for (final key in ['CFBundleName', 'CFBundleDisplayName']) {
        _require(
          strings.contains('"$key" = "$name";'),
          'iOS launcher name $lang $key',
        );
      }
    }
    final podfile = _read('ios/Podfile');
    final infoPlist = _read('ios/Runner/Info.plist');
    _require(
      podfile.contains("platform :ios, '13.0'"),
      'iOS deployment target must be 13.0.',
    );
    _require(
      infoPlist.contains('NSMicrophoneUsageDescription'),
      'iOS microphone permission description is missing.',
    );
  }

  void _checkWorkflow() {
    final ci = _read('.github/workflows/flutter_ci.yml');
    _require(
      !ci.contains('--dart-define'),
      'CI builds must read the bundled app config instead of dart-define values.',
    );
    _require(
      ci.contains('flutter build apk --release'),
      'CI must compile the Android release target.',
    );
    _require(
      ci.contains('flutter build ios --release --no-codesign'),
      'CI must compile the iOS release target without codesigning.',
    );
  }

  void _checkSensitiveLiterals() {
    for (final file in _releaseSourceFiles()) {
      final source = file.readAsStringSync();
      for (final pattern in _forbiddenLiteralPatterns) {
        if (pattern.hasMatch(source)) {
          _failures.add(
            'Sensitive credential-like literal found in ${_relative(file.path)}.',
          );
          break;
        }
      }
    }
  }

  File _file(String relativePath) =>
      File(_join(_projectRoot.path, relativePath));

  String _read(String relativePath) => _readAbsolute(_file(relativePath));

  String _readAbsolute(File file) {
    if (!file.existsSync()) {
      _failures.add('Missing required file: ${_relative(file.path)}');
      return '';
    }
    return file.readAsStringSync();
  }

  String _relative(String absolutePath) {
    final prefix = '${_projectRoot.path}${Platform.pathSeparator}';
    return absolutePath.startsWith(prefix)
        ? absolutePath.substring(prefix.length)
        : absolutePath;
  }

  void _require(bool condition, String message) {
    if (!condition) {
      _failures.add(message);
    }
  }

  void _requireEqual({
    required String owner,
    required String expected,
    required String actual,
  }) {
    _require(
      actual == expected,
      '$owner drift: expected=$expected actual=$actual.',
    );
  }

  Iterable<File> _releaseSourceFiles() sync* {
    for (final path in <String>[
      'lib',
      'config',
      'android/app/src',
      'ios/Runner',
    ]) {
      final directory = Directory(_join(_projectRoot.path, path));
      if (!directory.existsSync()) {
        continue;
      }
      yield* directory
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => _scannedExtensions.contains(_extension(file.path)));
    }
  }
}

String? _yamlTopLevelValue(String source, String key) {
  return _firstGroup(
    RegExp('^${RegExp.escape(key)}:\\s*([^\\s#]+)', multiLine: true),
    source,
  );
}

String? _yamlDependencyVersion(String source, String packageName) {
  final value = _firstGroup(
    RegExp('^  ${RegExp.escape(packageName)}:\\s*([^\\s#]+)', multiLine: true),
    source,
  );
  return value == null ? null : _unquote(value);
}

String? _lockPackageVersion(String source, String packageName) {
  final lines = const LineSplitter().convert(source);
  final header = '  $packageName:';
  for (var index = 0; index < lines.length; index++) {
    if (lines[index] != header) {
      continue;
    }
    for (var nested = index + 1; nested < lines.length; nested++) {
      final line = lines[nested];
      if (line.startsWith('  ') && !line.startsWith('    ')) {
        return null;
      }
      final match = RegExp(r'^    version:\s*(\S+)\s*$').firstMatch(line);
      if (match != null) {
        return _unquote(match.group(1)!);
      }
    }
  }
  return null;
}

String? _markdownTableValue(String source, String label) {
  return _firstGroup(
    RegExp(
      r'^\|\s*' + RegExp.escape(label) + r'\s*\|\s*`?([^`|]+?)`?\s*\|\s*$',
      multiLine: true,
    ),
    source,
  )?.trim();
}

String? _selectedAndroidTiRtcVersion(String source) {
  final versions = <String>{};
  for (final line in const LineSplitter().convert(source)) {
    if (!line.contains('com.tange.ai:tirtc:')) {
      continue;
    }
    final selected = line.contains('->')
        ? _firstGroup(RegExp(r'->\s*([^\s(*)]+)'), line)
        : _firstGroup(RegExp(r'com\.tange\.ai:tirtc:([^\s(*)]+)'), line);
    if (selected == null) {
      return null;
    }
    versions.add(selected);
  }
  return versions.length == 1 ? versions.single : null;
}

String? _firstGroup(RegExp pattern, String source) {
  return pattern.firstMatch(source)?.group(1);
}

String _unquote(String value) {
  if (value.length >= 2 &&
      ((value.startsWith('"') && value.endsWith('"')) ||
          (value.startsWith("'") && value.endsWith("'")))) {
    return value.substring(1, value.length - 1);
  }
  return value;
}

String _join(String left, String right) {
  if (left.endsWith(Platform.pathSeparator)) {
    return '$left$right';
  }
  return '$left${Platform.pathSeparator}$right';
}

String _extension(String path) {
  final dot = path.lastIndexOf('.');
  return dot == -1 ? '' : path.substring(dot).toLowerCase();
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

final _exactVersion = RegExp(r'^\d+\.\d+\.\d+(?:[-+][0-9A-Za-z.-]+)?$');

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
