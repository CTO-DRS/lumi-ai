import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lumiai/ai.dart';
import 'package:lumiai/cognitive/cognitive.dart';
import 'package:lumiai/main.dart';

import 'support/fake_secret_store.dart';

void main() {
  setUp(() {
    Settings.secretStore = FakeSecretStore();
    SharedPreferences.setMockInitialValues({});
  });

  Future<List<String>> pumpChat(WidgetTester tester, String lang) async {
    final systems = <String>[];
    await tester.binding.setSurfaceSize(const Size(392, 848));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: ChatPage(
          s: Settings(apiKey: 'synthetic-test-only', lang: lang),
          onChanged: () {},
          cognitiveCoreFor: (s) => LumiCognitiveCore.forClient(
            AiClient(
              s,
              post: (uri, {headers, body, encoding}) async {
                final j = jsonDecode(body as String) as Map<String, dynamic>;
                systems.add(
                  j['system_instruction']['parts'].single['text'] as String,
                );
                return http.Response(
                  jsonEncode({
                    'candidates': [
                      {
                        'content': {
                          'parts': [
                            {'text': 'Done ${systems.length}'},
                          ],
                        },
                      },
                    ],
                  }),
                  200,
                  headers: {'content-type': 'application/json; charset=utf-8'},
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    return systems;
  }

  // The mascot animates continuously, so pumpAndSettle never settles; pump
  // a fixed run of frames instead, as the other widget tests do.
  Future<void> frames(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> sendText(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('Auto is the default and routes each message', (tester) async {
    final systems = await pumpChat(tester, 'en');
    expect(find.byKey(const ValueKey('lumi-mode-selector')), findsOneWidget);
    expect(find.text('Auto'), findsOneWidget);
    await sendText(tester, 'Write a python function that sorts a list');
    expect(systems.single, contains('LUMI ENGINEER'));
    expect(find.text('Auto · Engineer'), findsOneWidget);
  });

  testWidgets('a manually chosen mode overrides routing', (tester) async {
    final systems = await pumpChat(tester, 'ar');
    expect(find.text('تلقائي'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('lumi-mode-selector')));
    await frames(tester);
    expect(find.text('استراتيجية'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('lumi-mode-verify')));
    await frames(tester);
    expect(find.text('تحقق'), findsOneWidget);
    await sendText(tester, 'هلا');
    expect(systems.single, contains('LUMI VERIFY'));
    expect(find.text('تحقق'), findsOneWidget);
  });
}
