import 'package:flutter/material.dart';

/// Computes a corner position for the selection size badge that stays within
/// [screenSize] and avoids overlapping [floatingBarRect].
class SelectionBadgeHelper {
  const SelectionBadgeHelper._();

  static const double defaultGap = 6.0;

  static Offset computePosition({
    required Rect selectionRect,
    required Size badgeSize,
    required Size screenSize,
    Rect? floatingBarRect,
    double gap = defaultGap,
  }) {
    final screenBounds = Offset.zero & screenSize;

    final candidates = <Offset>[
      // 1. Top-left outside
      Offset(selectionRect.left, selectionRect.top - badgeSize.height - gap),
      // 2. Bottom-left outside
      Offset(selectionRect.left, selectionRect.bottom + gap),
      // 3. Top-right outside
      Offset(
        selectionRect.right - badgeSize.width,
        selectionRect.top - badgeSize.height - gap,
      ),
      // 4. Bottom-right outside
      Offset(
        selectionRect.right - badgeSize.width,
        selectionRect.bottom + gap,
      ),
      // 5. Top-left inside
      Offset(selectionRect.left + gap, selectionRect.top + gap),
      // 6. Bottom-left inside
      Offset(
        selectionRect.left + gap,
        selectionRect.bottom - badgeSize.height - gap,
      ),
    ];

    for (final candidate in candidates) {
      final rect = candidate & badgeSize;
      final fitsScreen =
          rect.left >= screenBounds.left &&
          rect.top >= screenBounds.top &&
          rect.right <= screenBounds.right &&
          rect.bottom <= screenBounds.bottom;
      if (!fitsScreen) continue;

      if (floatingBarRect == null || !rect.overlaps(floatingBarRect)) {
        return candidate;
      }
    }

    // Fallback: clamp the first candidate to screen bounds
    final fallback = candidates.first;
    final maxX = (screenSize.width - badgeSize.width).clamp(0.0, double.infinity);
    final maxY = (screenSize.height - badgeSize.height).clamp(0.0, double.infinity);
    return Offset(
      fallback.dx.clamp(0.0, maxX),
      fallback.dy.clamp(0.0, maxY),
    );
  }
}
