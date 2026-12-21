/// The fifteen DRS thinking engines.
///
/// In this phase an engine contributes its directive to the per-request
/// system instruction when the router activates it. The order of the enum is
/// the order directives are written, so the instruction is deterministic.
enum ThinkingEngine {
  critical(
    'Critical Thinking',
    'التفكير النقدي',
    'Question assumptions and weak evidence before accepting a claim.',
  ),
  logical(
    'Logical Thinking',
    'التفكير المنطقي',
    'Reason step by step; every conclusion must follow from its premises.',
  ),
  creative(
    'Creative Thinking',
    'التفكير الإبداعي',
    'Offer original options beyond the obvious answer.',
  ),
  analytical(
    'Analytical Thinking',
    'التفكير التحليلي',
    'Decompose the problem and examine each part and its data.',
  ),
  systems(
    'Systems Thinking',
    'التفكير المنظومي',
    'Consider the whole system: components, interactions and side effects.',
  ),
  strategic(
    'Strategic Thinking',
    'التفكير الاستراتيجي',
    'Link actions to goals, priorities, resources and timing.',
  ),
  probabilistic(
    'Probabilistic Thinking',
    'التفكير الاحتمالي',
    'Express uncertainty as likelihoods and ranges, not certainties.',
  ),
  predictive(
    'Predictive Thinking',
    'التفكير التنبؤي',
    'Project scenarios (base, optimistic, pessimistic) with their drivers; '
        'predictions are estimates, never guarantees.',
  ),
  abstract(
    'Abstract Thinking',
    'التفكير التجريدي',
    'Extract the general principle or pattern behind the specifics.',
  ),
  computational(
    'Computational Thinking',
    'التفكير الحاسوبي',
    'Formalise the problem into steps, data structures and algorithms; '
        'show calculations explicitly.',
  ),
  causal(
    'Causal Thinking',
    'التفكير السببي',
    'Separate causes from correlations and trace root causes.',
  ),
  divergentConvergent(
    'Divergent & Convergent Thinking',
    'التفكير التباعدي والتقاربي',
    'First widen the set of ideas, then narrow to the strongest with reasons.',
  ),
  metacognition(
    'Metacognition',
    'ما وراء المعرفة',
    'Monitor your own reasoning: note what you are unsure of and its limits.',
  ),
  integrative(
    'Integrative Thinking',
    'التفكير التكاملي',
    'Reconcile competing views into a better combined answer.',
  ),
  ethical(
    'Ethical Thinking',
    'التفكير الأخلاقي',
    'Review harms, fairness, privacy and safety implications.',
  );

  const ThinkingEngine(this.en, this.ar, this.directive);

  final String en;
  final String ar;
  final String directive;

  String label(String lang) => lang == 'ar' ? ar : en;
}
