import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/features/devices/recognition_gallery.dart';

void main() {
  testWidgets(
    'gallery loads only the requested item and evicts it on access change',
    (tester) async {
      final calls = <String>[];
      late Completer<void> decoded;
      Widget page(bool view) => MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: RecognitionGallery(
              record: '/demo',
              images: [
                for (final seq in [4, 1, 3, 2])
                  {
                    'media_id': seq,
                    'seq': seq,
                    'available': seq != 3,
                    'width': 960,
                    'height': 640,
                    'file_bytes': 2000,
                  },
              ],
              canView: view,
              canDownload: true,
              busy: false,
              transfer: (item, {preview = false, thumbnail}) async {
                calls.add('${item['seq']}:$preview');
                if (thumbnail != null) {
                  final asset = await rootBundle.load(
                    'assets/wechat/xiaotai-green-small.png',
                  );
                  await thumbnail(asset.buffer.asUint8List());
                  decoded.complete();
                }
              },
            ),
          ),
        ),
      );
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      for (final width in [320.0, 375.0, 430.0]) {
        tester.view.physicalSize = Size(width, 640);
        await tester.pumpWidget(page(true));
        await tester.pumpAndSettle();
        expect(
          tester.getCenter(find.text('#1')).dy,
          tester.getCenter(find.text('#3')).dy,
        );
        expect(
          tester.getCenter(find.text('#4')).dy,
          greaterThan(tester.getCenter(find.text('#1')).dy),
        );
        expect(tester.takeException(), isNull);
      }
      expect(calls, isEmpty);
      await tester.tap(find.text('#3'));
      expect(calls, isEmpty);
      await tester.runAsync(() async {
        decoded = Completer<void>();
        await tester.tap(find.text('#2'));
        await decoded.future.timeout(const Duration(seconds: 5));
      });
      await tester.pumpAndSettle();
      expect(calls, ['2:true']);
      expect(find.byType(RawImage), findsOneWidget);
      await tester.pumpWidget(page(false));
      await tester.pumpAndSettle();
      expect(find.byType(RawImage), findsNothing);
      await tester.tap(find.text('#2'));
      expect(calls, ['2:true']);
      await tester.tap(find.text('原图').first);
      expect(calls, ['2:true', '1:false']);
    },
  );
}
