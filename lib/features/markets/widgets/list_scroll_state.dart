import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Where the Markets list is in a scroll: moving or settled, and whether it
/// sits at the top. Fund tiles read it to swap what they show: at rest at the
/// top, the wrap badges; while moving, the rank numbers.
class ListScrollState {
  const ListScrollState({this.scrolling = false, this.atTop = true});

  final bool scrolling;
  final bool atTop;

  /// Badges show only with the list settled at the top.
  bool get showBadges => atTop && !scrolling;
}

class MarketsListScroll extends Notifier<ListScrollState> {
  Timer? _idle;

  /// How long after the last movement the ranks fade back out.
  static const _settle = Duration(milliseconds: 1100);

  @override
  ListScrollState build() {
    ref.onDispose(() => _idle?.cancel());
    return const ListScrollState();
  }

  /// One scroll step at [pixels]. Writes state only when it changes, so the
  /// tiles rebuild twice per gesture, not on every frame.
  void moved(double pixels) {
    final top = pixels < 8;
    if (!state.scrolling || state.atTop != top) {
      state = ListScrollState(scrolling: true, atTop: top);
    }
    _idle?.cancel();
    _idle = Timer(_settle, () {
      state = ListScrollState(atTop: state.atTop);
    });
  }
}

final marketsListScrollProvider =
    NotifierProvider<MarketsListScroll, ListScrollState>(
      MarketsListScroll.new,
    );

/// Feeds the list's own scroll (not nested horizontal rows) into
/// [marketsListScrollProvider].
class MarketsScrollWatcher extends ConsumerWidget {
  const MarketsScrollWatcher({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return NotificationListener<ScrollUpdateNotification>(
      onNotification: (n) {
        if (n.depth == 0 && n.metrics.axis == Axis.vertical) {
          ref.read(marketsListScrollProvider.notifier).moved(n.metrics.pixels);
        }
        return false;
      },
      child: child,
    );
  }
}
