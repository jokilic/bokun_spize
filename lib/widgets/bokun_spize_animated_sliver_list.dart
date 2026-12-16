import 'package:flutter/rendering.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import '../constants/durations.dart';

class BokunSpizeAnimatedSliverList extends StatefulWidget {
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final Key Function(int index)? itemKey;
  final ChildIndexGetter? findChildIndexCallback;
  final int staggerOffset;
  final List<Effect> effects;
  final List<Effect> Function(int index)? effectsBuilder;

  static const loadingEffects = <Effect>[
    FadeEffect(
      duration: BokunSpizeDurations.stateTransition,
      curve: Curves.easeOut,
    ),
    MoveEffect(
      begin: Offset(0, 18),
      end: Offset.zero,
      duration: BokunSpizeDurations.stateTransition,
      curve: Curves.easeOutCubic,
    ),
  ];

  static const rowEffects = <Effect>[
    ...loadingEffects,
    ScaleEffect(
      begin: Offset(0.98, 0.98),
      end: Offset(1, 1),
      alignment: Alignment.topCenter,
      duration: BokunSpizeDurations.stateTransition,
      curve: Curves.easeOutCubic,
    ),
  ];

  static const shortSlideEffects = <Effect>[
    FadeEffect(
      duration: BokunSpizeDurations.animation,
      curve: Curves.easeOut,
    ),
    MoveEffect(
      begin: Offset(0, 8),
      end: Offset.zero,
      duration: BokunSpizeDurations.animation,
      curve: Curves.easeOutCubic,
    ),
  ];

  const BokunSpizeAnimatedSliverList({
    required this.itemCount,
    required this.itemBuilder,
    this.itemKey,
    this.findChildIndexCallback,
    this.staggerOffset = 0,
    this.effects = rowEffects,
    this.effectsBuilder,
  });

  @override
  State<BokunSpizeAnimatedSliverList> createState() => BokunSpizeAnimatedSliverListState();
}

class BokunSpizeAnimatedSliverListState extends State<BokunSpizeAnimatedSliverList> {
  List<SliverEntranceRowState>? initialRows = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(startEntrance);
  }

  /// Count only visible rows so restored scroll positions start at the same delay
  void startEntrance(Duration timestamp) {
    if (!mounted) {
      return;
    }

    final rows = initialRows!;
    initialRows = null;
    rows
      ..removeWhere(
        (row) => !row.mounted,
      )
      ..sort(
        (a, b) => a.widget.index.compareTo(
          b.widget.index,
        ),
      );

    var step = widget.staggerOffset;
    for (final row in rows) {
      if (row.isVisible()) {
        row.playAfter(
          BokunSpizeDurations.stateTransitionStagger * step,
        );
        step++;
      } else {
        row.controller.value = 1;
      }
    }
    rows.clear();
  }

  @override
  Widget build(BuildContext context) => SliverList.builder(
    itemCount: widget.itemCount,
    findChildIndexCallback: widget.findChildIndexCallback,
    itemBuilder: (context, index) => SliverEntranceRow(
      key: widget.itemKey?.call(index) ?? ValueKey(index),
      index: index,
      registerRow: initialRows?.add,
      effects: widget.effectsBuilder?.call(index) ?? widget.effects,
      child: widget.itemBuilder(context, index),
    ),
  );
}

class SliverEntranceRow extends StatefulWidget {
  final int index;
  final ValueChanged<SliverEntranceRowState>? registerRow;
  final List<Effect> effects;
  final Widget child;

  const SliverEntranceRow({
    required this.index,
    required this.registerRow,
    required this.effects,
    required this.child,
    required super.key,
  });

  @override
  State<SliverEntranceRow> createState() => SliverEntranceRowState();
}

class SliverEntranceRowState extends State<SliverEntranceRow> {
  late final AnimationController controller;
  late final bool initial;

  @override
  void initState() {
    super.initState();
    initial = widget.registerRow != null;
    widget.registerRow?.call(this);
  }

  /// Measure the untransformed row against its nearest scrollable viewport
  bool isVisible() {
    final box = context.findRenderObject()! as RenderBox;
    final viewport = RenderAbstractViewport.of(box);
    final bounds = MatrixUtils.transformRect(box.getTransformTo(viewport), Offset.zero & box.size);
    return viewport.paintBounds.overlaps(bounds);
  }

  /// A row may be removed while it waits for its stagger delay
  void playAfter(Duration delay) {
    Future<void>.delayed(
      delay,
      () {
        if (mounted) {
          controller.forward();
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) => initial
      ? SizedBox(
          child: Animate(
            autoPlay: false,
            onInit: (animation) => controller = animation,
            effects: widget.effects,
            child: widget.child,
          ),
        )
      : widget.child;
}
