import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lumiai/ai.dart';
import 'support/fake_secret_store.dart';
import 'package:lumiai/main.dart';

// Pixel proof for the privacy UI, relay builds only:
//   flutter test test/dialog_proof_test.dart --update-goldens \
//     --dart-define=PROXY_URL=http://127.0.0.1:8931 \
//     --dart-define=PROXY_CODE=fixture-proxy-code
// Renders with a real Arabic font so glyphs (not Ahem boxes) are captured.
Future<void> loadArabicFont() async {
  final bytes = await File('/tmp/NotoNaskh.ttf').readAsBytes();
  final loader = FontLoader('NotoNaskh')
    ..addFont(Future.value(ByteData.view(bytes.buffer)));
  await loader.load();
}

// Mirrors LumiApp's root builder: Arabic runs the whole tree RTL.
Widget themed(Widget child) => MaterialApp(
      theme: ThemeData(fontFamily: 'NotoNaskh'),
      builder: (c, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: child,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('dialog proof shots', (tester) async {
    // Real font bytes need the real event loop, not the fake-async test zone.
    await tester.runAsync(() async => loadArabicFont());
    await tester.binding.setSurfaceSize(const Size(392, 848));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    // BEFORE: the previous disclosure wording (Gemini listed first).
    await tester.pumpWidget(
      themed(
        Scaffold(
          body: Center(
            child: AlertDialog(
              title: const Text('خصوصية بياناتك'),
              content: const SingleChildScrollView(
                child: Text(
                  'قبل أول رسالة، وضّح لك وين تروح بياناتك. سحاب يمرّر رسائلك عبر خادم خاص إلى مزوّدين مجانيين:\n\n'
                  '• Google Gemini (الخطة المجانية): قد تستخدم Google ما ترسله وما تولّده لتطوير منتجاتها، وقد يقرأ مراجعون بشريون المحتوى بعد فصله عن حسابك. لا ترسل معلومات شخصية أو سرية.\n\n'
                  '• Cloudflare Workers AI (احتياطي): لا يحتفظ بالمحتوى ولا يستخدمه للتدريب.\n\n'
                  'بالضغط على "أوافق" تقرّ بأنك قرأت هذا وفهمته.',
                ),
              ),
              actions: [
                TextButton(onPressed: () {}, child: const Text('ليس الآن')),
                FilledButton(onPressed: () {}, child: const Text('أوافق')),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(AlertDialog),
      matchesGoldenFile('goldens/disclosure_before.png'),
    );

    // AFTER: the real app gate, first send -> Cloudflare-first disclosure.
    SharedPreferences.setMockInitialValues({});
    Settings.secretStore = FakeSecretStore();
    final client = MockClient((req) async => http.Response(
        '{"candidates":[{"content":{"parts":[{"text":"تم"}]}}]}', 200,
        headers: {'content-type': 'application/json; charset=utf-8'}));
    final s = await Settings.load();
    await tester.pumpWidget(
      themed(ChatPage(
          s: s,
          onChanged: () {},
          replyWith: (s, msgs, [optIn = false]) =>
              AiClient(s, post: client.post)
                  .reply(msgs, geminiOptIn: optIn ?? false),
        )),
    );
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'اختبار');
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 90));
    }
    expect(find.text('خصوصية بياناتك'), findsOneWidget);
    await expectLater(
      find.byType(AlertDialog),
      matchesGoldenFile('goldens/disclosure_after.png'),
    );

    // Accept disclosure, attach an image, send -> per-request Gemini opt-in.
    await tester.tap(find.text('أوافق'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 90));
    }
    // Rebuild with an attachment injector now that the gate is passed.
    await tester.pumpWidget(
      themed(ChatPage(
          s: s,
          onChanged: () {},
          pickAttachments: () async =>
              [Attachment('a.png', 'image/png', Uint8List.fromList([1, 2, 3]))],
          replyWith: (s, msgs, [optIn = false]) =>
              AiClient(s, post: client.post)
                  .reply(msgs, geminiOptIn: optIn ?? false),
        )),
    );
    await tester.pump();
    await tester.tap(find.byIcon(Icons.add_rounded));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 90));
    }
    await tester.enterText(find.byType(TextField), 'وش هذي الصورة');
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 90));
    }
    expect(find.text('إرسال عبر Google Gemini؟'), findsOneWidget);
    await expectLater(
      find.byType(AlertDialog),
      matchesGoldenFile('goldens/optin_dialog.png'),
    );
  }, skip: !const bool.fromEnvironment('RUN_LUMI_VISUAL_PROOFS')
      ? 'set RUN_LUMI_VISUAL_PROOFS=true and use --update-goldens after visual copy changes'
      : kProxyUrl.isEmpty || kProxyCode.isEmpty
      ? 'requires --dart-define=PROXY_URL=<relay URL> and --dart-define=PROXY_CODE=<test code>'
      : !File('/tmp/NotoNaskh.ttf').existsSync()
      ? 'requires /tmp/NotoNaskh.ttf for Arabic golden captures'
      : false);
}
