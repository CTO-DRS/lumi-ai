import '../ai.dart' show Attachment;
import 'intent_classifier.dart';
import 'text_signals.dart';

enum Complexity { simple, medium, complex, extreme }

/// The points behind a complexity verdict, kept so tests and future
/// diagnostics can see why a message landed in its bucket.
class ComplexityResult {
  final Complexity level;
  final int points;
  const ComplexityResult(this.level, this.points);
}

/// Deterministic task-complexity heuristic: message length, how many kinds
/// of work it mixes, explicit depth requests, multi-part structure and
/// attachments. Buckets: 0-1 simple, 2-3 medium, 4-6 complex, 7+ extreme.
class ComplexityEstimator {
  const ComplexityEstimator();

  static const depthKeywords = [
    'in depth',
    'in-depth',
    'detailed',
    'comprehensive',
    'step by step',
    'end-to-end',
    'end to end',
    'production',
    'scalable',
    'complete',
    'thorough',
    'architecture',
    'from scratch',
    'بالتفصيل',
    'مفصل',
    'شامل',
    'خطوه بخطوه',
    'متكامل',
    '=كامل',
    '=كامله',
    'احترافي',
    'قابل للتوسع',
    'من الصفر',
    'معمقه',
    'عميق',
  ];

  /// Intents that are inherently more than a one-line answer.
  static const _heavy = {
    Intent.research,
    Intent.math,
    Intent.coding,
    Intent.planning,
    Intent.forecasting,
    Intent.analysis,
    Intent.creative,
  };

  static final _listItem = RegExp(r'^\s*(?:[-*•]|\d+[.)])\s+', multiLine: true);

  ComplexityResult estimate(
    String text,
    IntentResult intent, {
    List<Attachment> attachments = const [],
  }) {
    final s = TextSignals(text);
    var p = 0;
    final w = s.wordCount;
    p += w <= 6
        ? 0
        : w <= 20
        ? 1
        : w <= 60
        ? 2
        : w <= 150
        ? 3
        : 4;
    final kinds = intent.all.where((i) => i != Intent.simple).length;
    if (kinds > 1) p += (kinds - 1).clamp(0, 3);
    if (_heavy.contains(intent.primary)) p += 1;
    p += s.count(depthKeywords).clamp(0, 3);
    if (s.questionMarks > 1) p += 1;
    if (_listItem.allMatches(text).length >= 3) p += 1;
    if (attachments.isNotEmpty) p += 1;
    if (attachments.length > 2) p += 1;

    final level = p <= 1
        ? Complexity.simple
        : p <= 3
        ? Complexity.medium
        : p <= 6
        ? Complexity.complex
        : Complexity.extreme;
    return ComplexityResult(level, p);
  }
}
