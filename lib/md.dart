import 'package:material_ui/material_ui.dart';

/// Minimal markdown rendering for assistant replies: headings, bullets,
/// numbered lists, fenced code blocks, **bold** and `code` spans.
class MdView extends StatelessWidget {
  final String text;
  final TextStyle base;
  final bool leadEmphasis;
  const MdView(this.text, {super.key, required this.base, this.leadEmphasis = false});

  @override
  Widget build(BuildContext context) {
    final blocks = <Widget>[];
    final lines = text.split('\n');
    var inCode = false;
    var leadPending = leadEmphasis;
    final codeBuf = StringBuffer();
    for (final raw in lines) {
      final t = raw.trim();
      if (t.startsWith('```')) {
        if (inCode) {
          blocks.add(_codeBlock(codeBuf.toString().trimRight()));
          codeBuf.clear();
        }
        inCode = !inCode;
        continue;
      }
      if (inCode) {
        codeBuf.writeln(raw);
        continue;
      }
      if (t.isEmpty) {
        blocks.add(const SizedBox(height: 10));
        continue;
      }
      final heading = RegExp(r'^(#{1,3})\s+(.*)$').firstMatch(t);
      if (heading != null) {
        leadPending = false;
        final level = heading.group(1)!.length;
        blocks.add(
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 2),
            child: _inline(
              heading.group(2)!,
              base.copyWith(
                fontSize: (base.fontSize ?? 16) + (4 - level) * 2,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        );
        continue;
      }
      final bullet = RegExp(r'^[-*•]\s+(.*)$').firstMatch(t);
      final numbered = RegExp(r'^(\d+)[.)]\s+(.*)$').firstMatch(t);
      if (bullet != null || numbered != null) {
        leadPending = false;
        final marker = bullet != null ? '•' : '${numbered!.group(1)}.';
        final body = bullet != null ? bullet.group(1)! : numbered!.group(2)!;
        blocks.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 24, child: Text(marker, style: base)),
                Expanded(child: _inline(body, base)),
              ],
            ),
          ),
        );
        continue;
      }
      var style = base;
      if (leadPending && t.length <= 90) {
        style = base.copyWith(fontSize: 20.5, fontWeight: FontWeight.w800, color: Colors.black);
      }
      leadPending = false;
      blocks.add(_inline(t, style));
    }
    if (codeBuf.isNotEmpty) {
      blocks.add(_codeBlock(codeBuf.toString().trimRight()));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: blocks,
    );
  }

  Widget _codeBlock(String code) => Container(
    width: double.infinity,
    margin: const EdgeInsets.symmetric(vertical: 6),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFF0F172A),
      borderRadius: BorderRadius.circular(12),
    ),
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Text(
        code,
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 13,
          height: 1.5,
          color: Color(0xFFE2E8F0),
        ),
      ),
    ),
  );

  Widget _inline(String s, TextStyle style) {
    final spans = <InlineSpan>[];
    final re = RegExp(r'\*\*(.+?)\*\*|`([^`]+)`');
    var i = 0;
    for (final m in re.allMatches(s)) {
      if (m.start > i) spans.add(TextSpan(text: s.substring(i, m.start)));
      if (m.group(1) != null) {
        spans.add(
          TextSpan(
            text: m.group(1),
            style: style.copyWith(fontWeight: FontWeight.w900),
          ),
        );
      } else {
        spans.add(
          TextSpan(
            text: m.group(2),
            style: style.copyWith(
              fontFamily: 'monospace',
              fontSize: (style.fontSize ?? 16) - 1.5,
              backgroundColor: const Color(0x14000000),
            ),
          ),
        );
      }
      i = m.end;
    }
    if (spans.isEmpty) return Text(s, style: style);
    if (i < s.length) spans.add(TextSpan(text: s.substring(i)));
    return Text.rich(TextSpan(style: style, children: spans));
  }
}
