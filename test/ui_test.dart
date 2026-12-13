import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lumiai/ai.dart';
import 'support/fake_secret_store.dart';
import 'package:lumiai/main.dart';

Future<void> pumpFrames(WidgetTester tester, {int count = 5}) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('renders welcome', (t) async {
    Settings.secretStore = FakeSecretStore();
    SharedPreferences.setMockInitialValues({});
    await t.binding.setSurfaceSize(const Size(392, 848));
    await t.pumpWidget(const LumiApp());
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('هلا!'), findsOneWidget);
  });

  testWidgets('opens and closes the workspace from the welcome screen', (t) async {
    Settings.secretStore = FakeSecretStore();
    SharedPreferences.setMockInitialValues({});
    await t.binding.setSurfaceSize(const Size(392, 848));
    await t.pumpWidget(const LumiApp());
    await t.pump(const Duration(milliseconds: 500));

    await t.tap(find.widgetWithText(OutlinedButton, 'مساحة العمل'));
    await pumpFrames(t);
    expect(find.text('خطة المهمة'), findsOneWidget);
    expect(find.text('المهمة الحالية'), findsOneWidget);

    await t.tapAt(const Offset(196, 50));
    await pumpFrames(t);
    expect(find.text('خطة المهمة'), findsNothing);
    expect(find.text('هلا!'), findsOneWidget);
  });
}
