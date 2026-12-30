import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/release_check.dart';

void main() {
  for (final path in [
    'android/app/src/main/res/values/strings.xml',
    'android/app/src/main/res/values-zh/strings.xml',
    'ios/Runner/en.lproj/InfoPlist.strings',
    'ios/Runner/zh.lproj/InfoPlist.strings',
  ]) {
    test('rejects invalid launcher names in $path', () {
      final fixture = _ReleaseFixture.create();
      addTearDown(fixture.dispose);
      fixture.write(path, 'wrong');
      expect(fixture.check().failures.join(), contains('launcher name'));
    });
  }
  group('ReleaseChecker dependency closure', () {
    test('accepts a consistent TiRTC 2.5.0 closure', () {
      final fixture = _ReleaseFixture.create();
      addTearDown(fixture.dispose);

      final result = fixture.check();

      expect(result.failures, isEmpty);
      expect(result.facts['ios_bundle_id'], 'chat.xiaotai.app');
      expect(result.facts['android_application_id'], 'chat.xiaotai.app');
      expect(result.facts['tirtc_flutter'], '2.5.0');
      expect(result.facts['tirtc_android_native'], '2.5.0');
      expect(result.facts['tirtc_ios_native'], '2.5.0');
    });

    test('requires an exact Flutter dependency pin', () {
      final fixture = _ReleaseFixture.create();
      addTearDown(fixture.dispose);
      fixture.replace(
        'pubspec.yaml',
        'tirtc_flutter: 2.5.0',
        'tirtc_flutter: ^2.5.0',
      );

      expect(
        fixture.check().failures.join('\n'),
        contains('must use an exact tirtc_flutter version'),
      );
    });

    test('rejects Flutter pubspec and lock drift', () {
      final fixture = _ReleaseFixture.create();
      addTearDown(fixture.dispose);
      fixture.replace('pubspec.lock', 'version: "2.5.0"', 'version: "2.4.1"');

      expect(
        fixture.check().failures.join('\n'),
        contains('Flutter dependency drift: expected=2.5.0 actual=2.4.1'),
      );
    });

    test('rejects empty package configuration', () {
      final fixture = _ReleaseFixture.create();
      addTearDown(fixture.dispose);
      for (final value in ['', '  \n']) {
        fixture.write('.dart_tool/package_config.json', value);
        expect(
          fixture.check().failures,
          contains('.dart_tool/package_config.json must not be empty.'),
        );
      }
    });

    test('rejects resolved package metadata drift', () {
      final fixture = _ReleaseFixture.create();
      addTearDown(fixture.dispose);
      fixture.replace(
        'packages/tirtc_flutter/pubspec.yaml',
        'version: 2.5.0',
        'version: 2.4.1',
      );

      expect(
        fixture.check().failures.join('\n'),
        contains('Resolved package metadata drift'),
      );
    });

    test('rejects Android and iOS native declaration drift', () {
      final fixture = _ReleaseFixture.create();
      addTearDown(fixture.dispose);
      fixture.replace(
        'packages/tirtc_flutter/ios/tirtc_flutter.podspec',
        "'TiRTC', '2.5.0'",
        "'TiRTC', '2.4.1'",
      );

      expect(
        fixture.check().failures.join('\n'),
        contains('Package Android/iOS native dependency drift'),
      );
    });

    test('rejects stale iOS Podfile.lock identities', () {
      final fixture = _ReleaseFixture.create();
      addTearDown(fixture.dispose);
      fixture.replace('ios/Podfile.lock', '2.5.0', '2.3.1');
      fixture.replace('ios/Podfile.lock', '2.5.0', '2.3.1');

      final failures = fixture.check().failures.join('\n');
      expect(failures, contains('iOS resolved TiRTC pod drift'));
      expect(failures, contains('iOS plugin TiRTC constraint drift'));
    });

    test('rejects stale checklist build and platform identifiers', () {
      final fixture = _ReleaseFixture.create();
      addTearDown(fixture.dispose);
      const path = 'docs/release-checklist.md';
      fixture.replace(path, '1.0.0+1', '1.0.0+0');
      fixture.replace(path, 'chat.xiaotai.app', 'old.android.app');
      fixture.replace(path, 'chat.xiaotai.app', 'old.ios.app');

      final failures = fixture.check().failures.join('\n');
      expect(failures, contains('Release checklist App 版本 drift'));
      expect(
        failures,
        contains('Release checklist Android applicationId drift'),
      );
      expect(failures, contains('Release checklist iOS Bundle ID drift'));
    });

    test('rejects stale current release facts', () {
      final fixture = _ReleaseFixture.create();
      addTearDown(fixture.dispose);
      fixture.replace(
        'docs/release-checklist.md',
        '| TiRTC Flutter SDK | `2.5.0` |',
        '| TiRTC Flutter SDK | `2.3.1` |',
      );

      expect(
        fixture.check().failures.join('\n'),
        contains('Release checklist Flutter identity drift'),
      );
    });

    test(
      'accepts a Gradle redirected dependency when selected version matches',
      () {
        final fixture = _ReleaseFixture.create();
        addTearDown(fixture.dispose);
        final report = fixture.write(
          'build/android-tirtc-dependency.txt',
          'com.tange.ai:tirtc:2.3.1 -> 2.5.0\n\\--- releaseRuntimeClasspath\n',
        );

        expect(fixture.check(androidReport: report).failures, isEmpty);
      },
    );

    for (final entry in {
      'failed resolution':
          'com.tange.ai:tirtc:2.5.0 FAILED\n\\--- releaseRuntimeClasspath',
      'late failure':
          'com.tange.ai:tirtc:2.5.0\ncom.tange.ai:tirtc:2.3.1 -> 2.5.0 FAILED\n\\--- releaseRuntimeClasspath',
      'debug configuration':
          'com.tange.ai:tirtc:2.5.0\n\\--- debugRuntimeClasspath',
      'missing configuration': 'com.tange.ai:tirtc:2.5.0',
      'conflicting versions':
          'com.tange.ai:tirtc:2.5.0\ncom.tange.ai:tirtc:2.4.1\n\\--- releaseRuntimeClasspath',
    }.entries) {
      test('rejects Android report with ${entry.key}', () {
        final fixture = _ReleaseFixture.create();
        addTearDown(fixture.dispose);
        final report = fixture.write(
          'build/android-tirtc-dependency.txt',
          entry.value,
        );
        final result = fixture.check(androidReport: report);
        expect(result.passed, isFalse);
        expect(result.facts['android_dependency_report'], 'unverified');
      });
    }

    test('rejects Android resolved dependency drift', () {
      final fixture = _ReleaseFixture.create();
      addTearDown(fixture.dispose);
      final report = fixture.write(
        'build/android-tirtc-dependency.txt',
        'com.tange.ai:tirtc:2.4.1\n\\--- releaseRuntimeClasspath\n',
      );

      expect(
        fixture.check(androidReport: report).failures.join('\n'),
        contains(
          'Android resolved TiRTC dependency drift: expected=2.5.0 actual=2.4.1',
        ),
      );
    });
  });
}

final class _ReleaseFixture {
  _ReleaseFixture._(this.root);

  final Directory root;

  static _ReleaseFixture create() {
    final fixture = _ReleaseFixture._(
      Directory.systemTemp.createTempSync('thingconnect-release-check-'),
    );
    fixture
      ..write('pubspec.yaml', '''
name: fixture
version: 1.0.0+1
dependencies:
  tirtc_flutter: 2.5.0
flutter:
  assets:
    - config/app_config.json
''')
      ..write('pubspec.lock', '''
packages:
  tirtc_flutter:
    dependency: "direct main"
    description:
      name: tirtc_flutter
    source: hosted
    version: "2.5.0"
''')
      ..write(
        '.dart_tool/package_config.json',
        jsonEncode(<String, Object?>{
          'configVersion': 2,
          'packages': <Object?>[
            <String, Object?>{
              'name': 'tirtc_flutter',
              'rootUri': '../packages/tirtc_flutter',
              'packageUri': 'lib/',
              'languageVersion': '3.1',
            },
          ],
        }),
      )
      ..write(
        'packages/tirtc_flutter/pubspec.yaml',
        'name: tirtc_flutter\nversion: 2.5.0\n',
      )
      ..write(
        'packages/tirtc_flutter/android/build.gradle',
        'def defaultTiRtcAndroidVersion = "2.5.0"\n',
      )
      ..write(
        'packages/tirtc_flutter/ios/tirtc_flutter.podspec',
        "s.dependency 'TiRTC', '2.5.0'\n",
      )
      ..write('ios/Podfile.lock', '''
PODS:
  - TiRTC (2.5.0)
  - tirtc_flutter (1.0.0):
    - Flutter
    - TiRTC (= 2.5.0)
''')
      ..write('docs/release-checklist.md', '''
| 项目 | 固定值 |
|---|---|
| App 版本 | `1.0.0+1` |
| Android applicationId | `chat.xiaotai.app` |
| iOS Bundle ID | `chat.xiaotai.app` |
| TiRTC Flutter SDK | `2.5.0` |
| TiRTC Android native SDK | `2.5.0` |
| TiRTC iOS native SDK | `2.5.0` |
''')
      ..write(
        'config/app_config.json',
        '{"apiBaseUrl":"https://example.test","httpLogEnabled":false}',
      )
      ..write('android/app/build.gradle.kts', '''
namespace = "chat.xiaotai.app"
applicationId = "chat.xiaotai.app"
minSdk = 24
''')
      ..write(
        'android/app/src/main/AndroidManifest.xml',
        'android:label="@string/app_name"',
      )
      ..write(
        'android/app/src/main/res/values/strings.xml',
        '<string name="app_name">XiaoTai</string>',
      )
      ..write(
        'android/app/src/main/res/values-zh/strings.xml',
        '<string name="app_name">探鸽小钛</string>',
      )
      ..write(
        'ios/Runner/en.lproj/InfoPlist.strings',
        '"CFBundleName" = "XiaoTai"; "CFBundleDisplayName" = "XiaoTai";',
      )
      ..write(
        'ios/Runner/zh.lproj/InfoPlist.strings',
        '"CFBundleName" = "探鸽小钛"; "CFBundleDisplayName" = "探鸽小钛";',
      )
      ..write('ios/Podfile', "platform :ios, '13.0'\n")
      ..write(
        'ios/Runner/Info.plist',
        '<key>NSMicrophoneUsageDescription</key>\n',
      )
      ..write('.github/workflows/flutter_ci.yml', '''
jobs:
  build:
    steps:
      - run: flutter build apk --release
      - run: flutter build ios --release --no-codesign
''')
      ..write('lib/main.dart', 'void main() {}\n');
    return fixture;
  }

  ReleaseCheckResult check({File? androidReport}) {
    return ReleaseChecker(
      projectRoot: root,
      androidDependencyReport: androidReport,
    ).run();
  }

  File write(String relativePath, String contents) {
    final file = File(_path(relativePath));
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(contents);
    return file;
  }

  void replace(String relativePath, String from, String to) {
    final file = File(_path(relativePath));
    final source = file.readAsStringSync();
    expect(source, contains(from), reason: 'fixture mutation source missing');
    file.writeAsStringSync(source.replaceFirst(from, to));
  }

  void dispose() {
    if (root.existsSync()) {
      root.deleteSync(recursive: true);
    }
  }

  String _path(String relativePath) {
    return '${root.path}${Platform.pathSeparator}$relativePath';
  }
}
