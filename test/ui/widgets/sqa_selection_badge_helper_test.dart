import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqa_multitools/ui/widgets/sqa_selection_badge_helper.dart';

void main() {
  group('SelectionBadgeHelper', () {
    const badgeSize = Size(88, 24);
    const screenSize = Size(1920, 1080);

    test('places badge at top-left outside by default', () {
      const selection = Rect.fromLTWH(200, 200, 400, 300);
      final pos = SelectionBadgeHelper.computePosition(
        selectionRect: selection,
        badgeSize: badgeSize,
        screenSize: screenSize,
      );
      expect(pos, const Offset(200, 200 - 24 - 6));
    });

    test('avoids overlapping floatingBarRect by switching corner', () {
      const selection = Rect.fromLTWH(200, 200, 400, 300);
      // Floating bar sits right at top-left outside of selection
      const barRect = Rect.fromLTWH(180, 150, 300, 56);
      final pos = SelectionBadgeHelper.computePosition(
        selectionRect: selection,
        badgeSize: badgeSize,
        screenSize: screenSize,
        floatingBarRect: barRect,
      );
      final badgeRect = pos & badgeSize;
      expect(badgeRect.overlaps(barRect), isFalse);
    });

    test('stays within screen bounds when selection is near top-left edge', () {
      const selection = Rect.fromLTWH(0, 0, 300, 200);
      final pos = SelectionBadgeHelper.computePosition(
        selectionRect: selection,
        badgeSize: badgeSize,
        screenSize: screenSize,
      );
      final badgeRect = pos & badgeSize;
      expect(badgeRect.left >= 0, isTrue);
      expect(badgeRect.top >= 0, isTrue);
      expect(badgeRect.right <= screenSize.width, isTrue);
      expect(badgeRect.bottom <= screenSize.height, isTrue);
    });
  });
}
