import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqa_multitools/ui/widgets/sqa_selection_resize_helper.dart';

void main() {
  group('SelectionResizeHelper', () {
    const rect = Rect.fromLTWH(100, 100, 200, 150);

    test('hitTest detects all 8 handles within hitRadius', () {
      expect(
        SelectionResizeHelper.hitTest(rect, const Offset(100, 100)),
        SelectionResizeHandle.topLeft,
      );
      expect(
        SelectionResizeHelper.hitTest(rect, const Offset(200, 100)),
        SelectionResizeHandle.topCenter,
      );
      expect(
        SelectionResizeHelper.hitTest(rect, const Offset(300, 100)),
        SelectionResizeHandle.topRight,
      );
      expect(
        SelectionResizeHelper.hitTest(rect, const Offset(300, 175)),
        SelectionResizeHandle.centerRight,
      );
      expect(
        SelectionResizeHelper.hitTest(rect, const Offset(300, 250)),
        SelectionResizeHandle.bottomRight,
      );
      expect(
        SelectionResizeHelper.hitTest(rect, const Offset(200, 250)),
        SelectionResizeHandle.bottomCenter,
      );
      expect(
        SelectionResizeHelper.hitTest(rect, const Offset(100, 250)),
        SelectionResizeHandle.bottomLeft,
      );
      expect(
        SelectionResizeHelper.hitTest(rect, const Offset(100, 175)),
        SelectionResizeHandle.centerLeft,
      );
    });

    test('hitTest returns null outside hitRadius', () {
      expect(
        SelectionResizeHelper.hitTest(rect, const Offset(150, 150)),
        isNull,
      );
    });

    test('resize updates edges correctly for corner and edge handles', () {
      final topLeftResized = SelectionResizeHelper.resize(
        rect,
        SelectionResizeHandle.topLeft,
        const Offset(-20, -10),
      );
      expect(topLeftResized, const Rect.fromLTRB(80, 90, 300, 250));

      final bottomRightResized = SelectionResizeHelper.resize(
        rect,
        SelectionResizeHandle.bottomRight,
        const Offset(30, 40),
      );
      expect(bottomRightResized, const Rect.fromLTRB(100, 100, 330, 290));

      final centerRightResized = SelectionResizeHelper.resize(
        rect,
        SelectionResizeHandle.centerRight,
        const Offset(-50, 99),
      );
      expect(centerRightResized, const Rect.fromLTRB(100, 100, 250, 250));
    });

    test('resize enforces minimum size without flipping', () {
      final shrunk = SelectionResizeHelper.resize(
        rect,
        SelectionResizeHandle.topLeft,
        const Offset(500, 500),
        minSize: 10,
      );
      expect(shrunk.width, 10);
      expect(shrunk.height, 10);
      expect(shrunk.right, 300);
      expect(shrunk.bottom, 250);
    });

    test('resize clamps to bounds when provided', () {
      const bounds = Rect.fromLTWH(0, 0, 400, 300);
      final clamped = SelectionResizeHelper.resize(
        rect,
        SelectionResizeHandle.bottomRight,
        const Offset(200, 200),
        bounds: bounds,
      );
      expect(clamped, const Rect.fromLTRB(100, 100, 400, 300));
    });

    test('cursorForHandle returns expected resize cursors', () {
      expect(
        SelectionResizeHelper.cursorForHandle(SelectionResizeHandle.topLeft),
        SystemMouseCursors.resizeUpLeftDownRight,
      );
      expect(
        SelectionResizeHelper.cursorForHandle(SelectionResizeHandle.topRight),
        SystemMouseCursors.resizeUpRightDownLeft,
      );
      expect(
        SelectionResizeHelper.cursorForHandle(SelectionResizeHandle.topCenter),
        SystemMouseCursors.resizeUpDown,
      );
      expect(
        SelectionResizeHelper.cursorForHandle(SelectionResizeHandle.centerLeft),
        SystemMouseCursors.resizeLeftRight,
      );
    });
  });
}
