import 'dart:async';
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

final pdf = Uint8List.fromList(utf8.encode('%PDF-1.4\nsynthetic fixture\n%%EOF'));
final png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jHIYAAAAASUVORK5CYII=');

Future<void> start(WidgetTester tester, Settings settings, ReplyWith reply) async {
  await tester.binding.setSurfaceSize(const Size(392, 848));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(home: ChatPage(
    s: settings, onChanged: () {}, replyWith: reply,
    pickAttachments: () async => [
      Attachment('sales.pdf', 'application/pdf', pdf),
      Attachment('sample.png', 'image/png', png),
      Attachment('notes.txt', 'text/plain', Uint8List.fromList(utf8.encode('synthetic note'))),
    ],
  )));
  await tester.pump();
}

final composer = find.byType(TextField);
final send = find.byIcon(Icons.arrow_upward_rounded);

Future<void> pumpFrames(WidgetTester tester, {int count = 6}) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late FakeSecretStore fakeSecrets;
  setUp(() {
    fakeSecrets = FakeSecretStore();
    Settings.secretStore = fakeSecrets;
    SharedPreferences.setMockInitialValues({});
  });
  testWidgets('composer sends Arabic plus PDF, PNG and text, then keeps history', (tester) async {
    final calls = <Map<String, dynamic>>[];
    final client = MockClient((req) async {
      expect(req.url.host, 'generativelanguage.googleapis.com');
      expect(req.url.path, '/v1beta/models/gemini-3.5-flash-lite:generateContent');
      expect(req.headers['x-goog-api-key'], 'synthetic-test-only');
      calls.add(jsonDecode(req.body) as Map<String, dynamic>);
      return http.Response(jsonEncode({'candidates': [{'content': {'parts': [{'text': 'ملخص تجريبي ${calls.length}'}]}}]}), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });
    await start(tester, Settings(apiKey: 'synthetic-test-only'), (s, msgs, [bool optIn = false]) => AiClient(s, post: client.post).reply(msgs, geminiOptIn: optIn));
    await tester.tap(find.byIcon(Icons.add_rounded).last);
    await pumpFrames(tester);
    expect(find.text('sales.pdf'), findsWidgets);
    expect(find.text('sample.png'), findsWidgets);
    await tester.enterText(composer, 'لخص المرفقات');
    await tester.tap(send);
    await pumpFrames(tester);
    expect(find.text('ملخص تجريبي 1'), findsOneWidget);
    final parts = ((calls.single['contents'] as List).single['parts'] as List);
    expect(parts.first['text'], contains('لخص المرفقات'));
    expect(parts.first['text'], contains('[File: notes.txt]\nsynthetic note'));
    expect(parts[1]['inline_data']['mime_type'], 'application/pdf');
    expect(base64Decode(parts[1]['inline_data']['data']), pdf);
    expect(parts[2]['inline_data']['mime_type'], 'image/png');
    expect(base64Decode(parts[2]['inline_data']['data']), png);
    await tester.enterText(composer, 'اكتبها بجملة');
    await tester.tap(send);
    await pumpFrames(tester);
    expect(find.text('ملخص تجريبي 2'), findsOneWidget);
    expect((calls.last['contents'] as List).map((r) => r['role']), ['user', 'model', 'user']);
  });

  testWidgets('invalid response restores draft and attachment; retry excludes error', (tester) async {
    var requests = 0;
    final client = MockClient((req) async {
      expect((jsonDecode(req.body)['contents'] as List).length, 1);
      if (++requests == 1) return http.Response('{"candidates":[]}', 200);
      return http.Response('{"candidates":[{"content":{"parts":[{"text":"Recovered"}]}}]}', 200);
    });
    await start(tester, Settings(apiKey: 'synthetic-test-only', lang: 'en'), (s, msgs, [bool optIn = false]) => AiClient(s, post: client.post).reply(msgs, geminiOptIn: optIn));
    await tester.tap(find.byIcon(Icons.add_rounded).last);
    await pumpFrames(tester);
    await tester.enterText(composer, 'Read the fixture');
    await tester.tap(send);
    await pumpFrames(tester);
    expect(find.text('No reply could be displayed. Try again.'), findsOneWidget);
    expect(find.text('Read the fixture'), findsOneWidget);
    expect(find.text('sales.pdf'), findsWidgets);
    await tester.tap(send);
    await pumpFrames(tester);
    expect(find.text('Recovered'), findsOneWidget);
  });

  testWidgets('no key preserves draft and never sends a request', (tester) async {
    await start(tester, Settings(lang: 'en'), (_, _, [bool optIn = false]) async => throw StateError('must not call'));
    await tester.enterText(composer, 'Keep this draft');
    await tester.tap(send);
    await pumpFrames(tester);
    expect(find.text('Add your AI key in Settings first.'), findsOneWidget);
    expect(find.text('Keep this draft'), findsOneWidget);
  });

  testWidgets('new chat cannot clear a request mid-flight', (tester) async {
    final response = Completer<String>();
    await start(tester, Settings(apiKey: 'synthetic-test-only', lang: 'en'), (_, _, [bool optIn = false]) => response.future);
    await tester.enterText(composer, 'Test');
    await tester.tap(send);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byTooltip('New chat'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Thinking...'), findsWidgets);
    response.complete('Done');
    await pumpFrames(tester);
    expect(find.text('Done'), findsOneWidget);
    await tester.tap(find.byTooltip('New chat'));
    await pumpFrames(tester);
    expect(find.text('Hi there!'), findsOneWidget);
  });
}
