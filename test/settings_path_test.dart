import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lumiai/ai.dart';
import 'support/fake_secret_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final fakeSecrets = FakeSecretStore();
  Settings.secretStore = fakeSecrets;

  test('direct mode persists the key in encrypted storage and readies settings', () async {
    SharedPreferences.setMockInitialValues({});
    final s = Settings();
    s.apiKey = 'dummy-fixture-key';
    await s.save();
    final again = await Settings.load();
    expect(again.apiKey, 'dummy-fixture-key');
    expect(again.proxied, false);
    expect(again.ready, true);
    expect(fakeSecrets.values['apiKey'], 'dummy-fixture-key');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('apiKey'), isNull);
  });


  test('legacy plaintext credentials migrate to secure storage and are erased', () async {
    SharedPreferences.setMockInitialValues({'apiKey': 'legacy-fixture-secret'});
    final store = FakeSecretStore();
    Settings.secretStore = store;
    final loaded = await Settings.load();
    expect(loaded.apiKey, 'legacy-fixture-secret');
    expect(store.values['apiKey'], 'legacy-fixture-secret');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('apiKey'), isNull);
  });

  test('direct request sends the key only to the configured host', () async {
    final seen = <String, String>{};
    final client = MockClient((req) async {
      seen['url'] = req.url.toString();
      req.headers.forEach((name, value) => seen[name] = value);
      seen['body'] = req.body;
      return http.Response(
        jsonEncode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': 'fixture reply'}
                ]
              }
            }
          ]
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    final s = Settings(
      baseUrl: 'https://api.example.test/v1beta',
      apiKey: 'dummy-fixture-key',
    );
    final out = await AiClient(s, post: client.post).reply([Msg(true, 'hi')]);
    expect(out, 'fixture reply');
    expect(seen['url'], startsWith('https://api.example.test/v1beta/models/'));
    expect(seen['x-goog-api-key'], 'dummy-fixture-key');
    expect(seen['authorization'], isNull);
    expect(seen['body']!.contains('dummy-fixture-key'), false);
  });

  test('plain http to a non-local host is refused', () async {
    final s = Settings(baseUrl: 'http://example.com/v1beta', apiKey: 'x');
    expect(
      () => AiClient(s).reply([Msg(true, 'hi')]),
      throwsA(predicate((e) => e is AiException && e.message == 'network')),
    );
  });

  test('https host with embedded credentials is refused', () async {
    final s = Settings(baseUrl: 'https://u:p@example.com/v1beta', apiKey: 'x');
    expect(
      () => AiClient(s).reply([Msg(true, 'hi')]),
      throwsA(predicate((e) => e is AiException && e.message == 'network')),
    );
  });
}
