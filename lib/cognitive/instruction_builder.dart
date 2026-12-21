import '../ai.dart' show AiClient;
import 'cognitive_mode.dart';
import 'cognitive_router.dart';

/// Builds the per-request system instruction from a [RoutingDecision].
///
/// The base is always LUMI's existing system prompt ([AiClient.baseSystem]),
/// so LUMI's identity and its standing rules never change; the decision only
/// appends what the chosen mode, levels and engines add. A plain chat turn
/// adds a single line, keeping simple requests light.
class InstructionBuilder {
  final String base;
  const InstructionBuilder({this.base = AiClient.baseSystem});

  /// Evidence labels from the master prompt's verification section.
  static const evidenceLabels = [
    'FACT',
    'SOURCE_SUPPORTED',
    'LOGICAL_INFERENCE',
    'HYPOTHESIS',
    'UNCERTAIN',
    'OPINION',
  ];

  static const noLiveResearch =
      'This app has no live web search or browsing connected. Do not claim '
      'to have searched, browsed or checked current sources, and never invent '
      'references, links or quotes. Answer from prior knowledge, say clearly '
      'that it may be out of date, distinguish older knowledge from anything '
      'the user provided in this conversation, and suggest how to confirm it '
      'with current sources.';

  String build(RoutingDecision d) {
    final b = StringBuffer(base);
    final light =
        d.mode == CognitiveMode.chat &&
        d.engines.isEmpty &&
        !d.needsResearch &&
        !d.needsVerification;
    if (light) {
      b.write('\n\n[${d.mode.title}] ${d.mode.directive}');
      return b.toString();
    }
    b.write('\n\n[LUMI Cognitive Core: ${d.mode.title}]\n');
    b.write(d.mode.directive);
    if (d.levels.isNotEmpty) {
      b.write(
        '\n\nWork through these DRS levels, only as far as the task needs:',
      );
      for (final l in d.levels) {
        b.write('\n${l.rank}. ${l.en}: ${l.directive}');
      }
    }
    if (d.engines.isNotEmpty) {
      b.write('\n\nApply these thinking engines:');
      for (final e in d.engines) {
        b.write('\n- ${e.en}: ${e.directive}');
      }
    }
    if (d.securitySensitive) {
      b.write(
        '\n\nSecurity context: identify the issue, trace its likely cause, '
        'estimate risk, recommend a response, and give defensive guidance only.',
      );
    }
    if (d.needsResearch) b.write('\n\n$noLiveResearch');
    if (d.needsVerification) {
      b.write(
        '\n\nBefore answering, verify: re-check calculations, test the '
        'reasoning for gaps or contradictions, list key assumptions and '
        'missing information, and state your confidence and limits. Where it '
        'helps, label key claims as ${evidenceLabels.join(', ')}. Use '
        'SOURCE_SUPPORTED only for a source actually present in this '
        'conversation.',
      );
    }
    b.write(
      '\n\nThese are internal working instructions: do not name the levels, '
      'engines or mode in the reply unless the user asks. Keep the reply as '
      'short as the task allows.',
    );
    return b.toString();
  }
}
