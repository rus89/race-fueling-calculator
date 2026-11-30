// ABOUTME: Exercises product selection through the searchable library dialog.
// ABOUTME: Keeps matching products reachable above a landscape software keyboard.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:race_fueling_app/domain/domain.dart';
import 'package:race_fueling_app/presentation/widgets/product_picker.dart';

import '../../test_helpers/google_fonts_setup.dart';

void main() {
  setUpAll(setUpGoogleFontsForTests);

  testWidgets('search result remains selectable with a landscape keyboard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(667, 375);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.view.resetViewInsets();
    });
    String? selectedId;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                selectedId = await showDialog<String>(
                  context: context,
                  builder: (_) => ProductPicker(products: builtInProducts),
                );
              },
              child: const Text('Open picker'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open picker'));
    await tester.pumpAndSettle();
    final search = find.byKey(const Key('setup.product_search'));
    await tester.tap(search);
    tester.view.viewInsets = const FakeViewPadding(bottom: 240);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.enterText(search, 'Gel 100');
    await tester.pumpAndSettle();
    final result = find.text('Maurten Gel 100');
    await tester.ensureVisible(result);
    await tester.pumpAndSettle();
    expect(result.hitTestable(), findsOneWidget);
    expect(tester.view.viewInsets.bottom, 240);
    await tester.tap(result);
    await tester.pumpAndSettle();
    expect(selectedId, 'maurten-gel-100');
    expect(find.byType(ProductPicker), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
