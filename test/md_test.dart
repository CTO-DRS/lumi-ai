import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumiai/md.dart';

void main() {
  testWidgets('renders headings, bullets, bold and code', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MdView(
            '**ملخص** سريع\n\n## التوصية\n- نقطة أولى\n- نقطة ثانية\n1. خطوة\n`رمز`\n\n```\ncode line\n```',
            base: const TextStyle(fontSize: 16),
          ),
        ),
      ),
    );
    expect(find.text('التوصية'), findsOneWidget);
    expect(find.text('•'), findsNWidgets(2));
    expect(find.text('1.'), findsOneWidget);
    expect(find.text('code line'), findsOneWidget);
    expect(find.textContaining('سريع'), findsOneWidget);
  });

  testWidgets('plain text stays a single text widget', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: MdView('just a reply', base: TextStyle(fontSize: 16))),
      ),
    );
    expect(find.text('just a reply'), findsOneWidget);
  });
}
