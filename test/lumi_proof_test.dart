import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lumiai/ai.dart';
import 'support/fake_secret_store.dart';
import 'package:lumiai/lumi_motion.dart';
import 'package:lumiai/main.dart';

void main() {
  setUp(() {
    Settings.secretStore = FakeSecretStore();
    SharedPreferences.setMockInitialValues({});
  });
  const phase = String.fromEnvironment('LUMI_PROOF', defaultValue: 'after');
  testWidgets('renders the LUMI welcome as a phone-sized proof', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(392, 848));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.runAsync(() async {
      final font = FontLoader('LumiProofArabic')
        ..addFont(
          File('/tmp/NotoNaskh.ttf').readAsBytes().then(ByteData.sublistView),
        );
      final latin = FontLoader('LumiProofLatin')
        ..addFont(
          File('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf')
              .readAsBytes()
              .then(ByteData.sublistView),
        );
      final icons = FontLoader('MaterialIcons')
        ..addFont(
          File(
            '${Platform.environment['HOME']}/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
          ).readAsBytes().then(ByteData.sublistView),
        );
      await icons.load();
      await font.load();
      await latin.load();
    });
    final capture = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: capture,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          builder: (context, child) =>
              Directionality(textDirection: TextDirection.rtl, child: child!),
          theme: ThemeData(
            colorSchemeSeed: const Color(0xFF1F9BEA),
            scaffoldBackgroundColor: Colors.white,
            fontFamily: 'LumiProofArabic',
            fontFamilyFallback: const ['LumiProofLatin'],
          ),
          home: ChatPage(
            s: Settings(lang: 'ar'),
            onChanged: () {},
          ),
        ),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(ChatPage), findsOneWidget);
    if (kLumiVisualPreview) {
      Future<void> captureState(String state) async {
        final boundary =
            capture.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1.5);
          final data = (await image.toByteData(
            format: ui.ImageByteFormat.png,
          ))!;
          await File('/downloads/lumi-motion-$state.png')
              .writeAsBytes(data.buffer.asUint8List());
          image.dispose();
        });
      }

      expect(find.byKey(const ValueKey('lumi-clip-greeting')), findsOneWidget);
      await captureState('greeting');
      await tester.enterText(find.byType(TextField), 'هلا لومي');
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byKey(const ValueKey('lumi-clip-attentive')), findsOneWidget);
      await captureState('welcome-attentive');
      await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 760));
      expect(find.byKey(const ValueKey('lumi-clip-thinking')), findsOneWidget);
      Future<void> loadFrames(int count) async {
        for (var i = 0; i < count; i++) {
          await tester.runAsync(
            () async => Future<void>.delayed(const Duration(milliseconds: 45)),
          );
          await tester.pump(const Duration(milliseconds: 80));
        }
      }

      Future<Uint8List> shot() async {
        final b =
            capture.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final r = await tester.runAsync<Uint8List>(() async {
          final image = await b.toImage(pixelRatio: 1.0);
          final data = (await image.toByteData(
            format: ui.ImageByteFormat.png,
          ))!;
          image.dispose();
          return data.buffer.asUint8List();
        });
        return r!;
      }

      await loadFrames(5);
      await captureState('thinking-a');
      final thinkA = await shot();
      await loadFrames(4);
      await captureState('thinking-b');
      final thinkB = await shot();
      expect(
        thinkA,
        isNot(equals(thinkB)),
        reason: 'the thinking clip must actually advance',
      );
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.byKey(const ValueKey('lumi-clip-writing')), findsOneWidget);
      await loadFrames(7);
      await captureState('writing');
      await tester.pump(const Duration(milliseconds: 2600));
      expect(find.byKey(const ValueKey('lumi-clip-ready')), findsOneWidget);
      await loadFrames(15);
      await captureState('ready');
      await tester.pump(const Duration(milliseconds: 2500));
      expect(find.byKey(const ValueKey('lumi-clip-idle')), findsOneWidget);
      expect(find.textContaining('رد تجريبي محفوظ على الجهاز'), findsOneWidget);
      await captureState('reply');
      await tester.enterText(find.byType(TextField), 'مسودة ثانية');
      await loadFrames(5);
      expect(find.byKey(const ValueKey('lumi-clip-attentive')), findsOneWidget);
      await captureState('attentive');
      await tester.enterText(find.byType(TextField), '');
      await tester.pump();
      expect(find.byKey(const ValueKey('lumi-clip-idle')), findsOneWidget);
      final header = find.byKey(const ValueKey('lumi-pinned-header'));
      final list = find.byKey(const ValueKey('lumi-chat-list'));
      expect(
        tester.getRect(header).bottom,
        lessThanOrEqualTo(tester.getRect(list).top),
      );
      for (var i = 1; i <= 6; i++) {
        await tester.enterText(find.byType(TextField), 'رسالة تجريبية رقم $i');
        await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1750));
        await tester.pump(const Duration(milliseconds: 900));
        await tester.pump(const Duration(milliseconds: 320));
      }
      final scrollable = find
          .descendant(of: list, matching: find.byType(Scrollable))
          .first;
      final position = tester.state<ScrollableState>(scrollable).position;
      final anchor = tester.getTopLeft(header);
      final from = position.pixels;
      await tester.drag(list, const Offset(0, 565));
      await tester.pump(const Duration(milliseconds: 370));
      expect(position.pixels, lessThan(from));
      expect(tester.getTopLeft(header), anchor);
      expect(
        tester.getRect(header).bottom,
        lessThanOrEqualTo(tester.getRect(list).top),
      );
      await loadFrames(6);
      await captureState('pinned-scroll');
      return;
    }
    final boundary =
        capture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1.5);
      final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      await File('/downloads/lumi-mascot-$phase.png')
          .writeAsBytes(data.buffer.asUint8List());
      image.dispose();
    });
  }, skip: !File('/tmp/NotoNaskh.ttf').existsSync() ||
      !File('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf').existsSync() ||
      !File('${Platform.environment['HOME']}/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf').existsSync());

  testWidgets('every authored state clip renders and animates', (tester) async {
    for (final clip in const [
      LumiClip.processing,
      LumiClip.sleeping,
      LumiClip.error,
      LumiClip.idle,
      LumiClip.attentive,
      LumiClip.ready,
    ]) {
      final host = ValueKey('host-${clip.name}');
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'LumiProofArabic'),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: Center(
                child: RepaintBoundary(
                  key: host,
                  child: LumiMotion(clip: clip, arabic: true),
                ),
              ),
            ),
          ),
        ),
      );
      Future<Uint8List> snap() async {
        final b =
            tester.element(find.byKey(host)).findRenderObject()!
                as RenderRepaintBoundary;
        final r = await tester.runAsync<Uint8List>(() async {
          final image = await b.toImage(pixelRatio: 1.0);
          final data = (await image.toByteData(
            format: ui.ImageByteFormat.png,
          ))!;
          image.dispose();
          return data.buffer.asUint8List();
        });
        return r!;
      }

      for (var i = 0; i < 8; i++) {
        await tester.runAsync(
          () async => Future<void>.delayed(const Duration(milliseconds: 45)),
        );
        await tester.pump(const Duration(milliseconds: 80));
      }
      expect(find.byKey(ValueKey('lumi-clip-${clip.name}')), findsOneWidget);
      var animated = false;
      var prev = await snap();
      for (var attempt = 0; attempt < 8 && !animated; attempt++) {
        for (var i = 0; i < 3; i++) {
          await tester.runAsync(
            () async => Future<void>.delayed(const Duration(milliseconds: 45)),
          );
          await tester.pump(const Duration(milliseconds: 90));
        }
        final next = await snap();
        animated = next != prev;
        prev = next;
      }
      expect(
        animated,
        isTrue,
        reason: '${clip.name} must animate, not sit as a static pose',
      );
      await tester.runAsync(() async {
        final image =
            await (tester.element(find.byKey(host)).findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage(pixelRatio: 1.5);
        final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        await File('/downloads/lumi-motion-${clip.name}-solo.png')
            .writeAsBytes(data.buffer.asUint8List());
        image.dispose();
      });
    }
  }, skip: !File('/tmp/NotoNaskh.ttf').existsSync() ||
      !File('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf').existsSync() ||
      !File('${Platform.environment['HOME']}/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf').existsSync());
}
