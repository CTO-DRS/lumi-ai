import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'ai.dart';
import 'cognitive/cognitive.dart';
import 'lumi_motion.dart';
import 'md.dart';
import 'sky.dart';

const kLumiVisualPreview = bool.fromEnvironment('LUMI_VISUAL_PREVIEW');

void main() => runApp(const LumiApp());

typedef ReplyWith = Future<String> Function(
  Settings,
  List<Msg>, [
  bool geminiOptIn,
]);
typedef PingWith = Future<void> Function(Settings);
typedef PickAttachments = Future<List<Attachment>> Function();

/// Builds the cognitive core for live replies; tests inject one whose model
/// call is a fake, production uses [LumiCognitiveCore.forClient].
typedef CognitiveCoreFor = LumiCognitiveCore Function(Settings);

/// Text-only chat history kept on the device, capped at 80 messages.
String encodeHistory(List<Msg> msgs) {
  final items = [
    for (final m in msgs)
      if (m.text.isNotEmpty)
        {
          'u': m.user,
          't': m.text.length > 4000 ? m.text.substring(0, 4000) : m.text,
        },
  ];
  final tail = items.length > 80 ? items.sublist(items.length - 80) : items;
  return jsonEncode(tail);
}

List<Msg> decodeHistory(String? raw) {
  if (raw == null || raw.isEmpty) return [];
  try {
    final list = jsonDecode(raw) as List;
    return [
      for (final e in list)
        if (e is Map && e['t'] is String) Msg(e['u'] == true, e['t'] as String),
    ];
  } catch (_) {
    return [];
  }
}

/// An archived conversation snapshot. Attachments are not persisted, same
/// rule as the live history.
class Thread {
  final String id;
  final String title;
  final DateTime ts;
  final List<Msg> msgs;
  Thread(this.id, this.title, this.ts, this.msgs);
}

String threadTitle(List<Msg> msgs, String fallback) {
  for (final m in msgs) {
    if (m.user && m.text.trim().isNotEmpty) {
      final x = m.text.trim();
      return x.length > 42 ? '${x.substring(0, 42)}…' : x;
    }
  }
  return fallback;
}

/// Archived conversations, capped at the newest 20.
String encodeThreads(List<Thread> threads) {
  final kept = threads.length > 20 ? threads.sublist(0, 20) : threads;
  return jsonEncode([
    for (final th in kept)
      {
        'id': th.id,
        'title': th.title,
        'ts': th.ts.toIso8601String(),
        'msgs': jsonDecode(encodeHistory(th.msgs)),
      },
  ]);
}

List<Thread> decodeThreads(String? raw) {
  if (raw == null || raw.isEmpty) return [];
  try {
    final list = jsonDecode(raw) as List;
    return [
      for (final e in list)
        if (e is Map && e['msgs'] is List)
          Thread(
            '${e['id']}',
            '${e['title']}',
            DateTime.tryParse('${e['ts']}') ?? DateTime.now(),
            decodeHistory(jsonEncode(e['msgs'])),
          ),
    ];
  } catch (_) {
    return [];
  }
}

/// Formats the conversation as plain text for copying.
String formatTranscript(List<Msg> msgs, String you, String assistant) {
  return msgs
      .where((m) => m.text.isNotEmpty)
      .map((m) => '${m.user ? you : assistant}: ${m.text}')
      .join('\n\n');
}

const _ar = {
  'hi': 'هلا!',
  'sub': 'اسألني أو اكتب معي أو ارفع صورة أو ملف وأفهمه لك.',
  'hint': 'اسأل Lumi AI أي شيء...',
  'c1': 'ساعدني أكتب رسالة',
  'c2': 'لخّص لي ملف',
  'c3': 'اشرح لي صورة',
  'thinking': 'أفكر...',
  'badReply': 'ما وصل رد قابل للعرض. جرّب مرة ثانية.',
  'storageError': 'تعذّر حفظ الإعدادات بأمان على هذا الجهاز. لم يتم تغيير الإعدادات.',
  'badFile': 'تعذّر إرفاق الملف. اختر صورة PNG أو JPEG أو WebP أو PDF أو ملفاً نصياً. الحد الأقصى للملف ١٠ ميغابايت وإجمالي المرفقات ١٢ ميغابايت وبحد أقصى ١٠ ملفات.',
  'quota': 'وصلت للحد المؤقت للاستخدام. جرّب لاحقًا.',
  'needCode': 'أدخل رمز اختبار Lumi AI من الإعدادات أول.',
  'temporaryCode': 'يُمسح رمز الاختبار عند إغلاق التطبيق تمامًا.',
  'authCode': 'رمز الاختبار غير صحيح. راجع الإعدادات.',
  'needKey': 'أضف مفتاح الذكاء الاصطناعي من الإعدادات أول.',
  'auth': 'المفتاح غير صحيح. راجع الإعدادات.',
  'network': 'تعذر الاتصال. تأكد من الإنترنت ومن عنوان الخدمة.',
  'settings': 'الإعدادات',
  'menu': 'القائمة',
  'key': 'المفتاح',
  'model': 'النموذج',
  'save': 'حفظ',
  'code': 'رمز الدخول',
  'lang': 'English',
  'newchat': 'محادثة جديدة',
  'general': 'العام',
  'writer': 'كاتب',
  'images': 'صور',
  'soon': 'قريبًا',
  'soonMsg': 'هذا المساعد قادم قريبًا',
  'taskFile': 'أقرأ ملفك...',
  'taskImg': 'أفهم صورتك...',
  'more': 'اشرح أكثر',
  'shorter': 'اختصره',
  'makePlan': 'حوّله إلى خطة',
  'extractTasks': 'استخرج المهام',
  'dismiss': 'إغلاق',
  'actions': 'إجراءات',
  'copyLast': 'نسخ آخر رد',
  'retry': 'إعادة المحاولة',
  'copyAll': 'نسخ المحادثة كاملة',
  'you': 'أنت',
  'brandName': 'Lumi AI',
  'back': 'رجوع',
  'backToChat': 'العودة للمحادثة',
  'fileReady': 'الملف جاهز',
  'readingFile': 'أقرأ الملف…',
  'resultReady': 'النتيجة جاهزة',
  'summarizeFile': 'لخّصه',
  'extractNumbers': 'استخرج الأرقام',
  'goToReply': 'اذهب إلى الرد',
  'followLive': 'تابع القراءة مباشرة',
  'fileCenter': 'مركز الملف',
  'readyToSend': 'جاهز للإرسال',
  'pageWord': 'صفحة',
  'byteUnit': 'بايت',
  'kbUnit': 'ك.ب',
  'mbUnit': 'م.ب',
  'docWord': 'مستند',
  'imageWord': 'صورة',
  'moreFiles': 'ملفات أخرى',
  'threadsSection': 'المحادثات',
  'untitledThread': 'محادثة',
  'threadDeleted': 'حُذفت المحادثة',
  'undo': 'تراجع',
  'today': 'اليوم',
  'yesterday': 'أمس',
  'summarizePrompt': 'لخّص هذا الملف',
  'extractPrompt': 'استخرج الأرقام والقيم المهمة من هذا الملف',
  'tagline': 'مساعدك العام',
  'workspace': 'مساحة العمل',
  'workspaceSub': 'حوّل فكرتك إلى نتيجة واضحة',
  'taskOverview': 'خطة المهمة',
  'currentTask': 'المهمة الحالية',
  'taskObjective': 'ما الذي تريد إنجازه؟',
  'taskHint': 'اكتب الهدف، وسأرتّب الخطوات معك...',
  'smartModes': 'نمط المهمة',
  'modeWrite': 'كتابة',
  'modeAnalyze': 'تحليل',
  'modePlan': 'تخطيط',
  'modeResearch': 'بحث',
  'startTask': 'ابدأ المهمة',
  'plan': 'التخطيط',
  'working': 'التنفيذ',
  'review': 'المراجعة',
  'done': 'اكتملت',
  'outputs': 'المخرجات',
  'noOutputs': 'ستظهر الملفات والنتائج هنا بعد اكتمال المهمة.',
  'context': 'السياق المستخدم',
  'messagesCount': 'رسائل',
  'filesCount': 'مرفقات',
  'templates': 'قوالب جاهزة',
  'contentTemplate': 'إنشاء محتوى',
  'compareTemplate': 'مقارنة خيارات',
  'projectTemplate': 'خطة مشروع',
  'predictive': 'تحليل تنبؤي',
  'predictiveNote': 'التوقعات تقديرية وتعتمد على البيانات والافتراضات المتاحة.',
  'codeTemplate': 'توليد كود',
  'codeNote': 'حدّد اللغة والملفات والاختبارات المطلوبة للحصول على نتيجة قابلة للتشغيل.',
  'quickActions': 'إجراءات سريعة',
  'activity': 'سجل التنفيذ',
  'queued': 'بانتظار البدء',
  'started': 'بدأت المهمة الآن',
  'workingDetail': 'أحلّل الطلب وأرتّب الخطوات المناسبة...',
  'reviewDetail': 'أراجع الرد وأجهّز النتيجة النهائية...',
  'doneDetail': 'النتيجة جاهزة للمراجعة والنسخ.',
  'analyze': 'حلّل',
  'close': 'إغلاق',
  'assistant': 'المساعد',
  'actionsSection': 'إجراءات',
  'soonSection': 'قادم قريبًا',
  'active': 'المستخدم حاليًا',
  'note': 'المفتاح يحفظ على جهازك فقط.',
  'copied': 'نُسخ النص.',
  'testConnection': 'اختبار الاتصال',
  'testing': 'أتحقق من الاتصال…',
  'testOk': 'تم الاتصال. Lumi AI جاهز يرد.',
  'clearKey': 'مسح',
  'showKey': 'إظهار المفتاح',
  'hideKey': 'إخفاء المفتاح',
  'keyShape': 'شكل المفتاح غير معتاد. تأكد من نسخه كاملًا.',
  'freeBusy': 'كل الخيارات المجانية ممتلئة الحين. رسالتك محفوظة، جرّب الإرسال بعد دقائق.',
  'privacyTitle': 'خصوصية بياناتك',
  'privacyBody':
      'قبل أول رسالة، وضّح لك وين تروح بياناتك. Lumi AI يمرّر رسائلك عبر خادم خاص:\n\n'
      '• المسار الافتراضي يستخدم Cloudflare Workers AI لمعالجة النصوص. تخضع المعالجة لسياسة Cloudflare وشروط الخدمة؛ لا ترسل بيانات حساسة أو سرية.\n\n'
      '• لا يطلب التطبيق استخدام Google Gemini لرسالة محددة إلا بعد موافقتك عليها. تعتمد المعالجة الفعلية أيضًا على إعدادات الخادم الوسيط. الخطة المجانية من Google قد تستخدم ما ترسله لتطوير منتجاتها، وقد يقرأ مراجعون بشريون المحتوى بعد فصله عن حسابك. لا ترسل معلومات شخصية أو سرية.\n\n'
      'بالضغط على "أوافق" تقرّ بأنك قرأت هذا وفهمته.',
  'privacyAgree': 'أوافق',
  'privacyLater': 'ليس الآن',
  'geminiTitle': 'إرسال عبر Google Gemini؟',
  'geminiBody': 'قراءة الصور والملفات تحتاج Google Gemini (الخطة المجانية). قد تستخدم Google ما ترسله لتطوير منتجاتها، وقد يقرأ مراجعون بشريون المحتوى بعد فصله عن حسابك. لا ترسل محتوى حساسًا أو سريًا أو شخصيًا.\n\nالموافقة خاصة بهذه الرسالة فقط، ولو ألغيت تبقى رسالتك محفوظة.',
  'geminiOnce': 'إرسال مرة واحدة',
  'geminiNo': 'إلغاء',
  'freeOptTitle': 'الخيارات المجانية ممتلئة',
  'freeOptBody': 'خوادم النصوص المجانية ممتلئة الآن. هل أرسل هذه الرسالة عبر Google Gemini لهذه المرة فقط؟ تنطبق نفس تحذيرات الخصوصية: لا ترسل محتوى حساسًا أو سريًا أو شخصيًا.',
  'fileBusy': 'قراءة الملفات متوقفة مؤقتًا لان الحصة المجانية خلصت. رسالتك محفوظة، جرّب لاحقًا أو اسأل بدون ملف.',
  'modeTip': 'وضع التفكير',
  'mode_auto': 'تلقائي',
  'mode_chat': 'محادثة',
  'mode_learn': 'تعلّم',
  'mode_research': 'بحث',
  'mode_analyze': 'تحليل',
  'mode_logic': 'منطق',
  'mode_verify': 'تحقق',
  'mode_engineer': 'هندسة',
  'mode_invent': 'ابتكار',
  'mode_strategy': 'استراتيجية',
  'mode_evolve': 'تطوّر',
  'mode_omni': 'شامل',
};
const _en = {
  'hi': 'Hi there!',
  'sub':
      'Ask me, write with me, or upload an image or file and I will read it.',
  'hint': 'Ask Lumi AI anything...',
  'c1': 'Help me write a message',
  'c2': 'Summarize a file',
  'c3': 'Explain an image',
  'thinking': 'Thinking...',
  'badReply': 'No reply could be displayed. Try again.',
  'storageError': 'Secure storage is unavailable on this device. Settings were not changed.',
  'badFile': 'Could not attach the file. Choose PNG, JPEG, WebP, PDF or text. Each file is limited to 10 MB and total attachments to 12 MB, with up to 10 files.',
  'quota': 'The temporary usage limit was reached. Try again later.',
  'needCode': 'Enter your Lumi AI test code in Settings first.',
  'temporaryCode': 'The code is cleared when you fully close the app.',
  'authCode': 'The test code was rejected. Check Settings.',
  'needKey': 'Add your AI key in Settings first.',
  'auth': 'The key was rejected. Check Settings.',
  'network': 'Could not connect. Check your internet and the service address.',
  'settings': 'Settings',
  'menu': 'Menu',
  'key': 'Key',
  'model': 'Model',
  'save': 'Save',
  'code': 'Access code',
  'lang': 'العربية',
  'newchat': 'New chat',
  'general': 'General',
  'writer': 'Writer',
  'images': 'Images',
  'soon': 'Soon',
  'soonMsg': 'This assistant is coming soon',
  'taskFile': 'Reading your file...',
  'taskImg': 'Understanding your image...',
  'more': 'Explain more',
  'shorter': 'Make it shorter',
  'makePlan': 'Turn it into a plan',
  'extractTasks': 'Extract the tasks',
  'dismiss': 'Close',
  'actions': 'Actions',
  'copyLast': 'Copy last reply',
  'retry': 'Try again',
  'copyAll': 'Copy whole conversation',
  'you': 'You',
  'brandName': 'Lumi AI',
  'back': 'Back',
  'backToChat': 'Back to conversation',
  'fileReady': 'File ready',
  'readingFile': 'Reading the file…',
  'resultReady': 'Result ready',
  'summarizeFile': 'Summarize it',
  'extractNumbers': 'Extract the numbers',
  'goToReply': 'Jump to the reply',
  'followLive': 'Follow the reading live',
  'fileCenter': 'File center',
  'readyToSend': 'Ready to send',
  'pageWord': 'pages',
  'byteUnit': 'bytes',
  'kbUnit': 'KB',
  'mbUnit': 'MB',
  'docWord': 'Document',
  'imageWord': 'Image',
  'moreFiles': 'more files',
  'threadsSection': 'Conversations',
  'untitledThread': 'Conversation',
  'threadDeleted': 'Conversation deleted',
  'undo': 'Undo',
  'today': 'Today',
  'yesterday': 'Yesterday',
  'summarizePrompt': 'Summarize this file',
  'extractPrompt': 'Extract the numbers and key figures from this file',
  'tagline': 'Your general assistant',
  'workspace': 'Workspace',
  'workspaceSub': 'Turn an idea into a clear result',
  'taskOverview': 'Task plan',
  'currentTask': 'Current task',
  'taskObjective': 'What do you want to accomplish?',
  'taskHint': 'Describe the goal and I will organize the steps...',
  'smartModes': 'Task mode',
  'modeWrite': 'Write',
  'modeAnalyze': 'Analyze',
  'modePlan': 'Plan',
  'modeResearch': 'Research',
  'startTask': 'Start task',
  'plan': 'Plan',
  'working': 'Working',
  'review': 'Review',
  'done': 'Done',
  'outputs': 'Outputs',
  'noOutputs': 'Files and results will appear here when the task is complete.',
  'context': 'Active context',
  'messagesCount': 'messages',
  'filesCount': 'attachments',
  'templates': 'Ready templates',
  'contentTemplate': 'Create content',
  'compareTemplate': 'Compare options',
  'projectTemplate': 'Project plan',
  'predictive': 'Predictive analysis',
  'predictiveNote': 'Forecasts are estimates based on the available data and assumptions.',
  'codeTemplate': 'Generate code',
  'codeNote': 'Specify the language, files and tests you need for a runnable result.',
  'quickActions': 'Quick actions',
  'activity': 'Activity log',
  'queued': 'Waiting to start',
  'started': 'Task started',
  'workingDetail': 'Analyzing the request and organizing the right steps...',
  'reviewDetail': 'Reviewing the response and preparing the final result...',
  'doneDetail': 'The result is ready to review and copy.',
  'analyze': 'Analyze',
  'close': 'Close',
  'assistant': 'Assistant',
  'actionsSection': 'Actions',
  'soonSection': 'Coming soon',
  'active': 'In use',
  'note': 'The key is stored on this device only.',
  'copied': 'Copied.',
  'testConnection': 'Test connection',
  'testing': 'Checking the connection…',
  'testOk': 'Connected. Lumi AI is ready to reply.',
  'clearKey': 'Clear',
  'showKey': 'Show key',
  'hideKey': 'Hide key',
  'keyShape': 'The key shape looks unusual. Make sure you copied it fully.',
  'freeBusy': 'All free options are busy right now. Your message is saved; try sending again in a few minutes.',
  'fileBusy': 'File reading is paused while the free quota recovers. Your message is saved; try later, or ask without the file.',
  'privacyTitle': 'Your data privacy',
  'privacyBody':
      'Before your first message, here is where your data goes. Lumi AI routes your messages through a private relay:\n\n'
      '- Default: Cloudflare Workers AI processes text messages. Processing is subject to Cloudflare’s privacy policy and service terms; do not send sensitive or confidential data.\n\n'
      '- The app does not request Google Gemini for a specific message until you approve it. Actual processing also depends on the relay server configuration. The Google free tier may use what you send to develop its products, and human reviewers may read content after it is disconnected from your account. Do not send personal, sensitive or confidential information.\n\n'
      'By tapping "I agree" you confirm you read and understood this.',
  'privacyAgree': 'I agree',
  'privacyLater': 'Not now',
  'geminiTitle': 'Send via Google Gemini?',
  'geminiBody': 'Reading images and files requires Google Gemini (free tier). Google may use what you send to develop its products, and human reviewers may read content after it is disconnected from your account. Do not send sensitive, confidential or personal content.\n\nThis approval covers this message only; if you cancel, your draft stays.',
  'geminiOnce': 'Send once',
  'geminiNo': 'Cancel',
  'freeOptTitle': 'Free options are full',
  'freeOptBody': 'The free text providers are full right now. Send this message via Google Gemini for this once? The same privacy warnings apply: do not send sensitive, confidential or personal content.',
  'modeTip': 'Thinking mode',
  'mode_auto': 'Auto',
  'mode_chat': 'Chat',
  'mode_learn': 'Learn',
  'mode_research': 'Research',
  'mode_analyze': 'Analyze',
  'mode_logic': 'Logic',
  'mode_verify': 'Verify',
  'mode_engineer': 'Engineer',
  'mode_invent': 'Invent',
  'mode_strategy': 'Strategy',
  'mode_evolve': 'Evolve',
  'mode_omni': 'Omni',
};

class LumiApp extends StatefulWidget {
  const LumiApp({super.key});
  @override
  State<LumiApp> createState() => _LumiAppState();
}

class _LumiAppState extends State<LumiApp> {
  Settings? s;
  @override
  void initState() {
    super.initState();
    Settings.load().then((v) {
      if (mounted) setState(() => s = v);
    }).catchError((_) {
      // Keep the UI usable if Android Keystore is temporarily unavailable;
      // never fall back to storing credentials in plaintext.
      if (mounted) {
        setState(() => s = Settings(
          apiKey: kProxyUrl.isNotEmpty ? kProxyCode : '',
        ));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final st = s;
    final lang = st?.lang ?? 'ar';
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Lumi AI',
      locale: Locale(lang),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('ar'), Locale('en')],
      builder: (c, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          systemNavigationBarColor: Color(0xFF07111F),
          systemNavigationBarIconBrightness: Brightness.light,
          systemNavigationBarDividerColor: Colors.transparent,
        ),
        child: Directionality(
          textDirection: lang == 'ar' ? TextDirection.rtl : TextDirection.ltr,
          child: child!,
        ),
      ),
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: kAccent,
        iconTheme: const IconThemeData(color: Color(0xFFD8E9FA)),
        scaffoldBackgroundColor: const Color(0xFF07111F),
        brightness: Brightness.dark,
        canvasColor: const Color(0xFF0B1728),
        cardColor: const Color(0xCC14243A),
        dividerColor: Colors.white24,
        textTheme: ThemeData.dark().textTheme.apply(
          bodyColor: const Color(0xFFF2F7FF),
          displayColor: const Color(0xFFF2F7FF),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0x442B4665),
          hintStyle: const TextStyle(color: Color(0xFF91A7C1)),
          labelStyle: const TextStyle(color: Color(0xFFB8CBE0)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Colors.white24),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Color(0xFF55C7FF), width: 1.4),
          ),
        ),
        fontFamilyFallback: const ['Noto Sans Arabic', 'Roboto', 'sans-serif'],
      ),
      home: st == null
          ? const Scaffold()
          : ChatPage(s: st, onChanged: () => setState(() {})),
    );
  }
}

class ChatPage extends StatefulWidget {
  final Settings s;
  final VoidCallback onChanged;
  final ReplyWith? replyWith;
  final PingWith? pingWith;
  final PickAttachments? pickAttachments;
  final CognitiveCoreFor? cognitiveCoreFor;
  const ChatPage({
    super.key,
    required this.s,
    required this.onChanged,
    this.replyWith,
    this.pingWith,
    this.pickAttachments,
    this.cognitiveCoreFor,
  });
  @override
  State<ChatPage> createState() => _ChatPageState();
}

// Real metadata only: anything shown here is computed from the actual
// bytes. A PDF page count appears only when the pages are really countable.
int? pdfPages(Attachment f) {
  if (f.mime != 'application/pdf') return null;
  final raw = latin1.decode(f.bytes, allowInvalid: true);
  final n = RegExp(r'/Type\s*/Page(?![s/\w])').allMatches(raw).length;
  return n > 0 ? n : null;
}

String fileSizeLabel(Map<String, String> t, int bytes) {
  if (bytes < 1024) return '$bytes ${t['byteUnit']}';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(0)} ${t['kbUnit']}';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} ${t['mbUnit']}';
}

String fileTypeLabel(Map<String, String> t, Attachment f) {
  if (f.mime == 'application/pdf') return 'PDF';
  if (f.isImage) return t['imageWord']!;
  return t['docWord']!;
}

class _ChatPageState extends State<ChatPage> {
  final msgs = <Msg>[];
  final input = TextEditingController();
  final scroll = ScrollController();
  final pending = <Attachment>[];
  bool busy = false;
  bool _sendPending = false;

  /// The thinking mode picked in the composer; [CognitiveMode.auto] lets the
  /// cognitive core choose per message.
  CognitiveMode _mode = CognitiveMode.auto;

  /// The mode Auto resolved to for the latest reply, shown beside "Auto".
  CognitiveMode? _lastAutoMode;
  Msg? _lumiReply;
  Timer? _lumiReplyTimer;
  Timer? _lumiCelebrationTimer;
  bool _lumiCelebrating = false;
  Timer? _lumiErrorTimer;
  bool _lumiError = false;
  Timer? _sleepTimer;
  bool _lumiSleeping = false;
  DateTime _lastActivity = DateTime.now();
  final _lumiComposing = ValueNotifier(false);

  void _trackLumiDraft() {
    _lastActivity = DateTime.now();
    if (_lumiSleeping) {
      _lumiSleeping = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    }
    _lumiComposing.value = input.text.trim().isNotEmpty;
  }

  bool switcherOpen = false;
  bool taskDismissed = false;
  bool browsingWelcome = false;
  bool resultReady = false;
  final threads = <Thread>[];

  static final demoMsgs = <Msg>[
    Msg(true, 'لخّص لي هذا الملف', [
      Attachment('تقرير-المبيعات.pdf', 'application/pdf', Uint8List(0)),
    ]),
    Msg(
      false,
      '**ملخص سريع:** المبيعات ارتفعت ١٢٪ عن الشهر الماضي.\n\nأبرز النقاط:\n- الإلكترونيات هي الفئة الأقوى\n- المرتجعات ارتفعت في الأسبوع الأخير\n\n## التوصية\nراجع سياسة الإرجاع مع فريق المبيعات.',
    ),
    Msg(true, 'اكتب لي رد مهذب للعميل'),
  ];

  @override
  void initState() {
    super.initState();
    input.addListener(_trackLumiDraft);
    _sleepTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted) return;
      final idleLong = DateTime.now().difference(_lastActivity).inSeconds >= 25;
      final calm =
          !busy &&
          _lumiReply == null &&
          !_lumiCelebrating &&
          !_lumiError &&
          !_lumiComposing.value;
      final next = idleLong && calm;
      if (next != _lumiSleeping) setState(() => _lumiSleeping = next);
    });
    if (const bool.fromEnvironment('DEMO')) {
      // Screenshot-only demo data; not part of normal builds.
      if (const bool.fromEnvironment('DEMO_TRANSITION')) {
        // Welcome first; the chat arrives mid-run so the cloud transition plays.
        Timer(const Duration(milliseconds: 1200), () {
          if (mounted) setState(() => msgs.addAll(demoMsgs));
        });
      } else if (const bool.fromEnvironment('DEMO_TASK_DISMISSED')) {
        msgs.add(demoMsgs.first);
        busy = true;
        taskDismissed = true;
      } else if (const bool.fromEnvironment('DEMO_TASK')) {
        // Attachment sent, reply pending: shows the full-screen task state.
        msgs.add(demoMsgs.first);
        busy = true;
      } else if (const bool.fromEnvironment('DEMO_CALM')) {
        // Settled on an assistant reply so the follow-up chips show.
        msgs.addAll(demoMsgs.take(2));
        busy = false;
      } else if (const bool.fromEnvironment('DEMO_DRAWER')) {
        // Panel open with a staged file: the pulse context section shows.
        msgs.addAll(demoMsgs.take(2));
        pending.add(
          Attachment(
            'تقرير-المبيعات.pdf',
            'application/pdf',
            Uint8List(245 * 1024),
          ),
        );
        threads.addAll([
          Thread(
            'demo1',
            'ملخص اجتماع فريق المبيعات',
            DateTime.now().subtract(const Duration(hours: 3)),
            demoMsgs.take(2).toList(),
          ),
          Thread(
            'demo2',
            'أفكار حملة التسويق الجديدة',
            DateTime.now().subtract(const Duration(days: 1)),
            demoMsgs.take(2).toList(),
          ),
        ]);
        switcherOpen = true;
      } else if (const bool.fromEnvironment('DEMO_SETTINGS')) {
        // Screenshot-only: the settings sheet open over a short chat.
        msgs.addAll(demoMsgs.take(2));
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _openSettings();
        });
      } else if (const bool.fromEnvironment('DEMO_PULSE')) {
        // File staged, panel closed: the edge pulse announces "الملف جاهز".
        msgs.addAll(demoMsgs.take(2));
        pending.add(
          Attachment(
            'تقرير-المبيعات.pdf',
            'application/pdf',
            Uint8List(245 * 1024),
          ),
        );
      } else {
        msgs.addAll(demoMsgs);
        busy = true;
      }
    } else {
      _loadPrivateHistory();
    }
  }

  Future<void> _loadPrivateHistory() async {
    final p = await SharedPreferences.getInstance();
    String? historyJson;
    String? threadsJson;
    try {
      historyJson = await Settings.secretStore.read('chatHistory');
      threadsJson = await Settings.secretStore.read('chatThreads');
    } catch (_) {
      // Keep the chat usable if device keystore access is temporarily blocked.
    }

    // Migrate older plaintext chat data once it has been written to the
    // Android Keystore-backed encrypted store.
    final legacyHistory = p.getString('chatHistory');
    final legacyThreads = p.getString('chatThreads');
    if (historyJson == null && legacyHistory != null) {
      historyJson = legacyHistory;
      try {
        await Settings.secretStore.write('chatHistory', legacyHistory);
        await p.remove('chatHistory');
      } catch (_) {}
    } else if (historyJson != null && legacyHistory != null) {
      await p.remove('chatHistory');
    }
    if (threadsJson == null && legacyThreads != null) {
      threadsJson = legacyThreads;
      try {
        await Settings.secretStore.write('chatThreads', legacyThreads);
        await p.remove('chatThreads');
      } catch (_) {}
    } else if (threadsJson != null && legacyThreads != null) {
      await p.remove('chatThreads');
    }

    final saved = decodeHistory(historyJson);
    final savedThreads = decodeThreads(threadsJson);
    if ((saved.isNotEmpty || savedThreads.isNotEmpty) && mounted) {
      setState(() {
        msgs.addAll(saved);
        threads.addAll(savedThreads);
      });
    }
  }

  Future<void> _saveHistory() async {
    try {
      await Settings.secretStore.write('chatHistory', encodeHistory(msgs));
      final p = await SharedPreferences.getInstance();
      await p.remove('chatHistory');
    } catch (_) {
      // Never fall back to writing conversation content in plaintext.
    }
  }

  Future<void> _saveThreads() async {
    try {
      await Settings.secretStore.write('chatThreads', encodeThreads(threads));
      final p = await SharedPreferences.getInstance();
      await p.remove('chatThreads');
    } catch (_) {
      // Never fall back to writing conversation content in plaintext.
    }
  }

  // New chat never destroys a conversation: the live one is archived first.
  void _archiveCurrent() {
    if (!msgs.any((m) => m.text.trim().isNotEmpty)) return;
    threads.insert(
      0,
      Thread(
        '${DateTime.now().microsecondsSinceEpoch}',
        threadTitle(msgs, t['untitledThread']!),
        DateTime.now(),
        List.of(msgs),
      ),
    );
    if (threads.length > 20) threads.removeRange(20, threads.length);
    _saveThreads();
  }

  // Loading an archived thread swaps it with the live conversation, so a
  // stored thread and the live chat never diverge.
  void _loadThread(Thread th) {
    if (busy) return;
    setState(() {
      threads.remove(th);
      _archiveCurrent();
      msgs
        ..clear()
        ..addAll(th.msgs);
      input.clear();
      pending.clear();
      browsingWelcome = false;
      resultReady = false;
      switcherOpen = false;
    });
    _saveThreads();
    _saveHistory();
    _down();
  }

  void _deleteThread(Thread th) {
    final i = threads.indexOf(th);
    if (i < 0) return;
    setState(() => threads.removeAt(i));
    _saveThreads();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(t['threadDeleted']!),
        action: SnackBarAction(
          label: t['undo']!,
          onPressed: () {
            setState(() => threads.insert(i.clamp(0, threads.length), th));
            _saveThreads();
          },
        ),
      ),
    );
  }

  String _dayLabel(DateTime ts) {
    final now = DateTime.now();
    final d = DateTime(ts.year, ts.month, ts.day);
    final n = DateTime(now.year, now.month, now.day);
    final diff = n.difference(d).inDays;
    if (diff == 0) return t['today']!;
    if (diff == 1) return t['yesterday']!;
    return '${ts.day}/${ts.month}';
  }

  Map<String, String> get t => widget.s.lang == 'ar' ? _ar : _en;

  // Dialogs pin their own direction so mixed Arabic/English consent copy
  // never depends on inherited ambient directionality.
  TextDirection get _dir =>
      widget.s.lang == 'ar' ? TextDirection.rtl : TextDirection.ltr;

  void _notice(String key) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(t[key]!),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 134),
        ),
      );
    }
  }

  Future<void> pick() async {
    if (busy) return;
    try {
        final load = widget.pickAttachments;
        final loaded = <Attachment>[];
        var rejected = false;
        if (load != null) {
          loaded.addAll(await load());
        } else {
          final files = await FilePicker.pickFiles();
          for (final f in files) {
            if (pending.length + loaded.length >= 10) {
              rejected = true;
              continue;
            }
            if (!supportedAttachment(f.name)) {
              rejected = true;
              continue;
            }
            final reportedSize = f.lengthSync() ?? await f.length() ?? 0;
            if (reportedSize <= 0 || reportedSize > 10 * 1024 * 1024) {
              rejected = true;
              continue;
            }
            final bytes = await f.readAsBytes();
            if (bytes.isEmpty || bytes.length > 10 * 1024 * 1024) {
              rejected = true;
              continue;
            }
            loaded.add(Attachment(f.name, mimeFor(f.name), bytes));
          }
        }
        if (!mounted) return;
        const maxAttachmentBytes = 12 * 1024 * 1024;
        const maxSingleAttachmentBytes = 10 * 1024 * 1024;
        var totalBytes = pending.fold<int>(0, (sum, item) => sum + item.bytes.length);
        var totalCount = pending.length;
        final accepted = <Attachment>[];
        for (final item in loaded) {
          final size = item.bytes.length;
          if (totalCount >= 10 || size == 0 ||
              size > maxSingleAttachmentBytes ||
              totalBytes + size > maxAttachmentBytes) {
            rejected = true;
            continue;
          }
          accepted.add(item);
          totalBytes += size;
          totalCount++;
        }
        setState(() => pending.addAll(accepted));
        if (rejected) _notice('badFile');
      } catch (_) {
        _notice('badFile');
      }
    }

    /// [forceOptIn] is set only by the free-capacity retry path after the user
    /// tapped "send once" in the opt-in dialog; normal sends start private.
    Future<void> send([String? preset, bool forceOptIn = false]) async {
      final text = (preset ?? input.text).trim();
      if ((text.isEmpty && pending.isEmpty) || busy || _sendPending) return;
      _sendPending = true;
      try {
      if (kLumiVisualPreview && widget.replyWith == null && pending.isNotEmpty) {
        if (preset != null) input.text = preset;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.s.lang == 'ar'
                  ? 'المعاينة لا تقرأ الملفات. جرّب رسالة نصية.'
                  : 'This preview does not read files. Try a text message.',
            ),
          ),
        );
        return;
      }
      if (!kLumiVisualPreview && !widget.s.ready) {
        if (preset != null) input.text = preset;
        _notice(widget.s.proxied ? 'needCode' : 'needKey');
        return;
      }
      // The provider data-use disclosure gates the first live request in relay
      // mode; nothing leaves the device before an explicit yes.
      if (widget.s.proxied && !(await disclosureAccepted())) {
        if (preset != null) input.text = preset;
        if (!mounted) return;
        final ok = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            title: Text(t['privacyTitle']!, textDirection: _dir),
            content: SingleChildScrollView(
              child: Text(t['privacyBody']!, textDirection: _dir),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(t['privacyLater']!),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(t['privacyAgree']!),
              ),
            ],
          ),
        );
        if (ok != true) return;
        await acceptDisclosure();
        if (!mounted) return;
      }
      // Per-request Gemini opt-in: images and PDFs can only be read by Gemini,
      // so in relay mode they wait for an explicit yes for THIS message.
      // Declining leaves the draft untouched in the composer; nothing is sent.
      var optIn = forceOptIn;
      if (widget.s.proxied &&
          !optIn &&
          pending.any((f) => f.isImage || f.mime == 'application/pdf')) {
        if (!mounted) return;
        final ok = await _geminiOptInDialog('geminiTitle', 'geminiBody');
        if (ok != true) return;
        optIn = true;
      }
      input.clear();
      final m = Msg(true, text, List.of(pending));
      pending.clear();
      setState(() {
        _lumiReplyTimer?.cancel();
        _lumiCelebrationTimer?.cancel();
        _lumiErrorTimer?.cancel();
        _lumiCelebrating = false;
        _lumiError = false;
        _lumiSleeping = false;
        _lastActivity = DateTime.now();
        _lumiReply = null;
        msgs.add(m);
        busy = true;
        taskDismissed = false;
        browsingWelcome = false;
        resultReady = false;
      });
      _down();
      while (true) {
        try {
          final call = widget.replyWith;
          final out =
              (await (call != null
                      ? call(widget.s, msgs, optIn)
                      : kLumiVisualPreview
                      ? Future.delayed(
                          const Duration(milliseconds: 1700),
                          () => widget.s.lang == 'ar'
                              ? 'رد تجريبي محفوظ على الجهاز. هكذا أتحرك حين أكتب، من دون اتصال بالذكاء الاصطناعي.'
                              : 'A preset demo reply stored on this device. This shows how I move while writing, without an AI connection.',
                        )
                      : _cognitiveReply(optIn)))
                  .trim();
          if (out.isEmpty) throw AiException('response');
          if (!mounted) return;
          final reply = Msg(false, out);
          setState(() {
            msgs.add(reply);
            _lumiReply = reply;
            // The pulse announces a result the user is not looking at.
            if (browsingWelcome) resultReady = true;
          });
          if (!MediaQuery.disableAnimationsOf(context)) {
            _lumiReplyTimer = Timer(
              Duration(milliseconds: kLumiVisualPreview ? 2950 : 850),
              () {
                if (!mounted || !identical(_lumiReply, reply)) return;
                setState(() {
                  _lumiReply = null;
                  _lumiCelebrating = kLumiVisualPreview && msgs.contains(reply);
                });
                if (_lumiCelebrating) {
                  _lumiCelebrationTimer = Timer(
                    const Duration(milliseconds: 2250),
                    () {
                      if (mounted) setState(() => _lumiCelebrating = false);
                    },
                  );
                }
              },
            );
          } else {
            _lumiReply = null;
          }
          _saveHistory();
          break;
        } catch (e) {
          if (!mounted) return;
          // Full free capacity is recoverable with a one-time Gemini opt-in.
          // The message stays on screen while the choice is open; declining
          // restores the draft exactly like any other failure.
          if (widget.s.proxied &&
              e is AiException &&
              e.message.startsWith('free:')) {
            final retry = await _geminiOptInDialog('freeOptTitle', 'freeOptBody');
            if (!mounted) return;
            if (retry == true) {
              optIn = true;
              continue;
            }
          }
          // A local failure must not become a model turn in a subsequent request.
          setState(() {
            msgs.remove(m);
            pending.insertAll(0, m.files);
            if (input.text.isEmpty) input.text = m.text;
            _lumiError = true;
            _lumiErrorTimer?.cancel();
            _lumiErrorTimer = Timer(const Duration(seconds: 4), () {
              if (mounted) setState(() => _lumiError = false);
            });
          });
          _notice(switch (e) {
            AiException(message: 'auth') =>
              widget.s.proxied ? 'authCode' : 'auth',
            AiException(message: 'network') => 'network',
            AiException(message: 'http 429') => 'quota',
            AiException(message: 'free:pdf') => 'fileBusy',
            AiException(message: 'free:vision') => 'fileBusy',
            AiException(message: 'free:text') => 'freeBusy',
            _ => 'badReply',
          });
          _saveHistory();
          break;
        }
      }
      if (mounted) {
        setState(() {
          busy = false;
        });
        _down();
      }
    } finally {
      _sendPending = false;
    }
  }

  /// Live replies go through the cognitive core: it routes the latest
  /// message to a mode, builds that mode's system instruction on top of
  /// LUMI's base prompt, and calls the AI client within the call budget.
  Future<String> _cognitiveReply(bool optIn) async {
    final coreFor =
        widget.cognitiveCoreFor ??
        (s) => LumiCognitiveCore.forClient(AiClient(s));
    final r = await coreFor(
      widget.s,
    ).respond(msgs, mode: _mode, geminiOptIn: optIn);
    _lastAutoMode = _mode == CognitiveMode.auto ? r.decision.mode : null;
    return r.text;
  }

  /// The one-time Gemini consent dialog, used both when an attachment needs
  /// vision/PDF and when free capacity offers a Gemini retry. Never
  /// dismissible by tapping outside: the choice is explicit either way.
  Future<bool?> _geminiOptInDialog(String titleKey, String bodyKey) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(t[titleKey]!, textDirection: _dir),
        content: SingleChildScrollView(
          child: Text(t[bodyKey]!, textDirection: _dir),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t['geminiNo']!),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t['geminiOnce']!),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _lumiReplyTimer?.cancel();
    _lumiCelebrationTimer?.cancel();
    _lumiErrorTimer?.cancel();
    _sleepTimer?.cancel();
    input.removeListener(_trackLumiDraft);
    _lumiComposing.dispose();
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  void _down() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (scroll.hasClients) {
      scroll.animateTo(
        scroll.position.maxScrollExtent + 200,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  });

  @override
  Widget build(BuildContext context) {
    final empty = msgs.isEmpty || browsingWelcome;
    return Scaffold(
      body: TweenAnimationBuilder<double>(
        tween: Tween(end: empty ? .6 : .2),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeInOutCubic,
        builder: (_, skyH, _) => Sky(
          height: skyH,
          child: SafeArea(
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 52),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: Column(
                        children: [
                          _top(empty),
                          Expanded(
                            // The pulse's state label gets real room in the
                            // conversation area instead of overlapping it;
                            // the composer keeps its full width.
                            child: AnimatedPadding(
                              duration: const Duration(milliseconds: 300),
                              curve: Curves.easeOutCubic,
                              padding: EdgeInsets.only(
                                right: _pulseLabel == null ? 0 : 120,
                              ),
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 700),
                                child: empty
                                    ? KeyedSubtree(
                                        key: const ValueKey('welcome'),
                                        child: _welcome(),
                                      )
                                    : KeyedSubtree(
                                        key: const ValueKey('chat'),
                                        child: _list(),
                                      ),
                              ),
                            ),
                          ),
                          _composer(),
                        ],
                      ),
                    ),
                  ),
                ),
                _switcher(),
                if (_showTask) Positioned.fill(child: _taskScreen()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Full-screen task state (reference video "Creating your goal..."): shown
  // only while a message with attachments is being processed - the one v1
  // flow with real long-running work (reading files and images).
  bool get _showTask =>
      busy &&
      !taskDismissed &&
      msgs.isNotEmpty &&
      msgs.last.user &&
      msgs.last.files.isNotEmpty;

  Widget _taskScreen() {
    final hasImage = msgs.last.files.any((f) => f.isImage);
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF102A46), Color(0xFF0B1B30), Color(0xFF101C35), Color(0xFF07111F)],
          stops: [0, .45, .85, 1],
        ),
      ),
      child: SafeArea(
        child: Stack(
          children: [
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LumiMotion(
                    clip: LumiClip.processing,
                    arabic: widget.s.lang == 'ar',
                    large: true,
                    showLabel: false,
                  ),
                  const SizedBox(height: 22),
                  Text(
                    hasImage ? t['taskImg']! : t['taskFile']!,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF3C4043),
                    ),
                  ),
                ],
              ),
            ),
            PositionedDirectional(
              top: 6,
              end: 6,
              child: IconButton(
                tooltip: t['dismiss'],
                icon: const Icon(Icons.close_rounded),
                onPressed: () => setState(() => taskDismissed = true),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Edge sidebar: a slim edge tab opens a frosted panel with real hierarchy -
  // the active assistant, working actions, and clearly marked upcoming modes.
  Widget _switcher() {
    final open = switcherOpen;
    final panelWidth = (MediaQuery.sizeOf(context).width * .88).clamp(292.0, 370.0).toDouble();
    return Stack(
      children: [
        if (open)
          Positioned.fill(
            child: GestureDetector(
              key: const Key('switcherScrim'),
              onTap: () => setState(() => switcherOpen = false),
              child: AnimatedOpacity(
                opacity: open ? 1 : 0,
                duration: const Duration(milliseconds: 220),
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: 9, sigmaY: 9),
                  child: Container(color: const Color(0x99030A14)),
                ),
              ),
            ),
          ),
        AnimatedPositioned(
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutQuart,
          right: open ? 0 : -panelWidth - 18,
          top: 0,
          bottom: 0,
          width: panelWidth,
          child: _sidebarPanel(),
        ),
        if (!open)
          Positioned(
            right: 7,
            top: 0,
            bottom: 0,
            child: Center(child: _pulse()),
          ),
      ],
    );
  }

  // نبض لومي — the Lumi Pulse: a small cloud on the edge that reflects what
  // is actually happening (file staged, reading, unseen result) and opens a
  // panel with the next step that fits the context. No fake progress, no
  // static icon strip.
  String? get _pulseLabel {
    if (busy &&
        msgs.isNotEmpty &&
        msgs.last.user &&
        msgs.last.files.isNotEmpty) {
      return t['readingFile']!;
    }
    if (resultReady) return t['resultReady']!;
    if (pending.isNotEmpty) return t['fileReady']!;
    return null;
  }

  Widget _pulseDot(Color c, IconData i) => Container(
    width: 16,
    height: 16,
    decoration: const BoxDecoration(
      color: Color(0xFFB9E8FF),
      shape: BoxShape.circle,
      boxShadow: [BoxShadow(color: Color(0x6648BFFF), blurRadius: 8)],
    ),
    child: Icon(i, size: 11, color: c),
  );

  void _jumpToReply() {
    setState(() {
      resultReady = false;
      browsingWelcome = false;
    });
    _down();
  }

  Widget _pulse() {
    final label = _pulseLabel;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Container(
            constraints: const BoxConstraints(maxWidth: 110),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFF0F1722).withValues(alpha: .85),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 6),
        ],
        GestureDetector(
          key: const Key('switcher'),
          onTap: () {
            if (resultReady) {
              _jumpToReply();
            } else {
              setState(() => switcherOpen = true);
            }
          },
          child: Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: const Color(0xCC17334E),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withValues(alpha: .24)),
              boxShadow: const [
                BoxShadow(color: Color(0x99000000), blurRadius: 22),
                BoxShadow(color: Color(0x5548BFFF), blurRadius: 18),
              ],
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Lumi(size: 28, thinking: busy),
                if (pending.isNotEmpty && !busy)
                  Positioned(
                    left: 1,
                    bottom: 1,
                    child: _pulseDot(kAccent, Icons.description_outlined),
                  ),
                if (resultReady)
                  Positioned(
                    left: 1,
                    bottom: 1,
                    child: _pulseDot(
                      const Color(0xFF1F9D55),
                      Icons.check_rounded,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _sidebarPanel() {
    Widget section(String label, {IconData? icon}) => Padding(
      padding: const EdgeInsetsDirectional.only(top: 22, bottom: 10, start: 4, end: 4),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: const Color(0xFF71CFFF)),
            const SizedBox(width: 7),
          ],
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              fontSize: 10.5,
              letterSpacing: 1.25,
              fontWeight: FontWeight.w800,
              color: Color(0xFF8FA9C7),
            ),
          ),
          const SizedBox(width: 9),
          const Expanded(child: Divider(color: Color(0x22D8EEFF), height: 1)),
        ],
      ),
    );

    return ClipRRect(
      key: const Key('sidebarPanel'),
      borderRadius: BorderRadius.circular(30),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 30, sigmaY: 30),
        child: Container(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
              colors: [Color(0xF21A3552), Color(0xE90B1A2D), Color(0xF20A1525)],
              stops: [0, .48, 1],
            ),
            border: Border(left: BorderSide(color: Colors.white.withValues(alpha: .22), width: 1.1)),
            boxShadow: const [
              BoxShadow(color: Color(0x99000000), blurRadius: 46, offset: Offset(-12, 0)),
              BoxShadow(color: Color(0x3348BFFF), blurRadius: 34, spreadRadius: -12),
            ],
          ),
          child: Stack(
            children: [
              PositionedDirectional(
                top: -95,
                end: -75,
                child: IgnorePointer(
                  child: Container(
                    width: 230,
                    height: 230,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [const Color(0x5548BFFF), Colors.transparent]),
                    ),
                  ),
                ),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(19, 16, 19, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 54,
                            height: 54,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(19),
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFF7BE0FF), Color(0xFF2688E8), Color(0xFF675CEB)],
                              ),
                              border: Border.all(color: Colors.white.withValues(alpha: .48)),
                              boxShadow: const [BoxShadow(color: Color(0x6645BFFF), blurRadius: 22)],
                            ),
                            child: const Center(child: Lumi(size: 43)),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('LUMI AI', style: TextStyle(fontSize: 19, letterSpacing: 1.1, fontWeight: FontWeight.w900, color: Color(0xFFF4FAFF))),
                                const SizedBox(height: 3),
                                Text(t['tagline']!, maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11, color: Color(0xFFB0C7E0))),
                              ],
                            ),
                          ),
                          _sidebarIconButton(Icons.close_rounded, t['dismiss']!, () => setState(() => switcherOpen = false)),
                        ],
                      ),
                      const SizedBox(height: 17),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: .055),
                          borderRadius: BorderRadius.circular(17),
                          border: Border.all(color: Colors.white.withValues(alpha: .12)),
                        ),
                        child: Row(
                          children: [
                            Container(width: 8, height: 8, decoration: const BoxDecoration(color: Color(0xFF58E2B0), shape: BoxShape.circle, boxShadow: [BoxShadow(color: Color(0x9958E2B0), blurRadius: 9)])),
                            const SizedBox(width: 9),
                            Expanded(child: Text(busy ? t['thinking']! : t['active'] ?? 'Ready', style: const TextStyle(color: Color(0xFFDCEBFA), fontSize: 12, fontWeight: FontWeight.w700))),
                            const Icon(Icons.auto_awesome_rounded, size: 17, color: Color(0xFF72CEFF)),
                          ],
                        ),
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          physics: const BouncingScrollPhysics(),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (pending.isNotEmpty) ...[
                                section(t['fileCenter']!, icon: Icons.folder_open_rounded),
                                _fileCard(pending.first, t['readyToSend']!, extraCount: pending.length - 1),
                                const SizedBox(height: 10),
                                Row(children: [
                                  Expanded(child: _actionCard(Icons.summarize_outlined, t['summarizeFile']!, () { setState(() => switcherOpen = false); send(t['summarizePrompt']!); })),
                                  const SizedBox(width: 9),
                                  Expanded(child: _actionCard(Icons.numbers_rounded, t['extractNumbers']!, () { setState(() => switcherOpen = false); send(t['extractPrompt']!); })),
                                ]),
                              ] else if (busy && msgs.isNotEmpty && msgs.last.user && msgs.last.files.isNotEmpty) ...[
                                section(t['fileCenter']!, icon: Icons.sync_rounded),
                                _fileCard(msgs.last.files.first, t['readingFile']!, extraCount: msgs.last.files.length - 1, reading: true),
                                if (taskDismissed) _panelRow(leading: const Icon(Icons.open_in_full_rounded, size: 19), label: t['followLive']!, onTap: () => setState(() { taskDismissed = false; switcherOpen = false; })),
                              ] else if (resultReady) ...[
                                section(t['resultReady']!, icon: Icons.task_alt_rounded),
                                _panelRow(leading: const Icon(Icons.vertical_align_bottom_rounded, size: 19), label: t['goToReply']!, onTap: () { setState(() => switcherOpen = false); _jumpToReply(); }),
                                _panelRow(leading: const Icon(Icons.copy_rounded, size: 19), label: t['copyLast']!, onTap: _copyLastReply),
                              ],
                              section(t['assistant']!, icon: Icons.hub_rounded),
                              _panelRow(
                                leading: const SizedBox(width: 34, height: 32, child: Lumi(size: 30)),
                                label: t['general']!, trailing: t['active'], highlighted: true,
                                onTap: () => setState(() => switcherOpen = false),
                              ),
                              if (threads.isNotEmpty) ...[
                                section(t['threadsSection']!, icon: Icons.forum_outlined),
                                for (final th in threads)
                                  GestureDetector(
                                    onLongPress: () => _deleteThread(th),
                                    child: _panelRow(
                                      leading: const Icon(Icons.chat_bubble_outline_rounded, size: 19),
                                      label: th.title, trailing: _dayLabel(th.ts),
                                      onTap: () => _loadThread(th),
                                    ),
                                  ),
                              ],
                              section(t['actionsSection']!, icon: Icons.bolt_rounded),
                              _panelRow(leading: const Icon(Icons.auto_awesome_motion_rounded, size: 19), label: t['workspace']!, trailing: t['active'], onTap: () { setState(() => switcherOpen = false); _openWorkspace(); }),
                              _panelRow(leading: const Icon(Icons.add_comment_rounded, size: 19), label: t['newchat']!, onTap: () { setState(() => switcherOpen = false); _newChat(); }),
                              _panelRow(leading: const Icon(Icons.copy_rounded, size: 19), label: t['copyLast']!, muted: _lastReply.isEmpty, onTap: _lastReply.isEmpty ? null : () { setState(() => switcherOpen = false); _copyLastReply(); }),
                              _panelRow(leading: const Icon(Icons.tune_rounded, size: 19), label: t['settings']!, onTap: () { setState(() => switcherOpen = false); _openSettings(); }),
                              section(t['soonSection']!, icon: Icons.auto_awesome_outlined),
                              _panelRow(leading: const Icon(Icons.edit_note_rounded, size: 19), label: t['writer']!, trailing: t['soon'], muted: true, onTap: () => _notice('soonMsg')),
                              _panelRow(leading: const Icon(Icons.image_outlined, size: 19), label: t['images']!, trailing: t['soon'], muted: true, onTap: () => _notice('soonMsg')),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(17),
                          gradient: const LinearGradient(colors: [Color(0x332D9FE8), Color(0x221A68C9)]),
                          border: Border.all(color: const Color(0x5577CFFF)),
                        ),
                        child: Row(children: [
                          const Icon(Icons.shield_moon_rounded, color: Color(0xFF7DD6FF), size: 18),
                          const SizedBox(width: 9),
                          Expanded(child: Text(widget.s.lang == 'ar' ? 'مساحتك الذكية، بتجربة أكثر هدوءاً' : 'Your intelligent space, thoughtfully designed', style: const TextStyle(color: Color(0xFFC9E6FF), fontSize: 10.5, fontWeight: FontWeight.w600))),
                          const Icon(Icons.arrow_forward_ios_rounded, color: Color(0xFF75CFFF), size: 12),
                        ]),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sidebarIconButton(IconData icon, String tooltip, VoidCallback action) => Tooltip(
    message: tooltip,
    child: Material(
      color: Colors.white.withValues(alpha: .075),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13), side: BorderSide(color: Colors.white.withValues(alpha: .15))),
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: action,
        child: SizedBox(width: 38, height: 38, child: Icon(icon, size: 19, color: const Color(0xFFD8EBFF))),
      ),
    ),
  );

  // The file card shows only what the app actually knows: name, type, size,
  // a real page count when the PDF exposes one, an image thumbnail when the
  // file is an image, and its current state. Nothing is estimated.
  Widget _fileCard(
    Attachment f,
    String stateLabel, {
    int extraCount = 0,
    bool reading = false,
  }) {
    final pages = pdfPages(f);
    final meta = StringBuffer(
      '${fileTypeLabel(t, f)} • ${fileSizeLabel(t, f.bytes.length)}',
    );
    if (pages != null) meta.write(' • $pages ${t['pageWord']}');
    if (extraCount > 0) meta.write(' • +$extraCount ${t['moreFiles']}');
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xAA18304A),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: .15)),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: f.isImage
                ? Image.memory(
                    f.bytes,
                    width: 52,
                    height: 52,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _fileThumbIcon(f),
                  )
                : _fileThumbIcon(f),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  f.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  meta.toString(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, color: Color(0xFF9FB5CF)),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: reading ? kAccent : const Color(0xFF1F9D55),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        stateLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: reading ? kAccent : const Color(0xFF1F9D55),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _fileThumbIcon(Attachment f) => Container(
    width: 52,
    height: 52,
    color: const Color(0x553F9DD8),
    child: Icon(
      f.mime == 'application/pdf'
          ? Icons.picture_as_pdf_outlined
          : f.isImage
          ? Icons.image_outlined
          : Icons.description_outlined,
      color: kAccent,
    ),
  );

  Widget _actionCard(IconData icon, String label, VoidCallback onTap) {
    return Material(
      color: const Color(0xAA1A3550),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: .16)),
          ),
          child: Column(
            children: [
              Icon(icon, size: 22, color: kAccent),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _panelRow({
    required Widget leading,
    required String label,
    String? trailing,
    bool highlighted = false,
    bool muted = false,
    VoidCallback? onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: highlighted ? const Color(0x553BADEB) : const Color(0x331A3450),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: highlighted ? const Color(0x6678D5FF) : Colors.white.withValues(alpha: .075))),
            child: Opacity(
            opacity: muted ? .48 : 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  leading,
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (trailing != null)
                    Flexible(
                      child: Text(
                        trailing,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: 11,
                          color: const Color(0xFF9FB4CE),
                        ),
                      ),
                    ),
                  if (highlighted)
                    const Icon(
                      Icons.check_circle_rounded,
                      size: 18,
                      color: kAccent,
                    ),
                ],
              ),
            ),
          ),
          ),
        ),
      ),
    );
  }

  Widget _top(bool empty) {
    if (empty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
        child: Row(
          children: [
            _glassIcon(const Icon(Icons.menu_rounded), () => setState(() => switcherOpen = true), tip: t['actions']),
            const SizedBox(width: 10),
            const Text(
              'Lumi AI',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const Spacer(),
            _glass(Icons.add_rounded, _newChat, tip: t['newchat']),
            _glass(Icons.tune_rounded, _openSettings, tip: t['settings']),
          ],
        ),
      );
    }
    // Dedicated header above the list. The mascot never overlays messages.
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      child: SizedBox(
        key: const ValueKey('lumi-pinned-header'),
        height: 120,
        child: Stack(
          alignment: Alignment.topCenter,
          children: [
            Row(
              textDirection: TextDirection.ltr,
              children: [
                _glassIcon(const Icon(Icons.arrow_back_rounded), () {
                  setState(() => browsingWelcome = true);
                }, tip: t['back']),
                const Spacer(),
                _topPill(),
              ],
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Hero(tag: 'lumi-mascot', child: _barLumi()),
                  const Text(
                    'Lumi AI',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF113B59),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // The cloud in the bar reports real state: plain when idle, thinking eyes
  // while composing, and a progress ring with the attachment type while a
  // file or image is being read. Tapping it during a dismissed read reopens
  // the task screen.
  Widget _barLumi() {
    final reading =
        busy && msgs.isNotEmpty && msgs.last.user && msgs.last.files.isNotEmpty;
    return GestureDetector(
      key: reading ? const Key('barCloud') : null,
      onTap: reading && taskDismissed
          ? () => setState(() => taskDismissed = false)
          : null,
      child: Transform.scale(
        scale: .78,
        child: _motionLumi(showLabel: false),
      ),
    );
  }

  void _newChat() {
    if (busy) return;
    _archiveCurrent();
    setState(() {
      msgs.clear();
      input.clear();
      pending.clear();
      browsingWelcome = false;
      resultReady = false;
    });
    _saveHistory();
  }

  Widget _topPill() {
    Widget item(IconData i, VoidCallback f, String tip) => Tooltip(
      message: tip,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: f,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
          child: Icon(i, size: 20, color: const Color(0xFFE5F3FF)),
        ),
      ),
    );
    return Material(
      color: const Color(0xAA193550),
      borderRadius: BorderRadius.circular(24),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          item(Icons.edit_outlined, _newChat, t['newchat']!),
          Container(width: 1, height: 18, color: Colors.white24),
          item(Icons.more_horiz_rounded, _openMore, t['actions']!),
        ],
      ),
    );
  }

  String get _lastReply =>
      msgs.lastWhere((m) => !m.user, orElse: () => Msg(false, '')).text;

  void _copyLastReply() {
    if (_lastReply.isEmpty) return;
    Clipboard.setData(ClipboardData(text: _lastReply));
    _notice('copied');
  }

  void _retryLastPrompt() {
    if (busy) return;
    final prompt = msgs.lastWhere(
      (m) => m.user && m.text.trim().isNotEmpty,
      orElse: () => Msg(true, ''),
    ).text.trim();
    if (prompt.isNotEmpty) send(prompt);
  }

  void _openMore() {
    final lastReply = msgs.lastWhere(
      (m) => !m.user,
      orElse: () => Msg(false, ''),
    );
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xF20D1D30),
      barrierColor: const Color(0xAA020812),
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.copy_rounded),
              title: Text(t['copyLast']!),
              enabled: lastReply.text.isNotEmpty,
              onTap: () {
                Clipboard.setData(ClipboardData(text: lastReply.text));
                Navigator.of(sheetContext).pop();
                _notice('copied');
              },
            ),
            ListTile(
              leading: const Icon(Icons.refresh_rounded),
              title: Text(t['retry']!),
              enabled: !busy && msgs.any((m) => m.user && m.text.trim().isNotEmpty),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _retryLastPrompt();
              },
            ),
            ListTile(
              leading: const Icon(Icons.tune_rounded),
              title: Text(t['settings']!),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _openSettings();
              },
            ),
            ListTile(
              leading: const Icon(Icons.copy_all_rounded),
              title: Text(t['copyAll']!),
              enabled: msgs.any((m) => m.text.isNotEmpty),
              onTap: () {
                Clipboard.setData(
                  ClipboardData(
                    text: formatTranscript(msgs, t['you']!, t['brandName']!),
                  ),
                );
                Navigator.of(sheetContext).pop();
                _notice('copied');
              },
            ),
          ],
        ),
      ),
    );
  }

  void _openWorkspace() {
    final lastObjective = msgs.lastWhere(
      (m) => m.user && m.text.trim().isNotEmpty,
      orElse: () => Msg(true, ''),
    ).text;
    final objective = TextEditingController(text: lastObjective);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0xCC02060B),
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheetContext).bottom),
        child: _workspaceSheet(sheetContext, objective),
      ),
    ).whenComplete(() {
      WidgetsBinding.instance.addPostFrameCallback((_) => objective.dispose());
    });
  }

  Widget _workspaceActivity(int currentStage) {
    final entries = [
      (Icons.lightbulb_outline_rounded, t['plan']!, t['started']!),
      (Icons.auto_awesome_rounded, t['working']!, t['workingDetail']!),
      (Icons.fact_check_outlined, t['review']!, t['reviewDetail']!),
      (Icons.task_alt_rounded, t['done']!, t['doneDetail']!),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 4),
      decoration: BoxDecoration(
        color: const Color(0x221B3550),
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t['activity']!, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFFB9D2EA))),
          const SizedBox(height: 8),
          for (var i = 0; i < entries.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(i <= currentStage ? entries[i].$1 : Icons.radio_button_unchecked_rounded, size: 17, color: i <= currentStage ? kAccent : const Color(0xFF647A92)),
                  const SizedBox(width: 9),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(entries[i].$2, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: i <= currentStage ? Colors.white : const Color(0xFF71869B))), if (i == currentStage) Padding(padding: const EdgeInsets.only(top: 2), child: Text(entries[i].$3, style: const TextStyle(fontSize: 11, color: Color(0xFF9FB5CF))))])),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _workspaceSheet(BuildContext sheetContext, TextEditingController objective) {
    final hasTask = msgs.any((m) => m.user && m.text.trim().isNotEmpty);
    final currentStage = busy ? 1 : resultReady || _lastReply.isNotEmpty ? 3 : hasTask ? 2 : 0;
    Widget stage(int index, IconData icon, String label) {
      final complete = index < currentStage;
      final active = index == currentStage;
      final color = complete || active ? kAccent : const Color(0xFF6E8298);
      return Expanded(
        child: Column(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: active ? const Color(0x33268FE8) : const Color(0x221B3550),
                border: Border.all(color: color.withValues(alpha: active ? .9 : .45)),
              ),
              child: Icon(complete ? Icons.check_rounded : icon, size: 19, color: color),
            ),
            const SizedBox(height: 7),
            Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w700)),
          ],
        ),
      );
    }

    Widget quick(String label, IconData icon, String prompt) => Expanded(
      child: Material(
        color: const Color(0x331D3A55),
        borderRadius: BorderRadius.circular(15),
        child: InkWell(
          borderRadius: BorderRadius.circular(15),
          onTap: () {
            Navigator.pop(sheetContext);
            send(prompt);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 13),
            child: Column(children: [Icon(icon, color: kAccent, size: 21), const SizedBox(height: 6), Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700))]),
          ),
        ),
      ),
    );

    Widget mode(String label, IconData icon, String instruction) => ActionChip(
      avatar: Icon(icon, size: 16, color: kAccent),
      label: Text(label),
      backgroundColor: const Color(0x331B3550),
      side: const BorderSide(color: Color(0x335E9AC7)),
      shape: const StadiumBorder(),
      onPressed: () {
        final current = objective.text.trim();
        objective.text = current.isEmpty ? instruction : '$instruction\n\n$current';
        objective.selection = TextSelection.collapsed(offset: objective.text.length);
      },
    );

    return Container(
      constraints: const BoxConstraints(maxHeight: 680),
      decoration: const BoxDecoration(
        color: Color(0xFF0D1824),
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        border: Border(top: BorderSide(color: Color(0x4478CFFF))),
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: Container(width: 42, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(5)))),
              const SizedBox(height: 18),
              Row(children: [
                Container(width: 46, height: 46, decoration: BoxDecoration(color: const Color(0x33268FE8), borderRadius: BorderRadius.circular(15)), child: const Icon(Icons.auto_awesome_motion_rounded, color: Color(0xFF72CEFF))),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t['workspace']!, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900)), const SizedBox(height: 3), Text(t['workspaceSub']!, style: const TextStyle(color: Color(0xFF9FB5CF), fontSize: 12.5))])),
                IconButton(onPressed: () => Navigator.pop(sheetContext), icon: const Icon(Icons.close_rounded)),
              ]),
              const SizedBox(height: 22),
              Text(t['taskOverview']!, style: const TextStyle(fontSize: 13, color: Color(0xFF9FB5CF), fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              Row(children: [stage(0, Icons.lightbulb_outline_rounded, t['plan']!), stage(1, Icons.play_circle_outline_rounded, t['working']!), stage(2, Icons.fact_check_outlined, t['review']!), stage(3, Icons.task_alt_rounded, t['done']!)]),
              const SizedBox(height: 22),
              _workspaceActivity(currentStage),
              const SizedBox(height: 20),
              Text(t['currentTask']!, style: const TextStyle(fontSize: 13, color: Color(0xFF9FB5CF), fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text(t['smartModes']!, style: const TextStyle(fontSize: 11.5, color: Color(0xFF8FA9C2), fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 2, children: [
                mode(t['modeWrite']!, Icons.edit_note_rounded, widget.s.lang == 'ar' ? 'اكتب نتيجة احترافية وواضحة مع نبرة مناسبة' : 'Write a polished result with the right tone'),
                mode(t['modeAnalyze']!, Icons.analytics_outlined, widget.s.lang == 'ar' ? 'حلّل المعطيات واستخرج الأنماط والمخاطر والفرص' : 'Analyze the inputs and extract patterns, risks and opportunities'),
                mode(t['modePlan']!, Icons.route_rounded, widget.s.lang == 'ar' ? 'ضع خطة عملية خطوة بخطوة مع أولويات واضحة' : 'Create a practical step-by-step plan with priorities'),
                mode(t['modeResearch']!, Icons.travel_explore_rounded, widget.s.lang == 'ar' ? 'ابحث وقارن واذكر مصادر المعلومات والافتراضات' : 'Research, compare, and state sources and assumptions'),
                mode(t['predictive']!, Icons.insights_rounded, widget.s.lang == 'ar' ? 'أجرِ تحليلًا تنبؤيًا مع اتجاهات وسيناريوهات وافتراضات ودرجة ثقة، واذكر أن النتيجة تقديرية' : 'Run a predictive analysis with trends, scenarios, assumptions and confidence; state that it is an estimate'),
                mode(t['codeTemplate']!, Icons.code_rounded, widget.s.lang == 'ar' ? 'ولّد كودًا قابلًا للتشغيل مع اللغة والملفات والاختبارات وشرح الاستخدام' : 'Generate runnable code with the language, files, tests and usage instructions'),
              ]),
              const SizedBox(height: 8),
              TextField(
                controller: objective,
                minLines: 3,
                maxLines: 5,
                autofocus: !hasTask,
                decoration: InputDecoration(labelText: t['taskObjective'], hintText: t['taskHint'], alignLabelWithHint: true, filled: true, fillColor: const Color(0x331B3550), border: OutlineInputBorder(borderRadius: BorderRadius.circular(17), borderSide: const BorderSide(color: Color(0x335E9AC7))), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(17), borderSide: const BorderSide(color: Color(0x335E9AC7)))),
              ),
              const SizedBox(height: 9),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(color: const Color(0x221B3550), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white10)),
                child: Row(children: [
                  const Icon(Icons.account_tree_outlined, size: 17, color: Color(0xFF72CEFF)),
                  const SizedBox(width: 8),
                  Text(t['context']!, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFFB9D2EA))),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${msgs.length} ${t['messagesCount']}  •  ${pending.length + msgs.fold<int>(0, (sum, m) => sum + m.files.length)} ${t['filesCount']}',
                      textAlign: TextAlign.end,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10.5, color: Color(0xFF8FA9C2)),
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: 10),
              SizedBox(width: double.infinity, child: FilledButton.icon(
                onPressed: () {
                  final text = objective.text.trim();
                  if (text.isEmpty) return;
                  Navigator.pop(sheetContext);
                  send(text);
                },
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(t['startTask']!),
              )),
              const SizedBox(height: 20),
              Text(t['quickActions']!, style: const TextStyle(fontSize: 13, color: Color(0xFF9FB5CF), fontWeight: FontWeight.w800)),
              const SizedBox(height: 9),
              Row(children: [quick(t['summarizeFile']!, Icons.summarize_outlined, t['summarizePrompt']!), const SizedBox(width: 8), quick(t['analyze']!, Icons.analytics_outlined, widget.s.lang == 'ar' ? 'حلّل هذا المحتوى واستخرج أهم النقاط' : 'Analyze this content and extract the key points'), const SizedBox(width: 8), quick(t['extractNumbers']!, Icons.numbers_rounded, t['extractPrompt']!)]),
              const SizedBox(height: 18),
              Text(t['templates']!, style: const TextStyle(fontSize: 13, color: Color(0xFF9FB5CF), fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Wrap(spacing: 7, runSpacing: 3, children: [
                mode(t['contentTemplate']!, Icons.article_outlined, widget.s.lang == 'ar' ? 'أنشئ محتوى جاهزًا للنشر مع عنوان ونقاط رئيسية' : 'Create publish-ready content with a title and key points'),
                mode(t['compareTemplate']!, Icons.compare_arrows_rounded, widget.s.lang == 'ar' ? 'قارن الخيارات في جدول مع المزايا والعيوب والتوصية' : 'Compare the options in a table with pros, cons and a recommendation'),
                mode(t['projectTemplate']!, Icons.account_tree_rounded, widget.s.lang == 'ar' ? 'ابنِ خطة مشروع بمراحل ومخرجات ومخاطر ومواعيد' : 'Build a project plan with phases, outputs, risks and timing'),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                quick(t['predictive']!, Icons.insights_rounded, widget.s.lang == 'ar' ? 'حلّل البيانات المرفقة أو المذكورة، استخرج الاتجاهات، قدّم توقعات وسيناريو متفائل وأساسي ومتشائم، واذكر الافتراضات ودرجة الثقة وأن التوقعات ليست ضمانًا' : 'Analyze the provided data, find trends, give optimistic, base and pessimistic forecasts, state assumptions and confidence, and clarify that forecasts are not guarantees'),
                const SizedBox(width: 8),
                quick(t['codeTemplate']!, Icons.code_rounded, widget.s.lang == 'ar' ? 'ولّد كودًا كاملًا قابلًا للتشغيل. اسأل عن اللغة إن لم أحددها، اقترح بنية الملفات، اكتب الاختبارات، واشرح خطوات التشغيل والمخاطر الأمنية' : 'Generate complete runnable code. Ask for the language if missing, propose the file structure, write tests, and explain setup and security risks'),
              ]),
              const SizedBox(height: 6),
              Text('${t['predictiveNote']}  ${t['codeNote']}', style: const TextStyle(fontSize: 10.5, color: Color(0xFF7F95AA), height: 1.35)),
              const SizedBox(height: 20),
              Text(t['outputs']!, style: const TextStyle(fontSize: 13, color: Color(0xFF9FB5CF), fontWeight: FontWeight.w800)),
              const SizedBox(height: 9),
              Container(width: double.infinity, padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: const Color(0x221B3550), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white12)), child: _lastReply.isEmpty ? Text(t['noOutputs']!, style: const TextStyle(color: Color(0xFF899DB4), fontSize: 12.5)) : Row(children: [const Icon(Icons.description_outlined, color: kAccent), const SizedBox(width: 10), Expanded(child: Text(_lastReply, maxLines: 2, overflow: TextOverflow.ellipsis)), IconButton(onPressed: _copyLastReply, icon: const Icon(Icons.copy_rounded, size: 19))])),
            ],
          ),
        ),
      ),
    );
  }

  Widget _glassIcon(Widget icon, VoidCallback f, {String? tip}) => Tooltip(
    message: tip ?? '',
    child: Material(
      color: const Color(0xAA193550),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: f,
        child: Padding(padding: const EdgeInsets.all(10), child: icon),
      ),
    ),
  );

  Widget _glass(IconData i, VoidCallback f, {String? tip}) => Tooltip(
    message: tip ?? '',
    child: Material(
      color: const Color(0xAA193550),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: f,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Icon(i, size: 20, color: const Color(0xFFE5F3FF)),
        ),
      ),
    ),
  );

  Widget _motionWelcome() => ValueListenableBuilder<bool>(
    valueListenable: _lumiComposing,
    builder: (_, composing, _) => LumiMotion(
      arabic: widget.s.lang == 'ar',
      large: true,
      clip: composing ? LumiClip.attentive : LumiClip.greeting,
    ),
  );

  LumiClip _motionClip(bool composing) {
    if (_lumiError) return LumiClip.error;
    if (_lumiReply != null && msgs.contains(_lumiReply)) return LumiClip.writing;
    if (busy) {
      final reading =
          msgs.isNotEmpty && msgs.last.user && msgs.last.files.isNotEmpty;
      return reading ? LumiClip.processing : LumiClip.thinking;
    }
    if (composing) return LumiClip.attentive;
    if (_lumiCelebrating && msgs.isNotEmpty && !msgs.last.user) {
      return LumiClip.ready;
    }
    if (_lumiSleeping) return LumiClip.sleeping;
    return LumiClip.idle;
  }

  Widget _motionLumi({bool showLabel = true}) => ValueListenableBuilder<bool>(
    valueListenable: _lumiComposing,
    builder: (_, composing, _) => LumiMotion(
      arabic: widget.s.lang == 'ar',
      showLabel: showLabel,
      clip: _motionClip(composing),
    ),
  );

  Widget _welcome() => LayoutBuilder(
    builder: (_, c) => SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: c.maxHeight),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const SizedBox(height: 10),
            Hero(tag: 'lumi-mascot', child: _motionWelcome()),
            Padding(
              padding: const EdgeInsets.fromLTRB(26, 40, 26, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t['hi']!,
                    style: const TextStyle(
                      fontSize: 40,
                      fontWeight: FontWeight.w900,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    t['sub']!,
                    style: const TextStyle(fontSize: 15, color: Color(0xFFB8CBE0)),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final k in ['c1', 'c2', 'c3'])
                        ActionChip(
                          label: Text(t[k]!),
                          backgroundColor: const Color(0xAA1B3A58),
                          side: BorderSide.none,
                          shape: const StadiumBorder(),
                          onPressed: () => k == 'c1' ? send(t['c1']!) : pick(),
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _openWorkspace,
                      icon: const Icon(Icons.auto_awesome_motion_rounded, size: 18),
                      label: Text(t['workspace']!),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFBCE8FF),
                        side: const BorderSide(color: Color(0x6678CFFF)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                    ),
                  ),
                  if (browsingWelcome && msgs.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    ActionChip(
                      avatar: const Icon(Icons.forum_outlined, size: 18),
                      label: Text(t['backToChat']!),
                      backgroundColor: const Color(0xAA1B3A58),
                      side: const BorderSide(color: Colors.white24),
                      shape: const StadiumBorder(),
                      onPressed: () => setState(() {
                        browsingWelcome = false;
                        resultReady = false;
                      }),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _list() => ListView.builder(
    key: const ValueKey('lumi-chat-list'),
    controller: scroll,
    padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
    itemCount: msgs.length + (busy ? 1 : 0),
    itemBuilder: (_, i) {
      if (i == msgs.length) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              const _Pulse(),
              const SizedBox(width: 10),
              Text(
                t['thinking']!,
                style: const TextStyle(color: Color(0xFF9FB4CE)),
              ),
            ],
          ),
        );
      }
      final m = msgs[i];
      if (m.user) {
        return Align(
          alignment: AlignmentDirectional.centerEnd,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: Container(
            margin: const EdgeInsets.symmetric(vertical: 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            constraints: const BoxConstraints(maxWidth: 520),
            decoration: BoxDecoration(
              color: const Color(0x881A3550),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withValues(alpha: .14)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final f in m.files)
                  f.isImage
                      ? Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.memory(
                              f.bytes,
                              height: 140,
                              errorBuilder: (_, _, _) => Text(f.name),
                            ),
                          ),
                        )
                      : Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.description_outlined, size: 16),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  f.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                if (m.text.isNotEmpty)
                  SelectableText(m.text, style: const TextStyle(fontSize: 15)),
              ],
            ),
              ),
            ),
          ),
        );
      }
      final isLastReply =
          i == msgs.length - 1 && !busy && !identical(m, _lumiReply);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: const Color(0x33268FE8),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0x5578CFFF)),
                  ),
                  child: const Center(child: Lumi(size: 24)),
                ),
                const SizedBox(width: 9),
                Text('Lumi AI', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFFB9D8F1))),
                if (busy && i == msgs.length - 1) ...[
                  const SizedBox(width: 7),
                  const _Pulse(),
                ],
              ],
            ),
            const SizedBox(height: 7),
            GestureDetector(
              onLongPress: () {
                Clipboard.setData(ClipboardData(text: m.text));
                _notice('copied');
              },
              child: TweenAnimationBuilder<double>(
                key: ObjectKey(m),
                tween: Tween(begin: identical(m, _lumiReply) ? .40 : 1, end: 1),
                duration: identical(m, _lumiReply)
                    ? const Duration(milliseconds: 700)
                    : Duration.zero,
                builder: (_, progress, child) => Opacity(
                  opacity: progress,
                  child: Transform.translate(
                    offset: Offset(0, (1 - progress) * 5),
                    child: child,
                  ),
                ),
                child: MdView(
                  m.text,
                  leadEmphasis: true,
                  base: TextStyle(
                    fontSize: 16.5,
                    height: 1.55,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFFD5E3F2),
                  ),
                ),
              ),
            ),
            if (isLastReply)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final k in ['more', 'shorter', 'makePlan', 'extractTasks'])
                      ActionChip(
                        label: Text(t[k]!),
                        backgroundColor: const Color(0xFF1B3550),
                        side: const BorderSide(color: Colors.white24),
                        shape: const StadiumBorder(),
                        onPressed: () => send(t[k]!),
                      ),
                    ActionChip(
                      avatar: const Icon(Icons.refresh_rounded, size: 16),
                      label: Text(t['retry']!),
                      backgroundColor: const Color(0xFF1B3550),
                      side: const BorderSide(color: Colors.white24),
                      shape: const StadiumBorder(),
                      onPressed: _retryLastPrompt,
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    },
  );

  Widget _composer() => Padding(
    padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
        child: Container(
      decoration: BoxDecoration(
        color: const Color(0xAA142B43),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: Colors.white.withValues(alpha: .22)),
        boxShadow: [
          BoxShadow(
            color: const Color(0x99000000),
            blurRadius: 30,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (pending.isNotEmpty)
            SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final f in pending)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: InputChip(
                        label: Text(f.name, overflow: TextOverflow.ellipsis),
                        onDeleted: () => setState(() => pending.remove(f)),
                      ),
                    ),
                ],
              ),
            ),
          TextField(
            controller: input,
            enabled: !busy,
            minLines: 1,
            maxLines: 5,
            onSubmitted: (_) => send(),
            decoration: InputDecoration(
              hintText: t['hint'],
              hintStyle: const TextStyle(color: Color(0xFF91A9C4)),
              border: InputBorder.none,
              isDense: true,
            ),
          ),
          Row(
            children: [
              Tooltip(
                message: widget.s.lang == 'ar' ? 'إرفاق ملف أو صورة' : 'Attach a file or image',
                child: IconButton(
                  onPressed: busy ? null : pick,
                  icon: const Icon(Icons.add_rounded),
                ),
              ),
              Flexible(child: _modeSelector()),
              const Spacer(),
              Tooltip(
                message: widget.s.lang == 'ar' ? 'إرسال' : 'Send',
                child: Material(
                  color: const Color(0xFF268FE8),
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => send(),
                    child: const Padding(
                      padding: EdgeInsets.all(11),
                      child: Icon(
                        Icons.arrow_upward_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
        ),
      ),
    ),
  );

  /// Compact thinking-mode picker in the composer. Auto is the default; any
  /// other choice is a manual override passed to the cognitive core.
  Widget _modeSelector() {
    final auto = _mode == CognitiveMode.auto;
    final label = auto && _lastAutoMode != null
        ? '${t['mode_auto']} · ${t['mode_${_lastAutoMode!.name}']}'
        : t['mode_${_mode.name}']!;
    return PopupMenuButton<CognitiveMode>(
      key: const ValueKey('lumi-mode-selector'),
      tooltip: t['modeTip'],
      enabled: !busy,
      initialValue: _mode,
      color: const Color(0xFF10243A),
      onSelected: (m) => setState(() {
        _mode = m;
        _lastAutoMode = null;
      }),
      itemBuilder: (_) => [
        for (final m in CognitiveMode.values)
          PopupMenuItem<CognitiveMode>(
            key: ValueKey('lumi-mode-${m.name}'),
            value: m,
            child: Text(
              t['mode_${m.name}']!,
              textDirection: _dir,
              style: const TextStyle(color: Color(0xFFDCEBFA)),
            ),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: auto
              ? Colors.white.withValues(alpha: .06)
              : const Color(0x33268FE8),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: .18)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.psychology_rounded,
              size: 16,
              color: Color(0xFFB9D3EE),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12.5, color: Color(0xFFDCEBFA)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openSettings() {
    if (kLumiVisualPreview) {
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          content: Text(
            widget.s.lang == 'ar'
                ? 'معاينة لومي للتصميم فقط. الذكاء الاصطناعي غير متصل.'
                : 'LUMI design preview only. AI is not connected.',
          ),
        ),
      );
      return;
    }
    final s = widget.s;
    final key = TextEditingController(text: s.apiKey);
    final model = TextEditingController(text: s.model);
    var obscure = true;
    var testing = false;
    String? testResult;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF10243A),
      barrierColor: const Color(0xAA020812),
      shape: const RoundedRectangleBorder(
        side: BorderSide(color: Colors.white24),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          Future<void> runTest() async {
            if (testing) return;
            setSheet(() {
              testing = true;
              testResult = null;
            });
            final probe = Settings(
              baseUrl: s.baseUrl,
              apiKey: key.text,
              model: s.proxied ? s.model : model.text,
              lang: s.lang,
            );
            try {
              final call = widget.pingWith;
              await (call == null ? AiClient(probe).ping() : call(probe));
              if (!ctx.mounted) return;
              setSheet(() => testResult = 'testOk');
            } catch (e) {
              if (!ctx.mounted) return;
              setSheet(
                () => testResult = switch (e) {
                  AiException(message: 'auth') =>
                    s.proxied ? 'authCode' : 'auth',
                  AiException(message: 'network') => 'network',
                  AiException(message: 'http 429') => 'quota',
                  AiException(message: 'free:pdf') => 'fileBusy',
                  AiException(message: 'free:vision') => 'fileBusy',
                  AiException(message: 'free:text') => 'freeBusy',
                  _ => 'badReply',
                },
              );
            } finally {
              if (ctx.mounted) setSheet(() => testing = false);
            }
          }

          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              20,
              20,
              20 + MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t['settings']!,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: key,
                    obscureText: obscure,
                    onChanged: (_) => setSheet(() {}),
                    decoration: InputDecoration(
                      labelText: s.proxied ? t['code'] : t['key'],
                      suffixIcon: IconButton(
                        tooltip: obscure ? t['showKey']! : t['hideKey']!,
                        icon: Icon(
                          obscure
                              ? Icons.visibility_rounded
                              : Icons.visibility_off_rounded,
                          size: 20,
                        ),
                        onPressed: () => setSheet(() => obscure = !obscure),
                      ),
                    ),
                  ),
                  if (!s.proxied &&
                      key.text.trim().isNotEmpty &&
                      !plausibleKey(key.text))
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        t['keyShape']!,
                        style: TextStyle(
                          color: Colors.orange.shade800,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  if (s.proxied)
                    Text(
                      t['temporaryCode']!,
                      style: const TextStyle(fontSize: 12),
                    ),
                  if (!s.proxied) ...[
                    TextField(
                      controller: model,
                      decoration: InputDecoration(labelText: t['model']),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      t['note']!,
                      style: TextStyle(
                        color: const Color(0xFF9FB4CE),
                        fontSize: 12,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      if (!testing)
                        TextButton.icon(
                          icon: const Icon(
                            Icons.wifi_tethering_rounded,
                            size: 18,
                          ),
                          label: Text(t['testConnection']!),
                          onPressed: runTest,
                        )
                      else
                        Row(
                          children: [
                            const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              t['testing']!,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ],
                        ),
                      const Spacer(),
                      TextButton(
                        onPressed: () => setSheet(() {
                          key.clear();
                          testResult = null;
                        }),
                        child: Text(t['clearKey']!),
                      ),
                    ],
                  ),
                  if (testResult != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        t[testResult]!,
                        style: TextStyle(
                          color: testResult == 'testOk'
                              ? Colors.green.shade700
                              : Colors.red.shade700,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () async {
                          final next = Settings(
                            baseUrl: s.baseUrl,
                            apiKey: s.apiKey,
                            model: s.model,
                            lang: s.lang == 'ar' ? 'en' : 'ar',
                          );
                          try {
                            await next.save();
                            s.lang = next.lang;
                            widget.onChanged();
                            if (ctx.mounted) Navigator.pop(ctx);
                          } catch (_) {
                            if (ctx.mounted) {
                              setSheet(() => testResult = 'storageError');
                            }
                          }
                        },
                        child: Text(t['lang']!),
                      ),
                      const Spacer(),
                      FilledButton(
                        onPressed: () async {
                          final next = Settings(
                            baseUrl: s.baseUrl,
                            apiKey: key.text,
                            model: s.proxied ? s.model : model.text,
                            lang: s.lang,
                          );
                          try {
                            await next.save();
                            s.apiKey = next.apiKey;
                            s.model = next.model;
                            widget.onChanged();
                            if (ctx.mounted) Navigator.pop(ctx);
                          } catch (_) {
                            if (ctx.mounted) {
                              setSheet(() => testResult = 'storageError');
                            }
                          }
                        },
                        child: Text(t['save']!),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Pulse extends StatefulWidget {
  const _Pulse();
  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: Tween(begin: .3, end: 1.0).animate(c),
    child: Container(
      width: 10,
      height: 10,
      decoration: const BoxDecoration(color: kAccent, shape: BoxShape.circle),
    ),
  );
}
