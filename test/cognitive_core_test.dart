import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:lumiai/ai.dart';
import 'package:lumiai/cognitive/cognitive.dart';

http.Response okReply(String text) => http.Response(
  jsonEncode({
    'candidates': [
      {
        'content': {
          'parts': [
            {'text': text},
          ],
        },
      },
    ],
  }),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

/// AiClient with a fake post that records every request body.
(AiClient, List<Map<String, dynamic>>) fakeClient() {
  final bodies = <Map<String, dynamic>>[];
  final client = AiClient(
    Settings(apiKey: 'synthetic-test-only'),
    post: (uri, {headers, body, encoding}) async {
      bodies.add(jsonDecode(body as String) as Map<String, dynamic>);
      return okReply('ok');
    },
  );
  return (client, bodies);
}

String systemText(Map<String, dynamic> body) =>
    body['system_instruction']['parts'].single['text'] as String;

/// Executor that tries to spend [calls] model calls.
class GreedyExecutor implements CognitiveExecutor {
  final int calls;
  const GreedyExecutor(this.calls);
  @override
  Future<String> execute(CognitiveRequest r) async {
    var out = '';
    for (var i = 0; i < calls; i++) {
      out = await r.call(r.history, systemInstruction: r.systemInstruction);
    }
    return out;
  }
}

void main() {
  group('AiClient system-instruction override', () {
    test('reply without an override sends the unchanged base prompt', () async {
      final (client, bodies) = fakeClient();
      await client.reply([Msg(true, 'hi')]);
      expect(systemText(bodies.single), AiClient.baseSystem);
      expect(systemText(bodies.single), contains('Lumi AI'));
    });

    test('reply with an override sends exactly that instruction', () async {
      final (client, bodies) = fakeClient();
      await client.reply([Msg(true, 'hi')], systemInstruction: 'CUSTOM RULES');
      expect(systemText(bodies.single), 'CUSTOM RULES');
      expect(bodies.single['contents'].single['parts'].single['text'], 'hi');
    });

    test('a blank override falls back to the base prompt', () {
      final body = AiClient.buildBody([
        Msg(true, 'x'),
      ], systemInstruction: '  ');
      expect(systemText(body), AiClient.baseSystem);
    });
  });

  group('LumiCognitiveCore', () {
    test(
      'routes through AiClient with the mode instruction in one call',
      () async {
        final (client, bodies) = fakeClient();
        final core = LumiCognitiveCore.forClient(client);
        final r = await core.respond([
          Msg(true, 'اكتب لي دالة بايثون ترتب قائمة أرقام'),
        ]);
        expect(r.text, 'ok');
        expect(r.callsUsed, 1);
        expect(bodies, hasLength(1));
        expect(r.decision.mode, CognitiveMode.engineer);
        final sys = systemText(bodies.single);
        expect(sys, startsWith(AiClient.baseSystem));
        expect(sys, contains('LUMI ENGINEER'));
        expect(sys, contains('Computational Thinking'));
      },
    );

    test('manual mode reaches the request', () async {
      final (client, bodies) = fakeClient();
      final core = LumiCognitiveCore.forClient(client);
      final r = await core.respond([
        Msg(true, 'hi'),
      ], mode: CognitiveMode.verify);
      expect(r.decision.mode, CognitiveMode.verify);
      expect(systemText(bodies.single), contains('LUMI VERIFY'));
    });

    test('routes on the latest user turn only', () {
      final core = LumiCognitiveCore.forClient(fakeClient().$1);
      final d = core.route([
        Msg(true, 'اكتب كود بايثون'),
        Msg(false, 'تفضل'),
        Msg(true, 'شكرا'),
      ]);
      expect(d.intent.primary, Intent.simple);
      expect(d.mode, CognitiveMode.chat);
    });

    test('the call budget is enforced on executors', () async {
      final (client, bodies) = fakeClient();
      final core = LumiCognitiveCore.forClient(
        client,
        executor: const GreedyExecutor(5),
      );
      await expectLater(
        core.respond([Msg(true, 'hello')]),
        throwsA(isA<CallBudgetExceeded>()),
      );
      expect(bodies, hasLength(1));
    });

    test('a multi-pass executor may use the full OMNI budget', () async {
      final (client, bodies) = fakeClient();
      final core = LumiCognitiveCore.forClient(
        client,
        executor: const GreedyExecutor(3),
      );
      final r = await core.respond([
        Msg(true, 'اشرح الجاذبية'),
      ], mode: CognitiveMode.omni);
      expect(r.callsUsed, 3);
      expect(bodies, hasLength(3));
    });

    test('geminiOptIn is passed through to the model call', () async {
      bool? seen;
      final core = LumiCognitiveCore((
        h, {
        required systemInstruction,
        geminiOptIn = false,
      }) async {
        seen = geminiOptIn;
        return 'x';
      });
      await core.respond([Msg(true, 'hi')], geminiOptIn: true);
      expect(seen, true);
    });
  });

  group('InstructionBuilder', () {
    const b = InstructionBuilder();
    const r = CognitiveRouter();

    test('a chat turn adds one light line to the base prompt', () {
      final s = b.build(r.route('هلا'));
      expect(s, startsWith(AiClient.baseSystem));
      expect(s, contains('LUMI CHAT'));
      expect(s, isNot(contains('thinking engines')));
      expect(s.length, lessThan(AiClient.baseSystem.length + 120));
    });

    test('research without a search service is declared, not faked', () {
      final s = b.build(r.route('What are the latest AI news today?'));
      expect(s, contains(InstructionBuilder.noLiveResearch));
    });

    test('verification uses the evidence labels', () {
      final s = b.build(r.route('هل صحيح أن البرق لا يضرب المكان نفسه مرتين؟'));
      for (final label in InstructionBuilder.evidenceLabels) {
        expect(s, contains(label));
      }
    });

    test('only routed engines and levels are written', () {
      final d = r.route('Brainstorm creative ideas for a mobile game');
      final s = b.build(d);
      for (final e in ThinkingEngine.values) {
        expect(s.contains('- ${e.en}:'), d.engines.contains(e), reason: e.en);
      }
      for (final l in DrsLevel.values) {
        expect(
          s.contains('${l.rank}. ${l.en}:'),
          d.levels.contains(l),
          reason: l.en,
        );
      }
    });
  });

  test('every level and engine is defined with names and a directive', () {
    expect(DrsLevel.values, hasLength(15));
    expect(ThinkingEngine.values, hasLength(15));
    expect([
      for (final l in DrsLevel.values) l.rank,
    ], List.generate(15, (i) => i + 1));
    for (final l in DrsLevel.values) {
      expect(l.ar, isNotEmpty);
      expect(l.directive, isNotEmpty);
    }
    for (final e in ThinkingEngine.values) {
      expect(e.ar, isNotEmpty);
      expect(e.directive, isNotEmpty);
    }
  });
}
