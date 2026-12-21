import '../ai.dart' show Attachment;
import 'cognitive_mode.dart';
import 'complexity_estimator.dart';
import 'drs_levels.dart';
import 'intent_classifier.dart';
import 'thinking_engines.dart';

/// Everything the cognitive core needs to answer one message: which mode
/// runs, which DRS levels and thinking engines it activates, how many model
/// calls it may spend, and whether research and verification are required.
class RoutingDecision {
  /// The mode the user selected ([CognitiveMode.auto] unless overridden).
  final CognitiveMode requestedMode;

  /// The mode that actually runs; never [CognitiveMode.auto].
  final CognitiveMode mode;
  final IntentResult intent;
  final ComplexityResult complexity;

  /// Active levels, ascending by rank.
  final List<DrsLevel> levels;

  /// Active engines, in enum order.
  final List<ThinkingEngine> engines;

  /// Upper bound on model calls for this message (1 to [CognitiveRouter.maxCalls]).
  final int callBudget;
  final bool needsResearch;
  final bool needsVerification;
  final bool securitySensitive;

  const RoutingDecision({
    required this.requestedMode,
    required this.mode,
    required this.intent,
    required this.complexity,
    required this.levels,
    required this.engines,
    required this.callBudget,
    required this.needsResearch,
    required this.needsVerification,
    required this.securitySensitive,
  });

  bool get manual => requestedMode.isManual;
  List<String> get engineNames => [for (final e in engines) e.en];
  List<String> get levelNames => [for (final l in levels) l.en];
}

/// Deterministic router from (message, attachments, manual mode) to a
/// [RoutingDecision]. It activates only what the task needs: a greeting gets
/// no engines and one call; an extreme multi-part task goes to OMNI with at
/// most [maxCalls] calls.
class CognitiveRouter {
  final IntentClassifier classifier;
  final ComplexityEstimator estimator;
  const CognitiveRouter({
    this.classifier = const IntentClassifier(),
    this.estimator = const ComplexityEstimator(),
  });

  /// Hard ceiling on model calls per message, OMNI included.
  static const maxCalls = 4;

  static const _intentEngines = <Intent, List<ThinkingEngine>>{
    Intent.simple: [],
    Intent.factual: [],
    Intent.research: [ThinkingEngine.critical, ThinkingEngine.analytical],
    Intent.math: [ThinkingEngine.logical, ThinkingEngine.computational],
    Intent.coding: [
      ThinkingEngine.computational,
      ThinkingEngine.systems,
      ThinkingEngine.logical,
    ],
    Intent.planning: [ThinkingEngine.strategic, ThinkingEngine.systems],
    Intent.creative: [
      ThinkingEngine.creative,
      ThinkingEngine.divergentConvergent,
    ],
    Intent.forecasting: [
      ThinkingEngine.predictive,
      ThinkingEngine.probabilistic,
      ThinkingEngine.causal,
    ],
    Intent.analysis: [
      ThinkingEngine.analytical,
      ThinkingEngine.critical,
      ThinkingEngine.causal,
    ],
    Intent.file: [ThinkingEngine.analytical],
    Intent.learning: [ThinkingEngine.abstract, ThinkingEngine.metacognition],
    Intent.verification: [ThinkingEngine.critical, ThinkingEngine.logical],
    Intent.evaluation: [
      ThinkingEngine.metacognition,
      ThinkingEngine.analytical,
    ],
  };

  static const _intentLevels = <Intent, List<DrsLevel>>{
    Intent.simple: [DrsLevel.understanding],
    Intent.factual: [DrsLevel.remembering, DrsLevel.understanding],
    Intent.research: [
      DrsLevel.exploration,
      DrsLevel.verificationExperimentation,
      DrsLevel.synthesis,
    ],
    Intent.math: [DrsLevel.application, DrsLevel.verificationExperimentation],
    Intent.coding: [
      DrsLevel.application,
      DrsLevel.engineeringDesign,
      DrsLevel.verificationExperimentation,
    ],
    Intent.planning: [DrsLevel.evaluation, DrsLevel.strategicWisdom],
    Intent.creative: [DrsLevel.invention, DrsLevel.innovation],
    Intent.forecasting: [
      DrsLevel.analysis,
      DrsLevel.inference,
      DrsLevel.strategicWisdom,
    ],
    Intent.analysis: [
      DrsLevel.analysis,
      DrsLevel.evaluation,
      DrsLevel.inference,
    ],
    Intent.file: [DrsLevel.understanding, DrsLevel.analysis],
    Intent.learning: [DrsLevel.understanding, DrsLevel.application],
    Intent.verification: [
      DrsLevel.verificationExperimentation,
      DrsLevel.inference,
    ],
    Intent.evaluation: [DrsLevel.evaluation, DrsLevel.synthesis],
  };

  /// The security-incident engine set from the master prompt's example:
  /// analysis, causal, logical, probabilistic, strategic and ethical review.
  static const securityEngines = [
    ThinkingEngine.analytical,
    ThinkingEngine.causal,
    ThinkingEngine.logical,
    ThinkingEngine.probabilistic,
    ThinkingEngine.strategic,
    ThinkingEngine.ethical,
  ];

  static const _engineCap = {
    Complexity.simple: 1,
    Complexity.medium: 3,
    Complexity.complex: 5,
    Complexity.extreme: 8,
  };
  static const _levelCap = {
    Complexity.simple: 2,
    Complexity.medium: 4,
    Complexity.complex: 6,
    Complexity.extreme: 9,
  };
  static const _budget = {
    Complexity.simple: 1,
    Complexity.medium: 2,
    Complexity.complex: 3,
    Complexity.extreme: 4,
  };

  /// The mode AUTO resolves to for a classified, estimated message.
  static CognitiveMode autoModeFor(Intent intent, Complexity complexity) {
    if (complexity == Complexity.extreme) return CognitiveMode.omni;
    return switch (intent) {
      Intent.simple || Intent.factual => CognitiveMode.chat,
      Intent.research => CognitiveMode.research,
      Intent.math => CognitiveMode.logic,
      Intent.coding => CognitiveMode.engineer,
      Intent.planning || Intent.forecasting => CognitiveMode.strategy,
      Intent.creative => CognitiveMode.invent,
      Intent.analysis || Intent.file => CognitiveMode.analyze,
      Intent.learning => CognitiveMode.learn,
      Intent.verification => CognitiveMode.verify,
      Intent.evaluation => CognitiveMode.evolve,
    };
  }

  RoutingDecision route(
    String message, {
    List<Attachment> attachments = const [],
    CognitiveMode mode = CognitiveMode.auto,
  }) {
    final intent = classifier.classify(message, attachments: attachments);
    final complexity = estimator.estimate(
      message,
      intent,
      attachments: attachments,
    );
    final security = classifier.isSecurity(message);
    var resolved = mode.isManual
        ? mode
        : autoModeFor(intent.primary, complexity.level);
    // In auto, a security incident is never handled as small talk.
    if (!mode.isManual && security && resolved == CognitiveMode.chat) {
      resolved = CognitiveMode.analyze;
    }
    final omni = resolved == CognitiveMode.omni;
    final chat = resolved == CognitiveMode.chat;
    final c = complexity.level;

    // Engines: the mode's own set first, then the security set, then the
    // primary intent's, then the secondary intents'. Truncation keeps the
    // most relevant; the mode's own set and the security set are never cut.
    final engineOrder = <ThinkingEngine>{
      ...resolved.engines,
      if (security) ...securityEngines,
      for (final i in intent.all) ...?_intentEngines[i],
      if (omni && c == Complexity.extreme) ThinkingEngine.systems,
    };
    var engineCap = omni ? ThinkingEngine.values.length : _engineCap[c]!;
    if (chat && !security) engineCap = 0;
    final protectedEngines = {
      ...resolved.engines,
      if (security) ...securityEngines,
    }.length;
    if (engineCap < protectedEngines) engineCap = protectedEngines;
    final engines = engineOrder.take(engineCap).toList()
      ..sort((a, b) => a.index.compareTo(b.index));

    final levelOrder = <DrsLevel>{
      ...resolved.levels,
      for (final i in intent.all) ...?_intentLevels[i],
      if (omni && c == Complexity.extreme) ...[
        DrsLevel.intellectualAutonomy,
        DrsLevel.cognitiveTranscendence,
      ],
    };
    var levelCap = omni ? DrsLevel.values.length : _levelCap[c]!;
    if (levelCap < resolved.levels.length) levelCap = resolved.levels.length;
    final levels = levelOrder.take(levelCap).toList()
      ..sort((a, b) => a.rank.compareTo(b.rank));

    var budget = _budget[c]!;
    if (chat) budget = 1;
    if (omni && budget < 3) budget = 3;
    if (budget > maxCalls) budget = maxCalls;

    final needsResearch =
        resolved == CognitiveMode.research || intent.involves(Intent.research);
    const verifyModes = {
      CognitiveMode.research,
      CognitiveMode.analyze,
      CognitiveMode.logic,
      CognitiveMode.verify,
      CognitiveMode.engineer,
      CognitiveMode.strategy,
      CognitiveMode.omni,
    };
    const verifyIntents = {
      Intent.research,
      Intent.math,
      Intent.coding,
      Intent.forecasting,
      Intent.verification,
    };
    final needsVerification =
        verifyModes.contains(resolved) ||
        intent.all.any(verifyIntents.contains) ||
        security ||
        c.index >= Complexity.complex.index;

    return RoutingDecision(
      requestedMode: mode,
      mode: resolved,
      intent: intent,
      complexity: complexity,
      levels: List.unmodifiable(levels),
      engines: List.unmodifiable(engines),
      callBudget: budget,
      needsResearch: needsResearch,
      needsVerification: needsVerification,
      securitySensitive: security,
    );
  }
}
