import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/material_symbols_icons.dart';
import 'package:screen_retriever/screen_retriever.dart';
import '../../core/models/capture_overlay_delegate.dart';
import '../../core/models/capture_mode.dart';
import '../../core/models/screenshot_tool.dart';
import '../../core/models/click_ripple.dart';
import '../../core/window/window_utils.dart';
import '../../core/window/display_utils.dart';
import 'package:window_manager/window_manager.dart';
import 'sqa_floating_bar.dart';
import '../../core/providers/capture_key_provider.dart';
import 'sqa_annotation_stage.dart';
import 'sqa_design_tokens.dart';
import 'sqa_selection_badge_helper.dart';
import 'sqa_selection_resize_helper.dart';

class SqaCaptureOverlay extends ConsumerStatefulWidget {
  final CaptureOverlayDelegate delegate;
  final List<Widget> Function(BuildContext context) toolbarBuilder;
  final List<Widget> Function(BuildContext context)? leadingActionsBuilder;
  final List<Widget> Function(BuildContext context)? trailingActionsBuilder;
  final Widget Function(BuildContext context, CaptureMode mode)?
  instructionBuilder;
  final ValueChanged<Offset?>? onBarOffsetChanged;
  final VoidCallback? onCopySelection;
  final VoidCallback? onSaveSelection;

  const SqaCaptureOverlay({
    super.key,
    required this.delegate,
    required this.toolbarBuilder,
    this.leadingActionsBuilder,
    this.trailingActionsBuilder,
    this.instructionBuilder,
    this.onBarOffsetChanged,
    this.onCopySelection,
    this.onSaveSelection,
  });

  @override
  ConsumerState<SqaCaptureOverlay> createState() => _SqaCaptureOverlayState();
}

class _SqaCaptureOverlayState extends ConsumerState<SqaCaptureOverlay>
    with TickerProviderStateMixin {
  late AnimationController _animationController;
  Offset? _startPos;
  Offset? _currentPos;
  SelectionResizeHandle? _activeResizeHandle;
  Rect? _resizeStartRect;
  Offset? _resizeStartPos;
  final ValueNotifier<Offset?> _barOffsetNotifier = ValueNotifier<Offset?>(
    null,
  );
  Timer? _mousePollingTimer;
  bool _isDragging = false;
  Offset _dragGrabOffset = Offset.zero;

  // Click Feedback State
  final List<ClickRipple> _ripples = [];
  bool _leftMouseDownLast = false;
  bool _rightMouseDownLast = false;
  bool _isIgnoring = false;
  bool _isPollingProcessing = false;
  final FocusNode _focusNode = FocusNode();

  Rect? _hoveredMonitorRect;
  Display? _hoveredDisplay;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: SqaTokens.durationSlow * 2,
    )..repeat(reverse: true);
    _startMousePolling();

    _focusNode.requestFocus();

    // Teleport bar initially if selection is already set
    if (widget.delegate.selectionRect != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _teleportBarToRect(widget.delegate.selectionRect!);
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant SqaCaptureOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.delegate.isOverlayVisible &&
        !widget.delegate.isOverlayVisible) {
      _mousePollingTimer?.cancel();
    } else if (!oldWidget.delegate.isOverlayVisible &&
        widget.delegate.isOverlayVisible) {
      _startMousePolling();
      _focusNode.requestFocus();
    }

    // Handle Bar Re-seating on Monitor Lock
    if (oldWidget.delegate.lockedDisplay != widget.delegate.lockedDisplay &&
        widget.delegate.lockedDisplay != null) {
      // Small delay to let the physical window move settle (sync with OS)
      Future.delayed(const Duration(milliseconds: 50), () {
        if (mounted) {
          _teleportBarToRect(widget.delegate.selectionRect ?? Rect.zero);
        }
      });
    }

    // Handle Bar Re-teleport when selectionRect changes
    if (oldWidget.delegate.selectionRect != widget.delegate.selectionRect &&
        widget.delegate.selectionRect != null) {
      _teleportBarToRect(widget.delegate.selectionRect!);
    }

    // Re-teleport if compact mode changed to maintain centering
    if ((oldWidget.delegate.isRecording != widget.delegate.isRecording ||
            oldWidget.delegate.isCapturing != widget.delegate.isCapturing) &&
        widget.delegate.selectionRect != null) {
      _teleportBarToRect(widget.delegate.selectionRect!);
    }
  }

  @override
  void dispose() {
    _mousePollingTimer?.cancel();
    _animationController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _startMousePolling() {
    _mousePollingTimer?.cancel();
    _mousePollingTimer = Timer.periodic(const Duration(milliseconds: 50), (
      _,
    ) async {
      if (!mounted || _isPollingProcessing) return;
      if (!widget.delegate.isOverlayVisible || _isDragging) return;

      _isPollingProcessing = true;
      try {
        if (WindowUtils.supportsGlobalMousePolling) {
          final leftDown = WindowUtils.isLeftMouseDown();
          final rightDown = WindowUtils.isRightMouseDown();

          // 1. Global Click Detection
          if ((leftDown && !_leftMouseDownLast) ||
              (rightDown && !_rightMouseDownLast)) {
            final cursor = await screenRetriever.getCursorScreenPoint();
            if (!mounted || !widget.delegate.isOverlayVisible) return;

            final windowPos = await windowManager.getPosition();
            if (!mounted || !widget.delegate.isOverlayVisible) return;
            final localPos = Offset(
              cursor.dx - windowPos.dx,
              cursor.dy - windowPos.dy,
            );

            // Handle Target Confirmation Click
            final bool isSelectingMonitor = widget.delegate.isSelectingMonitor;
            if ((isSelectingMonitor ||
                    (widget.delegate.captureMode == CaptureMode.fullScreen &&
                        widget.delegate.selectionRect == null)) &&
                leftDown &&
                !_leftMouseDownLast &&
                _hoveredMonitorRect != null &&
                _hoveredDisplay != null) {
              widget.delegate.setSelection(
                _hoveredMonitorRect!,
                _hoveredDisplay!,
              );
              // Call cancel to trigger the capture process on the delegate (Screenshot overrides this to take a shot, Recorder ignores or handles separately if it had monitor selection)
              // Actually, wait, Screenshot needs to know which monitor was selected to restart the overlay!
              // Let's add `confirmMonitorSelection` to delegate.
            }

            if (widget.delegate.enableClickFeedback) {
              setState(() {
                _ripples.add(
                  ClickRipple(
                    position: localPos,
                    timestamp: DateTime.now(),
                    isRightClick: !leftDown && rightDown,
                  ),
                );
              });
              // Auto-cleanup after 600ms
              Future.delayed(const Duration(milliseconds: 600), () {
                if (mounted) {
                  setState(() {
                    _ripples.removeWhere(
                      (r) =>
                          DateTime.now()
                              .difference(r.timestamp)
                              .inMilliseconds >
                          500,
                    );
                  });
                }
              });
            }
          }

          _leftMouseDownLast = leftDown;
          _rightMouseDownLast = rightDown;

          final nowMs = DateTime.now().millisecondsSinceEpoch;
          if (nowMs % 150 < 50) {
            if ((widget.delegate.captureMode == CaptureMode.fullScreen ||
                    widget.delegate.isSelectingMonitor) &&
                widget.delegate.selectionRect == null) {
              final cursor = await screenRetriever.getCursorScreenPoint();
              if (!mounted || !widget.delegate.isOverlayVisible) return;
              final displays = widget.delegate.availableDisplays;

              Display? targetDisplay;
              for (final d in displays) {
                final dBounds = DisplayUtils.getDisplayFlutterBounds(
                  d,
                  allDisplays: displays,
                );
                final rect = Rect.fromLTWH(
                  (d.visiblePosition?.dx ?? 0),
                  (d.visiblePosition?.dy ?? 0),
                  dBounds.width,
                  dBounds.height,
                );
                if (rect.contains(cursor)) {
                  targetDisplay = d;
                  break;
                }
              }

              if (targetDisplay != null) {
                final windowPos = await windowManager.getPosition();
                    if (!mounted || !widget.delegate.isOverlayVisible) return;
                final dBounds = DisplayUtils.getDisplayFlutterBounds(
                  targetDisplay,
                  originOffset: windowPos,
                  allDisplays: displays,
                );
                final localRect = dBounds;
                if (_hoveredMonitorRect != localRect) {
                  setState(() {
                    _hoveredMonitorRect = localRect;
                    _hoveredDisplay = targetDisplay;
                  });
                }
              } else if (_hoveredMonitorRect != null) {
                setState(() {
                  _hoveredMonitorRect = null;
                  _hoveredDisplay = null;
                });
              }
            } else {
              if (_hoveredMonitorRect != null) {
                setState(() {
                  _hoveredMonitorRect = null;
                  _hoveredDisplay = null;
                });
              }
            }
          }

          // 3. Ignore Mouse Events Logic (150ms interval check)
          if (widget.delegate.enableMousePassthrough && nowMs % 150 < 50) {
            await _handleIgnoreLogic();
          }
        }
      } catch (e) {
        // Silently catch polling errors to prevent log spam in the production console
      } finally {
        _isPollingProcessing = false;
      }
    });
  }

  bool get _isCompact => widget.delegate.isCompactLayout;
  double get _estimatedBarWidth => _isCompact ? 320.0 : 620.0;

  Future<void> _handleIgnoreLogic() async {
    if (!mounted || !widget.delegate.isOverlayVisible) return;

    final cursor = await screenRetriever.getCursorScreenPoint();
    if (!mounted || !widget.delegate.isOverlayVisible) return;

    final windowPos = await windowManager.getPosition();
    if (!mounted || !widget.delegate.isOverlayVisible) return;

    final delegate = widget.delegate;
    final canPassthrough = delegate.isRecording || delegate.selectionRect != null;
    if (!canPassthrough || !delegate.isOverlayVisible || !mounted) {
      if (_isIgnoring) {
        _isIgnoring = false;
        await delegate.setIgnoreMouseEvents(false);
      }
      return;
    }

    if (_isDragging || _barOffsetNotifier.value == null) {
      if (_isIgnoring) {
        _isIgnoring = false;
        await delegate.setIgnoreMouseEvents(false);
      }
      return;
    }

    final localCursor = Offset(
      cursor.dx - windowPos.dx,
      cursor.dy - windowPos.dy,
    );
    final isOverResizeHandle =
        !delegate.isRecording &&
        delegate.selectionRect != null &&
        delegate.annotations.isEmpty &&
        SelectionResizeHelper.hitTest(delegate.selectionRect!, localCursor) !=
            null;

    final isPointerMode = delegate.currentTool == ScreenshotTool.pointer;
    if (!isPointerMode || isOverResizeHandle) {
      if (_isIgnoring) {
        _isIgnoring = false;
        await delegate.setIgnoreMouseEvents(false);
      }
      return;
    }

    final width = _estimatedBarWidth;
    const double height = SqaTokens.floatingBarHeight;
    final currentOffset = _barOffsetNotifier.value ?? Offset.zero;
    final barRect = Rect.fromLTWH(
      windowPos.dx + currentOffset.dx,
      windowPos.dy + currentOffset.dy,
      width,
      height,
    );

    final hoverRect = barRect.inflate(12);
    final isHovering = hoverRect.contains(cursor);

    if (isHovering && _isIgnoring) {
      _isIgnoring = false;
      await delegate.setIgnoreMouseEvents(false);
    } else if (!isHovering && !_isIgnoring && canPassthrough) {
      _isIgnoring = true;
      await delegate.setIgnoreMouseEvents(true);
    }
  }

  Offset _clampOffset(Offset offset, Size screenSize) {
    final double barWidth =
        _estimatedBarWidth + SqaTokens.spacingXXLarge; // Allow slight buffer
    const double padding = SqaTokens.spacingMedium;

    return Offset(
      offset.dx.clamp(
        padding,
        math.max(padding, screenSize.width - barWidth - padding),
      ),
      offset.dy.clamp(
        padding,
        math.max(
          padding,
          screenSize.height - SqaTokens.floatingBarHeight - padding,
        ),
      ),
    );
  }

  void _teleportBarToRect(Rect targetRect) {
    if (!mounted) return;
    final size = MediaQuery.of(context).size;
    final double barWidth = _estimatedBarWidth;
    const double barHeight = SqaTokens.floatingBarHeight;
    const double gap = SqaTokens.spacingSmall;

    double targetX, targetY;
    final mode = widget.delegate.captureMode;
    if (mode == CaptureMode.area || mode == CaptureMode.scrolling) {
      targetX = targetRect.center.dx - barWidth / 2;
      final belowY = targetRect.bottom + gap;
      final aboveY = targetRect.top - gap - barHeight;

      if (belowY + barHeight <= size.height) {
        targetY = belowY;
      } else if (aboveY >= 0) {
        targetY = aboveY;
      } else {
        final spaceBelow = size.height - targetRect.bottom;
        final spaceAbove = targetRect.top;
        targetY = spaceBelow >= spaceAbove
            ? (size.height - barHeight).clamp(0.0, size.height)
            : 0.0;
      }
    } else {
      // Fullscreen: anchor to bottom-center of the screen
      targetX = (size.width / 2) - (barWidth / 2);
      targetY = size.height - barHeight - SqaTokens.spacingXXXLarge;
    }

    final targetOffset = Offset(targetX, targetY);
    _barOffsetNotifier.value = _clampOffset(targetOffset, size);
    widget.onBarOffsetChanged?.call(_barOffsetNotifier.value);
  }

  void _onAreaDragStart(DragStartDetails details) {
    if (widget.delegate.isRecording || widget.delegate.countdownSeconds > 0) {
      return;
    }
    if ((widget.delegate.captureMode == CaptureMode.area ||
            widget.delegate.captureMode == CaptureMode.scrolling) &&
        !widget.delegate.isSelectingMonitor) {
      final startPos = details.localPosition;
      final existingRect = widget.delegate.selectionRect;
      if (existingRect != null) {
        final handle = SelectionResizeHelper.hitTest(existingRect, startPos);
        if (handle != null) {
          setState(() {
            _activeResizeHandle = handle;
            _resizeStartRect = existingRect;
            _resizeStartPos = startPos;
          });
          return;
        }
      }

      widget.delegate.setSelection(null, widget.delegate.lockedDisplay);

      setState(() {
        _startPos = startPos;
        _currentPos = startPos;
      });
    }
  }

  void _onAreaDragUpdate(DragUpdateDetails details) {
    if (widget.delegate.isRecording || widget.delegate.countdownSeconds > 0) {
      return;
    }
    if ((widget.delegate.captureMode == CaptureMode.area ||
            widget.delegate.captureMode == CaptureMode.scrolling) &&
        !widget.delegate.isSelectingMonitor) {
      if (_activeResizeHandle != null &&
          _resizeStartRect != null &&
          _resizeStartPos != null) {
        final delta = details.localPosition - _resizeStartPos!;
        final bounds = Offset.zero & MediaQuery.of(context).size;
        final newRect = SelectionResizeHelper.resize(
          _resizeStartRect!,
          _activeResizeHandle!,
          delta,
          bounds: bounds,
        );
        widget.delegate.setSelection(newRect, widget.delegate.lockedDisplay);
        return;
      }

      final currentPos = details.localPosition;
      setState(() {
        _currentPos = Offset(
          currentPos.dx.roundToDouble(),
          currentPos.dy.roundToDouble(),
        );
      });
    }
  }

  void _onAreaDragEnd(DragEndDetails details) {
    if (widget.delegate.isRecording || widget.delegate.countdownSeconds > 0) {
      return;
    }
    if (_activeResizeHandle != null) {
      final updatedRect = widget.delegate.selectionRect;
      setState(() {
        _activeResizeHandle = null;
        _resizeStartRect = null;
        _resizeStartPos = null;
      });
      if (updatedRect != null) {
        _teleportBarToRect(updatedRect);
      }
      return;
    }
    if (widget.delegate.selectionRect == null &&
        _startPos != null &&
        _currentPos != null &&
        !widget.delegate.isSelectingMonitor) {
      final rect = Rect.fromPoints(_startPos!, _currentPos!);
      if (rect.width > 5 && rect.height > 5) {
        _teleportBarToRect(rect);
        widget.delegate.setSelection(rect);
      }
      setState(() {
        _startPos = null;
        _currentPos = null;
      });
    }
  }

  String _formatDuration(int seconds) {
    final h = (seconds ~/ 3600).toString().padLeft(2, '0');
    final m = ((seconds % 3600) ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return h == '00' ? '$m:$s' : '$h:$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final delegate = widget.delegate;
    if (!delegate.isOverlayVisible) return const SizedBox.shrink();

    final selectionRect =
        delegate.selectionRect ??
        (_startPos != null && _currentPos != null
            ? Rect.fromPoints(_startPos!, _currentPos!)
            : null);

    final showInstruction =
        !delegate.isRecording && delegate.selectionRect == null;

    return DefaultTextStyle(
      style: const TextStyle(color: Colors.white, fontFamily: 'Inter'),
      child: Focus(
        focusNode: _focusNode,
        autofocus: true,
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent) {
            if (event.logicalKey == LogicalKeyboardKey.escape) {
              // Call cancel via delegate (which eventually calls cancelOverlay/stopCapture)
              widget.delegate.cancelOverlay();
              return KeyEventResult.handled;
            }
            if (HardwareKeyboard.instance.isControlPressed) {
              if (event.logicalKey == LogicalKeyboardKey.keyZ) {
                if (widget.delegate.annotations.isNotEmpty) {
                  widget.delegate.removeAnnotation(
                    widget.delegate.annotations.last,
                  );
                }
                return KeyEventResult.handled;
              }
              final hasSelection =
                  widget.delegate.selectionRect != null ||
                  widget.delegate.captureMode == CaptureMode.fullScreen;
              if (event.logicalKey == LogicalKeyboardKey.keyC &&
                  hasSelection &&
                  widget.onCopySelection != null) {
                widget.onCopySelection!();
                return KeyEventResult.handled;
              }
              if (event.logicalKey == LogicalKeyboardKey.keyS &&
                  hasSelection &&
                  widget.onSaveSelection != null) {
                widget.onSaveSelection!();
                return KeyEventResult.handled;
              }
            }
          }
          return KeyEventResult.ignored;
        },
        child: Stack(
          children: [
            // Frozen Background Layer (Replaces live transparent desktop)
            if (delegate.frozenBackgroundBytes != null)
              Positioned.fill(
                child: Image.memory(
                  delegate.frozenBackgroundBytes!,
                  fit: BoxFit
                      .fill, // Stretches perfectly across the spanning virtual desktop window
                  gaplessPlayback: true,
                ),
              ),

            // Annotation Layer
            SqaAnnotationStage(
              canDraw:
                  delegate.isRecording ||
                  delegate.captureMode == CaptureMode.fullScreen ||
                  delegate.selectionRect != null,
              currentTool: delegate.currentTool,
              annotationColor: delegate.annotationColor,
              annotations: delegate.annotations,
              onAnnotationAdded: delegate.addAnnotation,
              onAnnotationRemoved: delegate.removeAnnotation,
              selectionRect: selectionRect,
              hoveredRect: _hoveredMonitorRect,
              isRecording: delegate.isRecording,
              isCapturing: delegate.isCapturing,
              animationValue: _animationController.value,
              ripples: _ripples,
              clickFeedbackColor: delegate.clickFeedbackColor,
              rightClickFeedbackColor: delegate.rightClickFeedbackColor,
              repaintCapture: Listenable.merge([
                _animationController,
                if (widget.delegate.annotationsChanged != null)
                  widget.delegate.annotationsChanged!,
              ]),
              captureKey: ref.watch(captureKeyProvider),
              onAreaDragStart: _onAreaDragStart,
              onAreaDragUpdate: _onAreaDragUpdate,
              onAreaDragEnd: _onAreaDragEnd,
              textHasBackground: delegate.textHasBackground,
              onTextEditingFinished: () => _focusNode.requestFocus(),
            ),

            // Instructions
            if (showInstruction && !delegate.isCapturing) _buildInstruction(),

            // Dynamic Selection Size Badge
            if (selectionRect != null && !delegate.isCapturing)
              ValueListenableBuilder<Offset?>(
                valueListenable: _barOffsetNotifier,
                builder: (context, barPosition, _) {
                  const badgeSize = Size(88, 24);
                  final screenSize = MediaQuery.of(context).size;
                  final Rect? barRect = barPosition != null
                      ? Rect.fromLTWH(
                          barPosition.dx,
                          barPosition.dy,
                          delegate.isCompactLayout ? 260.0 : 520.0,
                          SqaTokens.floatingBarHeight,
                        )
                      : null;
                  final badgePos = SelectionBadgeHelper.computePosition(
                    selectionRect: selectionRect,
                    badgeSize: badgeSize,
                    screenSize: screenSize,
                    floatingBarRect: barRect,
                  );
                  return Positioned(
                    left: badgePos.dx,
                    top: badgePos.dy,
                    child: IgnorePointer(
                      child: Container(
                        height: badgeSize.height,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.78),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.18),
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '${selectionRect.width.round()} × ${selectionRect.height.round()}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),

            // Floating Bar
            ValueListenableBuilder<Offset?>(
              valueListenable: _barOffsetNotifier,
              builder: (context, barPosition, _) {
                if (barPosition == null || delegate.isCapturing) {
                  return const SizedBox.shrink();
                }

                final showBar =
                    delegate.isRecording ||
                    (delegate.selectionRect != null ||
                        delegate.captureMode == CaptureMode.fullScreen);
                if (!showBar) return const SizedBox.shrink();

                return Positioned(
                  left: barPosition.dx,
                  top: barPosition.dy,
                  child: MouseRegion(
                    child: SqaFloatingBar(
                      leading: [
                        SqaFloatingBarDragHandle(
                          onDragStart: (details) {
                            setState(() {
                              _isDragging = true;
                              _dragGrabOffset = details.localPosition;
                            });
                          },
                          onDragUpdate: (details) {
                            final size = MediaQuery.of(context).size;
                            _barOffsetNotifier.value = _clampOffset(
                              details.globalPosition - _dragGrabOffset,
                              size,
                            );
                            Row(
                              children: [
                                Icon(
                                  switch (delegate.captureMode) {
                                    CaptureMode.fullScreen =>
                                      Symbols.desktop_windows,
                                    CaptureMode.area => Symbols.crop_free,
                                    CaptureMode.scrolling => Symbols.swipe_down,
                                  },
                                  color: Colors.white70,
                                  size: SqaTokens.spacingLarge,
                                ),
                                const SizedBox(width: SqaTokens.spacingSmall),
                                Text(
                                  switch (delegate.captureMode) {
                                    CaptureMode.fullScreen => 'Full Screen',
                                    CaptureMode.area => 'Area Selection',
                                    CaptureMode.scrolling => 'Long SS',
                                  },
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: SqaTokens.fontSizeSmall,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            );
                            widget.onBarOffsetChanged?.call(
                              _barOffsetNotifier.value,
                            );
                          },
                          onDragEnd: () {
                            setState(() => _isDragging = false);
                          },
                        ),

                        // Timer & Status (if recording or countdown)
                        if ((delegate.isRecording ||
                                delegate.countdownSeconds > 0) &&
                            delegate.captureMode != CaptureMode.scrolling) ...[
                          _buildTimerDisplay(delegate),
                          const SqaFloatingBarDivider(),
                        ],

                        if (widget.leadingActionsBuilder != null)
                          ...widget.leadingActionsBuilder!(context),
                      ],
                      trailing: widget.trailingActionsBuilder?.call(context),
                      children: [
                        // Custom Content from Plugin
                        ...widget.toolbarBuilder(context),
                      ],
                    ),
                  ),
                );
              },
            ),

            // Processing indicator removed to prevent dimming in screenshot results
          ],
        ),
      ),
    );
  }

  Widget _buildTimerDisplay(CaptureOverlayDelegate delegate) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: SqaTokens.spacingMedium),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (delegate.isRecording && !delegate.isPaused)
            Container(
              width: SqaTokens.spacingSmall,
              height: SqaTokens.spacingSmall,
              decoration: const BoxDecoration(
                color: Colors.red,
                shape: BoxShape.circle,
              ),
            ),
          if (delegate.countdownSeconds > 0)
            Container(
              width: SqaTokens.spacingSmall,
              height: SqaTokens.spacingSmall,
              decoration: BoxDecoration(
                color: Colors.orange,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.orange.withValues(alpha: 0.5),
                    blurRadius: SqaTokens.spacingSmall + 2,
                  ),
                ],
              ),
            ),
          const SizedBox(width: SqaTokens.spacingSmall),
          Text(
            delegate.countdownSeconds > 0
                ? '${delegate.countdownSeconds}'
                : _formatDuration(delegate.durationSeconds),
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontFamily: 'monospace',
              fontSize: SqaTokens.fontSizeMedium,
              color: delegate.countdownSeconds > 0
                  ? Colors.orangeAccent
                  : colorScheme.onSurface,
              shadows: delegate.countdownSeconds > 0
                  ? [
                      Shadow(
                        color: Colors.orange.withValues(alpha: 0.3),
                        blurRadius: 4,
                      ),
                    ]
                  : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInstruction() {
    final delegate = widget.delegate;
    return Positioned.fill(
      child: IgnorePointer(
        child: Center(
          child:
              widget.instructionBuilder?.call(
                context,
                delegate.captureMode,
              ) ??
              _DefaultInstruction(
                mode: delegate.captureMode,
                isSelectingMonitor: delegate.isSelectingMonitor,
              ),
        ),
      ),
    );
  }
}

class _DefaultInstruction extends StatelessWidget {
  final CaptureMode mode;
  final bool isSelectingMonitor;

  const _DefaultInstruction({
    required this.mode,
    this.isSelectingMonitor = false,
  });

  @override
  Widget build(BuildContext context) {
    final icon = isSelectingMonitor
        ? Symbols.monitor
        : switch (mode) {
            CaptureMode.fullScreen => Symbols.fullscreen,
            CaptureMode.area => Symbols.crop_free,
            CaptureMode.scrolling => Symbols.swipe_down,
          };

    final text = isSelectingMonitor
        ? 'Click a monitor to select'
        : switch (mode) {
            CaptureMode.fullScreen => 'Click a monitor to capture',
            CaptureMode.area => 'Drag to select capture area',
            CaptureMode.scrolling => 'Drag to select scrollable area',
          };

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: SqaTokens.spacingXXXLarge * 2,
          color: Colors.white.withValues(alpha: 0.8),
        ),
        const SizedBox(height: SqaTokens.spacingLarge),
        Text(
          text,
          style: const TextStyle(
            color: Colors.white,
            fontSize: SqaTokens.fontSizeXXLarge,
            fontWeight: FontWeight.w500,
            shadows: [Shadow(blurRadius: 12, color: Colors.black54)],
          ),
        ),
        const SizedBox(height: SqaTokens.spacingSmall),
        Text(
          'Esc to cancel',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.6),
            fontSize: SqaTokens.fontSizeSmall,
          ),
        ),
      ],
    );
  }
}
