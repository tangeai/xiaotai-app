import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/ui/app_confirm_dialog.dart';

void main() {
  for (final scale in [1.0, 1.6]) {
    for (final destructive in [false, true]) {
      final label = destructive ? '解除绑定' : '退出登录';
      testWidgets('$label equal actions at 320 and scale $scale', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 568);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: const Scaffold(body: Text('QA')),
          ),
        );
        final result = showAppConfirmDialog(
          tester.element(find.text('QA')),
          title: destructive ? '解除绑定' : '确定退出登录',
          message: destructive ? '确定解除设备绑定吗？' : '设备绑定和已保存的设置会保留。',
          confirmLabel: label,
          destructive: destructive,
        );
        await tester.pumpAndSettle();
        final title = find.text(destructive ? '解除绑定' : '确定退出登录').first;
        expect(Focus.of(tester.element(title)).hasPrimaryFocus, isTrue);
        expect(tester.getCenter(find.byType(AlertDialog)).dx, closeTo(160, 1));
        final confirm = find.byType(FilledButton);
        final cancel = find.byType(OutlinedButton);
        final area = tester.getRect(confirm);
        expect(area.width, tester.getSize(cancel).width);
        expect(area.height, greaterThanOrEqualTo(44));
        expect(tester.getSize(cancel).height, greaterThanOrEqualTo(44));
        final text = find.descendant(of: confirm, matching: find.text(label));
        final paragraph = tester.renderObject<RenderParagraph>(text);
        final lines = paragraph.getBoxesForSelection(
          TextSelection(baseOffset: 0, extentOffset: label.length),
        );
        if (scale == 1) {
          expect(lines.map((box) => box.top).toSet(), hasLength(1));
        }
        expect(paragraph.didExceedMaxLines, isFalse);
        expect(area.contains(tester.getCenter(text)), isTrue);
        final material = tester.widget<Material>(
          find.descendant(of: confirm, matching: find.byType(Material)).first,
        );
        expect(material.color, destructive ? Colors.white : AppColors.primary);
        if (destructive) expect(material.textStyle!.color, AppColors.danger);
        expect(tester.takeException(), isNull);
        await tester.tap(cancel);
        await tester.pumpAndSettle();
        expect(await result, isFalse);
      });
    }
  }
}
