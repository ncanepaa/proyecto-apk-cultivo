import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:cultivo_control/features/plants/plant_form_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://127.0.0.1:54321',
      anonKey: 'test-anon-key',
    );
  });

  testWidgets('Continuar valida campos con el teclado abierto', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: PlantFormPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(TextField).first);
    await tester.pump();
    tester.view.viewInsets = const FakeViewPadding(bottom: 720);
    await tester.pumpAndSettle();

    final continueButton = find.widgetWithText(FilledButton, 'Continuar');
    expect(continueButton, findsOneWidget);
    expect(tester.getRect(continueButton).bottom, lessThanOrEqualTo(800));

    await tester.tap(continueButton);
    await tester.pumpAndSettle();

    expect(find.text('Paso 1 de 4'), findsOneWidget);
    expect(find.text('IngresÃ¡ el nombre de la planta.'), findsAtLeastNWidgets(1));
  });
}
