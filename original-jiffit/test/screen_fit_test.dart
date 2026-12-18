import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jiffit_hero_app/core/widgets/fill_scroll_view.dart';
import 'package:jiffit_hero_app/core/widgets/minimum_canvas.dart';

Widget _page() => Scaffold(
      body: FillScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < 8; i++) const SizedBox(height: 80, child: Text('card')),
            const Spacer(),
            ElevatedButton(onPressed: () {}, child: const Text('Join Booking')),
          ],
        ),
      ),
    );

void main() {
  testWidgets('a column taller than the screen scrolls instead of overflowing', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: _page()));
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(find.text('Join Booking'), 100);
    expect(find.text('Join Booking').hitTestable(), findsOneWidget);
  });

  testWidgets('a column that fits keeps its button at the bottom', (tester) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: _page()));
    expect(tester.takeException(), isNull);
    final button = tester.getRect(find.byType(ElevatedButton));
    expect(button.bottom, closeTo(1000 - 20, 1));
  });

  testWidgets('a small screen is laid out at the minimum size and scaled down', (tester) async {
    tester.view.physicalSize = const Size(640, 1280);
    tester.view.devicePixelRatio = 2; // 320 x 640 logical
    addTearDown(tester.view.reset);
    late Size seen;
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MinimumCanvas(child: child!),
      home: Builder(builder: (context) {
        seen = MediaQuery.sizeOf(context);
        return const Scaffold(body: Center(child: Text('hello')));
      }),
    ));
    expect(seen.width, greaterThanOrEqualTo(MinimumCanvas.minWidth - 0.01));
    expect(seen.height, greaterThanOrEqualTo(MinimumCanvas.minHeight - 0.01));
    await tester.tap(find.text('hello'));
  });

  testWidgets('a big enough screen is left alone', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    late Size seen;
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MinimumCanvas(child: child!),
      home: Builder(builder: (context) {
        seen = MediaQuery.sizeOf(context);
        return const SizedBox();
      }),
    ));
    expect(seen.width, closeTo(1080 / 2.75, 0.01));
  });
}
