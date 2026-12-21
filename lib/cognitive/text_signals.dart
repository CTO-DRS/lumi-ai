/// Deterministic Arabic and English text normalisation and keyword matching
/// shared by the intent classifier and the complexity estimator.
///
/// Arabic text is folded so spelling variants match the same keyword:
/// diacritics and tatweel are removed, alef forms become a bare alef, alef
/// maqsura becomes ya, ta marbuta becomes ha, and Arabic-Indic digits become
/// ASCII digits. Words are also tried without the common attached prefixes
/// (و، ف، ب، ل، ك، ال) so "والبرمجة" still matches the stem "برمج".
library;

final _diacritics = RegExp('[\u064B-\u0652\u0670\u0640]');
final _nonWord = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

const _arabicPrefixes = [
  'وال',
  'بال',
  'فال',
  'كال',
  'لل',
  'ال',
  'و',
  'ف',
  'ب',
  'ل',
  'ك',
];

/// Folds [input] to the comparison form used by every cognitive heuristic.
String normalizeText(String input) {
  final b = StringBuffer();
  for (final r in input.toLowerCase().replaceAll(_diacritics, '').runes) {
    switch (r) {
      case 0x0623 || 0x0625 || 0x0622 || 0x0671: // أ إ آ ٱ
        b.writeCharCode(0x0627);
      case 0x0649: // ى
        b.writeCharCode(0x064A);
      case 0x0629: // ة
        b.writeCharCode(0x0647);
      case >= 0x0660 && <= 0x0669: // ٠-٩
        b.writeCharCode(0x30 + r - 0x0660);
      case >= 0x06F0 && <= 0x06F9: // ۰-۹
        b.writeCharCode(0x30 + r - 0x06F0);
      case 0x061F: // ؟
        b.write('?');
      case 0x060C: // ،
        b.write(',');
      default:
        b.writeCharCode(r);
    }
  }
  return b.toString();
}

bool _isArabic(String w) =>
    w.isNotEmpty && w.codeUnitAt(0) >= 0x0600 && w.codeUnitAt(0) <= 0x06FF;

/// A message prepared once for many keyword lookups.
class TextSignals {
  final String raw;
  final String normalized;
  final List<String> words;
  final List<Set<String>> _variants;

  TextSignals._(this.raw, this.normalized, this.words, this._variants);

  factory TextSignals(String raw) {
    final n = normalizeText(raw);
    final words = n.split(_nonWord).where((w) => w.isNotEmpty).toList();
    final variants = [
      for (final w in words)
        {
          w,
          if (_isArabic(w))
            for (final p in _arabicPrefixes)
              if (w.startsWith(p) && w.length - p.length >= 2)
                w.substring(p.length),
        },
    ];
    return TextSignals._(raw, n, words, variants);
  }

  int get wordCount => words.length;

  /// Space-joined word form, used for multi-word phrase lookups.
  late final String _joined = ' ${words.join(' ')} ';

  /// True when [keyword] occurs. A single-word keyword is a stem: it matches
  /// any word (or prefix-stripped word) that starts with it. A keyword with a
  /// space is a phrase and must appear starting at a word boundary. A keyword
  /// written with a leading `=` must equal a whole word (`=hi` does not match
  /// "history").
  bool has(String keyword) {
    var k = normalizeText(keyword).trim();
    final exact = k.startsWith('=');
    if (exact) k = k.substring(1);
    if (k.isEmpty) return false;
    if (k.contains(' ')) {
      return exact ? _joined.contains(' $k ') : _joined.contains(' $k');
    }
    for (final v in _variants) {
      for (final w in v) {
        if (exact ? w == k : w.startsWith(k)) return true;
      }
    }
    return false;
  }

  /// Number of distinct keywords from [keywords] present in the message.
  int count(Iterable<String> keywords) {
    var n = 0;
    for (final k in keywords) {
      if (has(k)) n++;
    }
    return n;
  }

  int get questionMarks => '?'.allMatches(normalized).length;
}
