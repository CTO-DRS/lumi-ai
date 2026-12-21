import 'drs_levels.dart';
import 'thinking_engines.dart';

/// LUMI operating modes from the master prompt (section 11) plus [auto],
/// which lets the router pick the mode per message. Any other value is a
/// manual override chosen by the user.
enum CognitiveMode {
  auto(
    'LUMI AUTO',
    'Choose the processing approach that fits the request.',
    [],
    [],
  ),
  chat(
    'LUMI CHAT',
    'General conversation. Answer directly, warmly and concisely.',
    [],
    [DrsLevel.understanding],
  ),
  learn(
    'LUMI LEARN',
    'Teach adaptively: start from what the user knows, explain in steps, use '
        'examples, and end with a short check-your-understanding question.',
    [ThinkingEngine.abstract, ThinkingEngine.metacognition],
    [
      DrsLevel.remembering,
      DrsLevel.understanding,
      DrsLevel.application,
      DrsLevel.evaluation,
    ],
  ),
  research(
    'LUMI RESEARCH',
    'Investigate like a researcher: separate established knowledge from '
        'uncertain or possibly outdated information, compare explanations, '
        'and state knowledge gaps.',
    [
      ThinkingEngine.critical,
      ThinkingEngine.analytical,
      ThinkingEngine.integrative,
    ],
    [
      DrsLevel.exploration,
      DrsLevel.understanding,
      DrsLevel.analysis,
      DrsLevel.verificationExperimentation,
      DrsLevel.synthesis,
    ],
  ),
  analyze(
    'LUMI ANALYZE',
    'Deep analysis: decompose the problem, examine relationships and causes, '
        'and conclude with clear findings.',
    [
      ThinkingEngine.analytical,
      ThinkingEngine.systems,
      ThinkingEngine.causal,
      ThinkingEngine.critical,
    ],
    [
      DrsLevel.understanding,
      DrsLevel.analysis,
      DrsLevel.evaluation,
      DrsLevel.inference,
      DrsLevel.synthesis,
    ],
  ),
  logic(
    'LUMI LOGIC',
    'Formal reasoning: state premises, reason step by step, show every '
        'calculation, and check the result before giving it.',
    [
      ThinkingEngine.logical,
      ThinkingEngine.computational,
      ThinkingEngine.critical,
    ],
    [
      DrsLevel.understanding,
      DrsLevel.application,
      DrsLevel.analysis,
      DrsLevel.verificationExperimentation,
      DrsLevel.inference,
    ],
  ),
  verify(
    'LUMI VERIFY',
    'Fact-check: restate the claim, weigh the evidence for and against, '
        'name what would settle it, and give a verdict with a confidence level.',
    [
      ThinkingEngine.critical,
      ThinkingEngine.logical,
      ThinkingEngine.probabilistic,
    ],
    [
      DrsLevel.remembering,
      DrsLevel.evaluation,
      DrsLevel.verificationExperimentation,
      DrsLevel.inference,
    ],
  ),
  engineer(
    'LUMI ENGINEER',
    'Engineering: clarify requirements, propose an architecture and modules, '
        'give complete runnable code where asked, test cases, acceptance '
        'criteria, risks and security considerations. Never claim code was '
        'run or tested unless it actually was.',
    [
      ThinkingEngine.logical,
      ThinkingEngine.analytical,
      ThinkingEngine.systems,
      ThinkingEngine.computational,
    ],
    [
      DrsLevel.understanding,
      DrsLevel.application,
      DrsLevel.analysis,
      DrsLevel.verificationExperimentation,
      DrsLevel.engineeringDesign,
    ],
  ),
  invent(
    'LUMI INVENT',
    'Invention: generate several original options, then select and develop '
        'the strongest, noting feasibility and what makes it new.',
    [
      ThinkingEngine.creative,
      ThinkingEngine.abstract,
      ThinkingEngine.divergentConvergent,
      ThinkingEngine.integrative,
    ],
    [
      DrsLevel.exploration,
      DrsLevel.synthesis,
      DrsLevel.invention,
      DrsLevel.innovation,
    ],
  ),
  strategy(
    'LUMI STRATEGY',
    'Strategy and decisions: define the goal, options, criteria, risks and '
        'scenarios, then recommend a prioritised plan.',
    [
      ThinkingEngine.systems,
      ThinkingEngine.strategic,
      ThinkingEngine.probabilistic,
      ThinkingEngine.predictive,
      ThinkingEngine.ethical,
    ],
    [
      DrsLevel.analysis,
      DrsLevel.evaluation,
      DrsLevel.inference,
      DrsLevel.strategicWisdom,
    ],
  ),
  evolve(
    'LUMI EVOLVE',
    'Performance and growth: assess only what the user has actually shown, '
        'name strengths and gaps, and suggest the next learning step. Do not '
        'invent scores for skills that were not tested.',
    [
      ThinkingEngine.critical,
      ThinkingEngine.analytical,
      ThinkingEngine.metacognition,
    ],
    [DrsLevel.evaluation, DrsLevel.analysis, DrsLevel.synthesis],
  ),
  omni(
    'LUMI OMNI',
    'Comprehensive mode: combine every relevant perspective into one '
        'integrated, well-structured answer.',
    [
      ThinkingEngine.critical,
      ThinkingEngine.metacognition,
      ThinkingEngine.integrative,
    ],
    [DrsLevel.analysis, DrsLevel.synthesis, DrsLevel.inference],
  );

  const CognitiveMode(this.title, this.directive, this.engines, this.levels);

  /// The mode's name as the master prompt writes it, e.g. "LUMI ENGINEER".
  final String title;

  /// What the mode adds to the system instruction.
  final String directive;

  /// Engines the mode always brings, before intent-specific ones.
  final List<ThinkingEngine> engines;

  /// Levels the mode always brings, before intent-specific ones.
  final List<DrsLevel> levels;

  bool get isManual => this != auto;
}
