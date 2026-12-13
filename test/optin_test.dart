import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lumiai/ai.dart';
import 'support/fake_secret_store.dart';
import 'package:lumiai/main.dart';

// Per-request Gemini opt-in, relay builds only:
//   flutter test test/optin_test.dart \
//     --dart-define=PROXY_URL=http://127.0.0.1:8931 \
//     --dart-define=PROXY_CODE=fixture-proxy-code
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeSecretStore fakeSecrets;
  setUp(() {
    fakeSecrets = FakeSecretStore();
    Settings.secretStore = fakeSecrets;
  });

  group(
    'relay-only privacy and Gemini opt-in flows',
    () {
      http.Response okReply() => http.Response(
            jsonEncode({
              'candidates': [
                {
                  'content': {
                    'parts': [
                      {'text': 'تم'},
                    ],
                  },
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );

      Future<Settings> proxiedSettings() async {
        SharedPreferences.setMockInitialValues({'providerDisclosureV2': true});
        final s = await Settings.load();
        expect(s.proxied, true);
        return s;
      }

      test('proxy access code persists separately from direct API keys', () async {
        if (kProxyUrl.isEmpty) return;
        SharedPreferences.setMockInitialValues({});
        final s = await Settings.load();
        s.apiKey = 'fixture-relay-access-code';
        await s.save();
        final again = await Settings.load();
        expect(again.apiKey, 'fixture-relay-access-code');
        expect(again.proxied, true);
        final prefs = await SharedPreferences.getInstance();
        expect(fakeSecrets.values['accessCode'], 'fixture-relay-access-code');
        expect(prefs.getString('accessCode'), isNull);
        expect(prefs.getString('apiKey'), isNull);
      });

      test('client sends the opt-in header only when the request opted in', () async {
        if (kProxyUrl.isEmpty) return;
        final seen = <String?>{};
        final client = MockClient((req) async {
          seen.add(req.headers['x-gemini-opt-in']);
          return okReply();
        });
        final s = await proxiedSettings();
        await AiClient(s, post: client.post).reply([Msg(true, 'hi')]);
        await AiClient(s, post: client.post)
            .reply([Msg(true, 'hi')], geminiOptIn: true);
        expect(seen, {null, 'true'});
      });

      testWidgets('image send asks for one-time Gemini opt-in; decline keeps draft',
          (tester) async {
        if (kProxyUrl.isEmpty) return;
        var calls = 0;
        final client = MockClient((req) async {
          calls++;
          return okReply();
        });
        final s = await proxiedSettings();
        await tester.binding.setSurfaceSize(const Size(392, 848));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          MaterialApp(
            home: ChatPage(
              s: s,
              onChanged: () {},
              pickAttachments: () async =>
                  [Attachment('a.png', 'image/png', Uint8List.fromList([1, 2, 3]))],
              replyWith: (s, msgs, [optIn = false]) => AiClient(s, post: client.post).reply(msgs, geminiOptIn: optIn ?? false),
            ),
          ),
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
        // The opt-in gate opened and nothing was sent.
        expect(find.text('إرسال عبر Google Gemini؟'), findsOneWidget);
        expect(calls, 0);

        // Decline: no request, the draft stays in the composer.
        await tester.tap(find.text('إلغاء'));
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 90));
        }
        expect(calls, 0);
        expect(find.text('a.png'), findsWidgets);
        final field = tester.widget<TextField>(find.byType(TextField));
        expect(field.controller!.text, 'وش هذي الصورة');
      });

      testWidgets('PDF attachments go through the same one-time opt-in gate',
          (tester) async {
        if (kProxyUrl.isEmpty) return;
        var calls = 0;
        final client = MockClient((req) async {
          calls++;
          return okReply();
        });
        final s = await proxiedSettings();
        await tester.binding.setSurfaceSize(const Size(392, 848));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          MaterialApp(
            home: ChatPage(
              s: s,
              onChanged: () {},
              pickAttachments: () async => [
                Attachment('r.pdf', 'application/pdf', Uint8List.fromList([1]))
              ],
              replyWith: (s, msgs, [optIn = false]) =>
                  AiClient(s, post: client.post)
                      .reply(msgs, geminiOptIn: optIn ?? false),
            ),
          ),
        );
        await tester.pump();
        await tester.tap(find.byIcon(Icons.add_rounded));
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 90));
        }
        await tester.enterText(find.byType(TextField), 'لخّص الملف');
        await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 90));
        }
        expect(find.text('إرسال عبر Google Gemini؟'), findsOneWidget);
        expect(calls, 0);
      });

      testWidgets('accepting the attachment opt-in sends with the header',
          (tester) async {
        if (kProxyUrl.isEmpty) return;
        final seen = <String?>[];
        final client = MockClient((req) async {
          seen.add(req.headers['x-gemini-opt-in']);
          return okReply();
        });
        final s = await proxiedSettings();
        await tester.binding.setSurfaceSize(const Size(392, 848));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          MaterialApp(
            home: ChatPage(
              s: s,
              onChanged: () {},
              pickAttachments: () async =>
                  [Attachment('a.png', 'image/png', Uint8List.fromList([1]))],
              replyWith: (s, msgs, [optIn = false]) => AiClient(s, post: client.post).reply(msgs, geminiOptIn: optIn ?? false),
            ),
          ),
        );
        await tester.pump();

        await tester.tap(find.byIcon(Icons.add_rounded));
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 90));
        }
        await tester.enterText(find.byType(TextField), 'اقرأها');
        await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 90));
        }
        await tester.tap(find.text('إرسال مرة واحدة'));
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 90));
        }
        expect(seen, ['true']);
      });

      testWidgets('plain text send never shows the opt-in dialog and stays private',
          (tester) async {
        if (kProxyUrl.isEmpty) return;
        final seen = <String?>[];
        final client = MockClient((req) async {
          seen.add(req.headers['x-gemini-opt-in']);
          return okReply();
        });
        final s = await proxiedSettings();
        await tester.binding.setSurfaceSize(const Size(392, 848));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          MaterialApp(
            home: ChatPage(
              s: s,
              onChanged: () {},
              replyWith: (s, msgs, [optIn = false]) => AiClient(s, post: client.post).reply(msgs, geminiOptIn: optIn ?? false),
            ),
          ),
        );
        await tester.pump();

        await tester.enterText(find.byType(TextField), 'سؤال نصي');
        await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 90));
        }
        expect(find.text('إرسال عبر Google Gemini؟'), findsNothing);
        expect(seen, [null]);
      });

      testWidgets('free:text offers a one-time Gemini retry; accept resends opted in',
          (tester) async {
        if (kProxyUrl.isEmpty) return;
        final seen = <String?>[];
        var calls = 0;
        final client = MockClient((req) async {
          calls++;
          seen.add(req.headers['x-gemini-opt-in']);
          if (calls == 1) {
            return http.Response(
              jsonEncode({'error': 'free_capacity', 'needs': 'text'}),
              503,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }
          return okReply();
        });
        final s = await proxiedSettings();
        await tester.binding.setSurfaceSize(const Size(392, 848));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          MaterialApp(
            home: ChatPage(
              s: s,
              onChanged: () {},
              replyWith: (s, msgs, [optIn = false]) => AiClient(s, post: client.post).reply(msgs, geminiOptIn: optIn ?? false),
            ),
          ),
        );
        await tester.pump();

        await tester.enterText(find.byType(TextField), 'جرّب');
        await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 90));
        }
        expect(find.text('الخيارات المجانية ممتلئة'), findsOneWidget);
        await tester.tap(find.text('إرسال مرة واحدة'));
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 90));
        }
        expect(calls, 2);
        expect(seen, [null, 'true']);
      });

      testWidgets('declining the free retry keeps the draft and does not resend',
          (tester) async {
        if (kProxyUrl.isEmpty) return;
        var calls = 0;
        final client = MockClient((req) async {
          calls++;
          return http.Response(
            jsonEncode({'error': 'free_capacity', 'needs': 'text'}),
            503,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        });
        final s = await proxiedSettings();
        await tester.binding.setSurfaceSize(const Size(392, 848));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          MaterialApp(
            home: ChatPage(
              s: s,
              onChanged: () {},
              replyWith: (s, msgs, [optIn = false]) => AiClient(s, post: client.post).reply(msgs, geminiOptIn: optIn ?? false),
            ),
          ),
        );
        await tester.pump();

        await tester.enterText(find.byType(TextField), 'رسالة محفوظة');
        await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 90));
        }
        await tester.tap(find.text('إلغاء'));
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 90));
        }
        expect(calls, 1);
        final field = tester.widget<TextField>(find.byType(TextField));
        expect(field.controller!.text, 'رسالة محفوظة');
      });
    },
    skip: kProxyUrl.isEmpty || kProxyCode.isEmpty
        ? 'requires --dart-define=PROXY_URL=<relay URL> and --dart-define=PROXY_CODE=<test code>'
        : false,
  );
}
