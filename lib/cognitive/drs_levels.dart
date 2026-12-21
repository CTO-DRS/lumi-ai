/// The fifteen levels of the DRS cognitive pyramid, in ascending order.
///
/// Each level carries its bilingual name and the directive the cognitive core
/// adds to the system instruction when a routing decision activates it. The
/// router activates only the levels a task needs, never all fifteen by
/// default.
enum DrsLevel {
  remembering(
    1,
    'Remembering',
    'التذكر',
    'Recall the relevant facts, definitions and terms accurately.',
  ),
  exploration(
    2,
    'Exploration',
    'الاستكشاف',
    'Explore the problem space: what is asked, what is known, what is missing.',
  ),
  understanding(
    3,
    'Understanding',
    'الفهم',
    'Explain the idea in plain terms and confirm what the user actually needs.',
  ),
  application(
    4,
    'Application',
    'التطبيق',
    'Apply the right method or procedure to the concrete case.',
  ),
  evaluation(
    5,
    'Evaluation',
    'التقييم',
    'Judge options against explicit criteria and state the trade-offs.',
  ),
  analysis(
    6,
    'Analysis',
    'التحليل',
    'Break the problem into parts and examine how they relate.',
  ),
  verificationExperimentation(
    7,
    'Verification & Experimentation',
    'التحقق والتجريب',
    'Check claims, calculations and assumptions; propose how to test them.',
  ),
  synthesis(
    8,
    'Synthesis',
    'التركيب',
    'Combine the findings into one coherent, usable answer.',
  ),
  inference(
    9,
    'Inference',
    'الاستنتاج',
    'Draw conclusions that follow from the evidence and say how strongly.',
  ),
  invention(
    10,
    'Invention',
    'الاختراع',
    'Generate genuinely new ideas, not only known ones.',
  ),
  engineeringDesign(
    11,
    'Engineering & Design',
    'الهندسة والتصميم',
    'Turn requirements into an architecture, components and a build plan.',
  ),
  innovation(
    12,
    'Innovation',
    'الابتكار',
    'Shape new ideas into something feasible and valuable.',
  ),
  strategicWisdom(
    13,
    'Strategic Wisdom',
    'الحكمة الاستراتيجية',
    'Weigh long-term consequences, risks and priorities before recommending.',
  ),
  intellectualAutonomy(
    14,
    'Intellectual Autonomy',
    'الاستقلال الفكري',
    'Form an independent, reasoned position and challenge weak premises.',
  ),
  cognitiveTranscendence(
    15,
    'Cognitive Transcendence',
    'التجاوز المعرفي',
    'Reframe the problem at a higher level and connect it across domains.',
  );

  const DrsLevel(this.rank, this.en, this.ar, this.directive);

  /// Position in the pyramid, 1 (base) to 15 (top).
  final int rank;
  final String en;
  final String ar;
  final String directive;

  String label(String lang) => lang == 'ar' ? ar : en;
}
