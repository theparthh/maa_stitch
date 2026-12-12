import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maa_design_stitch_viewer/app/models/models.dart';
import 'package:maa_design_stitch_viewer/features/viewer/presentation/widgets/thread_palette_bar_widget.dart';

void main() {
  testWidgets('"All" chip returns to the normal view', (tester) async {
    final threads = [
      ThreadBlock(color: Colors.green, colorKey: 1, label: 'Needle 1'),
      ThreadBlock(color: Colors.blue, colorKey: 2, label: 'Needle 2'),
    ];
    int? selected = 1;
    var showAll = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => ThreadPaletteBarWidget(
            threads: threads,
            selectedColorKey: selected,
            onSelect: (k) => setState(() => selected = k),
            onShowAll: () => setState(() {
              showAll++;
              selected = null;
            }),
          ),
        ),
      ),
    ));
    expect(find.text('All'), findsOneWidget);
    await tester.tap(find.text('All'));
    await tester.pump();
    expect(showAll, 1);
    expect(selected, isNull);
  });

  testWidgets('EMB chips are display-only (no All chip)', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ThreadPaletteBarWidget(
          threads: [
            ThreadBlock(color: Colors.green, colorKey: 1, label: 'Aqua'),
          ],
          selectedColorKey: null,
          onSelect: null,
          onShowAll: () {},
        ),
      ),
    ));
    expect(find.text('All'), findsNothing);
    await tester.tap(find.text('Aqua'));
  });
}
