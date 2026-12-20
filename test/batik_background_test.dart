import 'package:flutter_test/flutter_test.dart';
import 'package:kancil/main.dart';
import 'package:kancil/storage/note_store.dart';
import 'package:kancil/widgets/batik_background.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const painter = KawungPainter(color: Color(0xFF000000), strength: 0.3);
  const size = Size(400, 800);

  test('the pattern is strongest in the bottom left corner', () {
    expect(painter.opacityAt(const Offset(0, 800), size), closeTo(0.3, 1e-9));
    final middle = painter.opacityAt(const Offset(100, 600), size);
    expect(middle, inExclusiveRange(0, 0.3));
  });

  test('the pattern is gone in the top right corner', () {
    expect(painter.opacityAt(const Offset(400, 0), size), 0);
    expect(painter.opacityAt(const Offset(0, 0), size), 0);
    expect(painter.opacityAt(const Offset(400, 800), size), 0);
  });

  test('the pattern fades steadily away from the corner', () {
    var last = 1.0;
    for (var i = 0; i <= 20; i++) {
      final o = painter.opacityAt(Offset(i * 17.0, 800 - i * 34.0), size);
      expect(o, lessThanOrEqualTo(last));
      last = o;
    }
  });

  testWidgets('the home screen shows the batik background', (tester) async {
    await tester.pumpWidget(KancilApp(store: MemoryNoteStore()));
    await tester.pumpAndSettle();
    expect(find.byType(BatikBackground), findsOneWidget);
  });
}
