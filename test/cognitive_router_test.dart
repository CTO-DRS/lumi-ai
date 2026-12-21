import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumiai/ai.dart';
import 'package:lumiai/cognitive/cognitive.dart';

const router = CognitiveRouter();
const classifier = IntentClassifier();
const estimator = ComplexityEstimator();

final png = Uint8List.fromList(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
  ),
);

/// One routing expectation: the message, the intent and auto mode it must
/// produce, and optionally the research flag.
class Case {
  final String text;
  final Intent intent;
  final CognitiveMode mode;
  final bool? research;
  const Case(this.text, this.intent, this.mode, {this.research});
}

const longExtreme =
    'I want a comprehensive, step by step, end-to-end plan: design the complete '
    'scalable architecture and backend code for a multi-tenant SaaS platform, '
    'compare PostgreSQL vs MongoDB with pros and cons for our data, forecast '
    'our user growth and infrastructure cost for next year, research the latest '
    'pricing of the major cloud providers, and give a go to market strategy '
    'with clear priorities and risks. Also explain the trade-offs of each '
    'decision and which algorithm we should use for tenant isolation. What '
    'should the team build first? What could fail?';

void main() {
  group('intent classification and auto routing (Arabic and English)', () {
    const cases = [
      Case('هلا لومي', Intent.simple, CognitiveMode.chat, research: false),
      Case('Hi there!', Intent.simple, CognitiveMode.chat, research: false),
      Case('أهلاً، شكراً لك', Intent.simple, CognitiveMode.chat),
      Case(
        'What is the capital of France?',
        Intent.factual,
        CognitiveMode.chat,
      ),
      Case('ما هي عاصمة اليابان؟', Intent.factual, CognitiveMode.chat),
      Case('احسب ٢٥ × ٤ + ١٠', Intent.math, CognitiveMode.logic),
      Case('Solve the equation 2x + 3 = 11', Intent.math, CognitiveMode.logic),
      Case(
        'Logic puzzle: if all cats are mammals and some mammals fly, do some cats fly?',
        Intent.math,
        CognitiveMode.logic,
      ),
      Case(
        'اكتب لي دالة بايثون ترتب قائمة أرقام',
        Intent.coding,
        CognitiveMode.engineer,
      ),
      Case(
        'My Flutter app throws a null check error on startup, how do I debug it?',
        Intent.coding,
        CognitiveMode.engineer,
      ),
      Case(
        'ما آخر أخبار الذكاء الاصطناعي اليوم؟',
        Intent.research,
        CognitiveMode.research,
        research: true,
      ),
      Case(
        'What are the latest developments in quantum computing this week?',
        Intent.research,
        CognitiveMode.research,
        research: true,
      ),
      Case(
        'ضع لي خطة استراتيجية لإطلاق متجر إلكتروني',
        Intent.planning,
        CognitiveMode.strategy,
      ),
      Case(
        'Brainstorm creative ideas for a mobile game',
        Intent.creative,
        CognitiveMode.invent,
      ),
      Case(
        'أبغى أفكار مبتكرة لاسم مقهى',
        Intent.creative,
        CognitiveMode.invent,
      ),
      Case(
        'توقع سعر الذهب في العام القادم',
        Intent.forecasting,
        CognitiveMode.strategy,
        research: true,
      ),
      Case(
        'Compare PostgreSQL vs MongoDB: pros and cons',
        Intent.analysis,
        CognitiveMode.analyze,
      ),
      Case(
        'قارن بين الطاقة الشمسية وطاقة الرياح من حيث المزايا والعيوب',
        Intent.analysis,
        CognitiveMode.analyze,
      ),
      Case(
        'هل صحيح أن سور الصين العظيم يُرى من الفضاء؟',
        Intent.verification,
        CognitiveMode.verify,
      ),
      Case(
        'Is it true that we only use 10% of our brain?',
        Intent.verification,
        CognitiveMode.verify,
      ),
      Case(
        'اشرح لي كيف يعمل التمثيل الضوئي',
        Intent.learning,
        CognitiveMode.learn,
      ),
      Case(
        'Teach me the basics of linear algebra',
        Intent.learning,
        CognitiveMode.learn,
      ),
      Case(
        'قيّم مستواي في البرمجة بعد هذا التمرين',
        Intent.evaluation,
        CognitiveMode.evolve,
      ),
    ];
    for (final c in cases) {
      test('"${c.text}" -> ${c.intent.name} / ${c.mode.name}', () {
        final d = router.route(c.text);
        expect(d.intent.primary, c.intent);
        expect(d.mode, c.mode);
        expect(d.requestedMode, CognitiveMode.auto);
        expect(d.manual, false);
        if (c.research != null) expect(d.needsResearch, c.research);
      });
    }
  });

  test('a simple greeting activates no engines and spends one call', () {
    for (final text in ['هلا لومي', 'hello']) {
      final d = router.route(text);
      expect(d.complexity.level, Complexity.simple);
      expect(d.engines, isEmpty);
      expect(d.callBudget, 1);
      expect(d.needsResearch, false);
      expect(d.needsVerification, false);
      expect(d.levels, [DrsLevel.understanding]);
    }
  });

  test('an attached image routes to file analysis', () {
    final d = router.route(
      'وش هذي؟',
      attachments: [Attachment('p.png', 'image/png', png)],
    );
    expect(d.intent.primary, Intent.file);
    expect(d.mode, CognitiveMode.analyze);
    expect(d.engines, contains(ThinkingEngine.analytical));
  });

  test(
    'a security incident brings the security engine set and verification',
    () {
      final d = router.route(
        'Our server was hacked, how should we respond to this security breach?',
      );
      expect(d.securitySensitive, true);
      expect(d.mode, CognitiveMode.analyze);
      expect(d.engines, containsAll(CognitiveRouter.securityEngines));
      expect(d.needsVerification, true);
      final ar = router.route('تعرض موقعنا لاختراق أمني، كيف نحلل السبب؟');
      expect(ar.securitySensitive, true);
      expect(ar.engines, contains(ThinkingEngine.ethical));
    },
  );

  test(
    'an extreme multi-part request goes to OMNI within the call ceiling',
    () {
      final d = router.route(longExtreme);
      expect(d.complexity.level, Complexity.extreme);
      expect(d.mode, CognitiveMode.omni);
      expect(d.callBudget, CognitiveRouter.maxCalls);
      expect(d.callBudget, lessThanOrEqualTo(4));
      expect(d.levels, contains(DrsLevel.cognitiveTranscendence));
      expect(d.engines.length, greaterThan(5));
      expect(d.needsResearch, true);
      expect(d.needsVerification, true);
    },
  );

  test('a manual mode overrides auto and keeps its own engines', () {
    final d = router.route('hi', mode: CognitiveMode.engineer);
    expect(d.mode, CognitiveMode.engineer);
    expect(d.requestedMode, CognitiveMode.engineer);
    expect(d.manual, true);
    expect(d.engines, containsAll(CognitiveMode.engineer.engines));
    expect(d.levels, containsAll(CognitiveMode.engineer.levels));
    expect(d.callBudget, 1);
  });

  test('manual CHAT keeps even a heavy request to one call and no engines', () {
    final d = router.route(longExtreme, mode: CognitiveMode.chat);
    expect(d.mode, CognitiveMode.chat);
    expect(d.callBudget, 1);
    expect(d.engines, isEmpty);
  });

  test('manual OMNI on a short message still stays within 3..4 calls', () {
    final d = router.route('اشرح الجاذبية', mode: CognitiveMode.omni);
    expect(d.mode, CognitiveMode.omni);
    expect(d.callBudget, inInclusiveRange(3, 4));
  });

  test('budget never exceeds the ceiling for any mode or message', () {
    final messages = [
      'hi',
      'What is the capital of France?',
      'Write a python function to reverse a string',
      longExtreme,
    ];
    for (final m in CognitiveMode.values) {
      for (final text in messages) {
        final d = router.route(text, mode: m);
        expect(d.callBudget, inInclusiveRange(1, CognitiveRouter.maxCalls));
        expect(d.mode, isNot(CognitiveMode.auto));
        expect(d.levels.length, lessThanOrEqualTo(DrsLevel.values.length));
      }
    }
  });

  test('levels come back ascending and engines in enum order', () {
    final d = router.route(longExtreme);
    final ranks = [for (final l in d.levels) l.rank];
    expect(ranks, [...ranks]..sort());
    final idx = [for (final e in d.engines) e.index];
    expect(idx, [...idx]..sort());
  });

  test('routing is deterministic', () {
    final a = router.route('صمم نظام إدارة مخزون متكامل بالتفصيل');
    final b = router.route('صمم نظام إدارة مخزون متكامل بالتفصيل');
    expect(a.mode, b.mode);
    expect(a.engineNames, b.engineNames);
    expect(a.levelNames, b.levelNames);
    expect(a.callBudget, b.callBudget);
  });

  group('complexity estimator', () {
    ComplexityResult est(String t) =>
        estimator.estimate(t, classifier.classify(t));
    test(
      'greeting is simple',
      () => expect(est('مرحبا').level, Complexity.simple),
    );
    test('detailed design request is complex or more', () {
      expect(
        est(
          'Design a complete scalable architecture for a chat backend, step by step',
        ).level.index,
        greaterThanOrEqualTo(Complexity.complex.index),
      );
    });
    test('Arabic depth words raise complexity', () {
      expect(
        est('صمم نظام إدارة مخزون متكامل بالتفصيل وخطوة بخطوة').points,
        greaterThan(est('صمم نظام إدارة مخزون').points),
      );
    });
    test('very long multi-intent request is extreme', () {
      expect(est(longExtreme).level, Complexity.extreme);
    });
  });

  group('Arabic normalisation', () {
    test('alef forms, ta marbuta, diacritics and digits fold', () {
      expect(normalizeText('أهلاً'), normalizeText('اهلا'));
      expect(normalizeText('مسألة'), 'مساله');
      expect(normalizeText('١٢٣؟'), '123?');
    });
    test('prefixes are stripped for stem matching', () {
      expect(TextSignals('والبرمجة ممتعة').has('برمج'), true);
      expect(TextSignals('history lesson').has('=hi'), false);
    });
  });
}
