import 'package:ace_music_player/app.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final size in [
    const Size(1180, 740),
    const Size(920, 620),
    const Size(390, 844),
  ]) {
    testWidgets('App shell renders at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const ProviderScope(child: AceMusicPlayerApp()));
      expect(find.text('全部音乐'), findsWidgets);
      expect(find.text('文件夹'), findsOneWidget);
      expect(find.text('歌词'), findsOneWidget);
      expect(find.text('壁纸设置'), findsOneWidget);
      expect(find.text('选择音乐文件夹'), findsOneWidget);
      expect(find.text('暂无播放曲目'), findsOneWidget);
      expect(
        Theme.of(tester.element(find.byType(Scaffold))).brightness,
        Brightness.dark,
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('歌词').last);
      await tester.pumpAndSettle();
      expect(find.text('歌词，即将开启'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
