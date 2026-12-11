import 'package:chit_manager/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('App boots to Host Setup on fresh install', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ProviderScope(child: ChitManagerApp()));
    await tester.pumpAndSettle();

    expect(find.text('Host Setup'), findsOneWidget);
    expect(find.text('Complete Setup'), findsOneWidget);
  });
}
