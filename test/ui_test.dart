import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lumiai/ai.dart';
import 'support/fake_secret_store.dart';
import 'package:lumiai/main.dart';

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

    await t.tap(find.text('مساحة العمل'));
    await t.pumpAndSettle();
    expect(find.text('خطة المهمة'), findsOneWidget);
    expect(find.text('المهمة الحالية'), findsOneWidget);

    await t.tap(find.byIcon(Icons.close_rounded).last);
    await t.pumpAndSettle();
    expect(find.text('خطة المهمة'), findsNothing);
    expect(find.text('هلا!'), findsOneWidget);
  });
}
