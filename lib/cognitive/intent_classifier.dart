import '../ai.dart' show Attachment;
import 'text_signals.dart';

/// What the user is asking for, as far as routing is concerned.
enum Intent {
  /// Greetings, thanks and small talk.
  simple,

  /// A self-contained factual question.
  factual,

  /// Needs current or external information.
  research,

  /// Calculation, equations and logic puzzles.
  math,

  /// Code, debugging and software or system engineering.
  coding,

  /// Plans, strategy and decisions.
  planning,

  /// New ideas, invention and creative writing.
  creative,

  /// Predictions and future scenarios.
  forecasting,

  /// Analysis, comparison and root-cause questions.
  analysis,

  /// The message is about an attached or referenced image or file.
  file,

  /// Teaching, explaining and practising.
  learning,

  /// Checking whether a claim is true.
  verification,

  /// The user's own progress or performance.
  evaluation,
}

/// The classifier's verdict: the primary intent, the other intents that
/// showed real signals, and the raw scores behind both.
class IntentResult {
  final Intent primary;
  final List<Intent> secondary;
  final Map<Intent, int> scores;
  const IntentResult(this.primary, this.secondary, this.scores);

  /// Primary plus secondary, primary first.
  List<Intent> get all => [primary, ...secondary];
  bool involves(Intent i) => primary == i || secondary.contains(i);
}

/// Keyword and pattern heuristics for Arabic (MSA and Gulf dialect) and
/// English. Deterministic: the same text and attachments always give the
/// same result. Stems match word starts; `=word` matches a whole word only.
class IntentClassifier {
  const IntentClassifier();

  static const keywords = <Intent, List<String>>{
    Intent.simple: [
      '=hi',
      '=hello',
      '=hey',
      '=thanks',
      '=thank',
      '=thx',
      'good morning',
      'good evening',
      'how are you',
      '=مرحبا',
      '=هلا',
      '=اهلا',
      '=السلام',
      '=سلام',
      'صباح الخير',
      'مساء الخير',
      '=شكرا',
      'كيف حالك',
      '=تسلم',
      '=يعطيك',
    ],
    Intent.factual: [
      'what is',
      "what's",
      'who is',
      'who was',
      'when did',
      'when was',
      'where is',
      'define',
      'definition',
      'capital of',
      'how many',
      'ما هو',
      'ما هي',
      '=ماهو',
      '=ماهي',
      '=متى',
      '=وين',
      '=اين',
      'تعريف',
      'معنى',
      'عاصمه',
      'كم عدد',
      'من هو',
      'من هي',
    ],
    Intent.research: [
      'latest',
      'recent',
      'current',
      '=today',
      '=news',
      'this week',
      'this year',
      'up to date',
      'research',
      'sources',
      'studies',
      'price of',
      'احدث',
      'اخبار',
      'حالي',
      '=اليوم',
      'مصادر',
      'دراسات',
      '=بحث',
      'ابحث',
      'سعر',
      'هذا الاسبوع',
      'مستجدات',
      'اخر الاخبار',
      'اخر التطورات',
    ],
    Intent.math: [
      'calculate',
      'compute',
      'solve',
      'equation',
      'integral',
      'derivative',
      'percentage',
      'sqrt',
      'square root',
      'sum of',
      'math',
      'puzzle',
      'logic puzzle',
      'prove that',
      'احسب',
      'معادله',
      'مشتقه',
      'جذر',
      'نسبه مئويه',
      'ناتج',
      'رياضيات',
      'مساله',
      'لغز',
      '=منطق',
      'منطقي',
      'برهن',
      'اثبت ان',
    ],
    Intent.coding: [
      'code',
      'coding',
      'program',
      'function',
      '=bug',
      'debug',
      'error',
      'exception',
      '=api',
      'flutter',
      '=dart',
      'python',
      'javascript',
      'typescript',
      'kotlin',
      '=java',
      '=sql',
      'database',
      'deploy',
      'compile',
      'refactor',
      'algorithm',
      'architecture',
      'backend',
      'frontend',
      'stack trace',
      'repository',
      '=git',
      'software',
      'كود',
      'برمج',
      'داله',
      'خطا برمجي',
      'بايثون',
      'قاعده بيانات',
      'خوارزمي',
      'معماري',
      'سيرفر',
      'خادم',
      'واجهه برمجيه',
      'فلاتر',
      'كوتلن',
      'جافا',
      'صمم نظام',
      'تصميم نظام',
    ],
    Intent.planning: [
      '=plan',
      'planning',
      'strategy',
      'strategic',
      'roadmap',
      'steps to',
      '=goal',
      '=goals',
      'decide',
      'decision',
      'prioriti',
      'business plan',
      'go to market',
      'launch',
      'should i',
      'خطه',
      'خطط',
      'استراتيج',
      'خارطه طريق',
      '=هدف',
      'اهداف',
      'قرار',
      'اولويات',
      'تسويق',
      'اطلاق',
      'هل يجب',
      'هل اختار',
      'انسب',
    ],
    Intent.creative: [
      '=idea',
      '=ideas',
      'creative',
      'brainstorm',
      'invent',
      'innovat',
      '=novel',
      '=story',
      '=poem',
      'slogan',
      'name for',
      'فكره',
      'افكار',
      'ابتكا',
      'ابتكر',
      'اخترع',
      'اختراع',
      'ابداع',
      '=قصه',
      'قصيده',
      '=شعر',
      'شعار',
      'عصف ذهني',
      'اقترح اسم',
    ],
    Intent.forecasting: [
      'predict',
      'forecast',
      '=future',
      'will happen',
      'next year',
      'expected to',
      'outlook',
      'projection',
      'in five years',
      'in 5 years',
      'توقع',
      'متوقع',
      'تنبا',
      'تنبؤ',
      'مستقبل',
      'السنه القادمه',
      'العام القادم',
      'بعد سنوات',
      'سيحدث',
    ],
    Intent.analysis: [
      'analy',
      'compare',
      'comparison',
      '=versus',
      '=vs',
      'difference between',
      'pros and cons',
      'root cause',
      'why does',
      'why is',
      'trade-off',
      'tradeoff',
      'حلل',
      'تحليل',
      'قارن',
      'مقارنه',
      'الفرق بين',
      'مزايا',
      'عيوب',
      'ايجابيات',
      'سلبيات',
      '=لماذا',
      '=ليش',
      'السبب',
    ],
    Intent.file: [
      'this image',
      'this photo',
      'this picture',
      'this file',
      'attached',
      'screenshot',
      '=pdf',
      'هذي الصوره',
      'هذه الصوره',
      'الصوره',
      'هذا الملف',
      'الملف',
      'مرفق',
      'لقطه شاشه',
    ],
    Intent.learning: [
      'teach me',
      'explain',
      '=learn',
      'lesson',
      'quiz me',
      'exercise',
      'how does',
      'tutorial',
      'for beginners',
      'علمن',
      'اشرح',
      '=شرح',
      'تعلم',
      '=درس',
      'اختبرني',
      'تمارين',
      'للمبتدئين',
      'كيف يعمل',
      'كيف تعمل',
    ],
    Intent.verification: [
      'is it true',
      'true or false',
      'fact check',
      'fact-check',
      'verify',
      '=myth',
      'is this claim',
      'debunk',
      'هل صحيح',
      'صحيح ان',
      'تحقق',
      'تاكد',
      'اشاعه',
      'خرافه',
      'ادعاء',
      'هل فعلا',
      'حقيقه ام',
    ],
    Intent.evaluation: [
      'my progress',
      'my performance',
      'assess me',
      'evaluate me',
      'my level',
      'track my',
      'مستواي',
      'ادائي',
      'تقدمي',
      'قيمني',
      'قيم مستواي',
      'تطوري',
    ],
  };

  /// Tie-break order: earlier wins when two intents score the same.
  static const priority = [
    Intent.file,
    Intent.verification,
    Intent.coding,
    Intent.math,
    Intent.forecasting,
    Intent.research,
    Intent.planning,
    Intent.creative,
    Intent.analysis,
    Intent.learning,
    Intent.evaluation,
    Intent.factual,
    Intent.simple,
  ];

  static final _arithmetic = RegExp(r'\d\s*[+\-*/×÷^]\s*\(?\d');
  static final _equation = RegExp(r'[a-z0-9]\s*=\s*[a-z0-9]|\b\d+\s*%');
  static final _code = RegExp(
    r'```|=>|\b(def|function|func|fun|void)\s+\w+\s*\(|'
    r'^\s*import\s+\S+|[;{}]\s*$|\w+\.(dart|py|js|ts|kt|java|sql|yaml|json)\b',
    multiLine: true,
  );
  static final _futureYear = RegExp(r'\b20(2[5-9]|[3-9]\d)\b');

  IntentResult classify(
    String text, {
    List<Attachment> attachments = const [],
  }) {
    final s = TextSignals(text);
    final scores = <Intent, int>{
      for (final e in keywords.entries) e.key: s.count(e.value),
    };
    void bump(Intent i, int by) => scores[i] = scores[i]! + by;

    if (_arithmetic.hasMatch(s.normalized)) bump(Intent.math, 2);
    if (_equation.hasMatch(s.normalized)) bump(Intent.math, 1);
    if (_code.hasMatch(text)) bump(Intent.coding, 2);
    if (_futureYear.hasMatch(s.normalized)) bump(Intent.research, 1);
    if (attachments.isNotEmpty) {
      bump(
        Intent.file,
        attachments.any((a) => a.isImage || a.mime == 'application/pdf')
            ? 3
            : 2,
      );
    }

    final ranked =
        [
          for (final i in priority)
            if (i != Intent.simple && scores[i]! > 0) i,
        ]..sort((a, b) {
          final d = scores[b]!.compareTo(scores[a]!);
          return d != 0
              ? d
              : priority.indexOf(a).compareTo(priority.indexOf(b));
        });

    if (ranked.isEmpty) {
      final primary =
          scores[Intent.simple]! > 0 ||
              (s.questionMarks == 0 && s.wordCount <= 4)
          ? Intent.simple
          : Intent.factual;
      return IntentResult(primary, const [], Map.unmodifiable(scores));
    }
    return IntentResult(
      ranked.first,
      List.unmodifiable(ranked.skip(1)),
      Map.unmodifiable(scores),
    );
  }

  /// Words that mark a security incident or risk question; the router adds
  /// the security engine set (causal, probabilistic, ethical, ...) for them.
  static const securityKeywords = [
    'security',
    'vulnerab',
    'breach',
    'hacked',
    'malware',
    'phishing',
    'exploit',
    'attack',
    'ransomware',
    'اختراق',
    'امني',
    'امنيه',
    'ثغره',
    'ثغرات',
    'هجوم',
    'تصيد',
    'برمجيه خبيثه',
    'فيروس',
    'مخترق',
    'اخترق',
  ];

  bool isSecurity(String text) => TextSignals(text).count(securityKeywords) > 0;
}
