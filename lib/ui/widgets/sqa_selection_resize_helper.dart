import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The 8 resize handles around a selection rectangle.
enum SelectionResizeHandle {
  topLeft,
  topCenter,
  topRight,
  centerRight,
  bottomRight,
  bottomCenter,
  bottomLeft,
  centerLeft,
}

/// Pure helper for hit-testing and resizing a selection [Rect].
class SelectionResizeHelper {
  const SelectionResizeHelper._();

  static const double defaultHitRadius = 10.0;
  static const double defaultMinSize = 10.0;

  /// Returns the handle center [Offset]s for [rect].
  static Map<SelectionResizeHandle, Offset> handleCenters(Rect rect) {
    return {
      SelectionResizeHandle.topLeft: rect.topLeft,
      SelectionResizeHandle.topCenter: rect.topCenter,
      SelectionResizeHandle.topRight: rect.topRight,
      SelectionResizeHandle.centerRight: rect.centerRight,
      SelectionResizeHandle.bottomRight: rect.bottomRight,
      SelectionResizeHandle.bottomCenter: rect.bottomCenter,
      SelectionResizeHandle.bottomLeft: rect.bottomLeft,
      SelectionResizeHandle.centerLeft: rect.centerLeft,
    };
  }

  /// Hit-tests [point] against the 8 resize handles of [rect].
  /// Corners are checked before edge midpoints.
  static SelectionResizeHandle? hitTest(
    Rect rect,
    Offset point, {
    double hitRadius = defaultHitRadius,
  }) {
    final centers = handleCenters(rect);
    const orderedHandles = [
      SelectionResizeHandle.topLeft,
      SelectionResizeHandle.topRight,
      SelectionResizeHandle.bottomRight,
      SelectionResizeHandle.bottomLeft,
      SelectionResizeHandle.topCenter,
      SelectionResizeHandle.centerRight,
      SelectionResizeHandle.bottomCenter,
      SelectionResizeHandle.centerLeft,
    ];

    for (final handle in orderedHandles) {
      final center = centers[handle]!;
      if ((point - center).distance <= hitRadius) {
        return handle;
      }
    }
    return null;
  }

  /// Returns the appropriate [MouseCursor] for [handle].
  static MouseCursor cursorForHandle(SelectionResizeHandle handle) {
    return switch (handle) {
      SelectionResizeHandle.topLeft ||
      SelectionResizeHandle.bottomRight => SystemMouseCursors.resizeUpLeftDownRight,
      SelectionResizeHandle.topRight ||
      SelectionResizeHandle.bottomLeft => SystemMouseCursors.resizeUpRightDownLeft,
      SelectionResizeHandle.topCenter ||
      SelectionResizeHandle.bottomCenter => SystemMouseCursors.resizeUpDown,
      SelectionResizeHandle.centerLeft ||
      SelectionResizeHandle.centerRight => SystemMouseCursors.resizeLeftRight,
    };
  }

  /// Computes a resized [Rect] from [initialRect] given [handle] and [delta].
  static Rect resize(
    Rect initialRect,
    SelectionResizeHandle handle,
    Offset delta, {
    double minSize = defaultMinSize,
    Rect? bounds,
  }) {
    double left = initialRect.left;
    double top = initialRect.top;
    double right = initialRect.right;
    double bottom = initialRect.bottom;

    switch (handle) {
      case SelectionResizeHandle.topLeft:
        left += delta.dx;
        top += delta.dy;
      case SelectionResizeHandle.topCenter:
        top += delta.dy;
      case SelectionResizeHandle.topRight:
        right += delta.dx;
        top += delta.dy;
      case SelectionResizeHandle.centerRight:
        right += delta.dx;
      case SelectionResizeHandle.bottomRight:
        right += delta.dx;
        bottom += delta.dy;
      case SelectionResizeHandle.bottomCenter:
        bottom += delta.dy;
      case SelectionResizeHandle.bottomLeft:
        left += delta.dx;
        bottom += delta.dy;
      case SelectionResizeHandle.centerLeft:
        left += delta.dx;
    }

    // Enforce minimum size without flipping
    if (right - left < minSize) {
      if (handle == SelectionResizeHandle.topLeft ||
          handle == SelectionResizeHandle.centerLeft ||
          handle == SelectionResizeHandle.bottomLeft) {
        left = right - minSize;
      } else {
        right = left + minSize;
      }
    }

    if (bottom - top < minSize) {
      if (handle == SelectionResizeHandle.topLeft ||
          handle == SelectionResizeHandle.topCenter ||
          handle == SelectionResizeHandle.topRight) {
        top = bottom - minSize;
      } else {
        bottom = top + minSize;
      }
    }

    if (bounds != null) {
      left = left.clamp(bounds.left, bounds.right - minSize);
      top = top.clamp(bounds.top, bounds.bottom - minSize);
      right = right.clamp(left + minSize, bounds.right);
      bottom = bottom.clamp(top + minSize, bounds.bottom);
    }

    return Rect.fromLTRB(
      left.roundToDouble(),
      top.roundToDouble(),
      right.roundToDouble(),
      bottom.roundToDouble(),
    );
  }
}
