import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/session_marks.dart';
import '../../../data/market_session.dart';

/// Where the NSE is right now, and which session the prices belong to.
///
/// Sits above the quarterly NSE card, never inside it: that card carries CMA
/// quarter-end figures and must not pick up a daily state. The prices beside
/// it are the session's VWAP, read from the board at 19:00, so even while the
/// market trades they belong to the previous session. The right-hand column
/// says which one, every time, instead of the word "today".
class NseSessionStrip extends ConsumerWidget {
  const NseSessionStrip({
    super.key,
    this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 0),
  });

  final EdgeInsetsGeometry padding;

  /// The zzz drifts once per app session, on the first closed-day visit.
  static bool _dozed = false;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final s = ref.watch(marketSessionProvider);
    final board = ref.watch(stockBoardDateProvider);

    final String head;
    final String sub;
    switch (s.phase) {
      case MarketPhase.trading:
        head = t('stocks.session.trading');
        sub = t('stocks.session.tradingSub');
      case MarketPhase.settling:
        head = t('stocks.session.dayClosed');
        sub = t('stocks.session.boardSoon');
      case MarketPhase.evening:
        head = t('stocks.session.dayClosed');
        sub = s.opensLabel();
      case MarketPhase.preopen:
        head = t('stocks.session.closed');
        sub = s.opensLabel();
      case MarketPhase.weekend:
      case MarketPhase.holiday:
        final name = s.holidayName;
        head = name == null
            ? t('stocks.session.closed')
            : t('stocks.session.holiday', {'name': name});
        sub = s.opensLabel();
    }

    final resting = s.todayClosed;
    final doze = resting && !_dozed;
    if (doze) _dozed = true;

    return Padding(
      padding: padding,
      child: Semantics(
        container: true,
        label: [
          head,
          sub,
          if (board != null)
            t('stocks.session.chip', {'date': dayMonth(board)}),
        ].join('. '),
        excludeSemantics: true,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: c.s1,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: c.line),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 12,
                height: 12,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    if (s.trading)
                      const PulseDot(size: 9)
                    else
                      const BreathingRing(size: 10),
                    if (resting)
                      Positioned(
                        left: 9,
                        bottom: 4,
                        child: DriftingZs(play: doze),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      head,
                      style: TextStyle(
                        color: s.trading ? c.up : c.text,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(sub, style: TextStyle(color: c.muted, fontSize: 12)),
                  ],
                ),
              ),
              if (board != null) ...[
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      t('stocks.session.prices'),
                      style: TextStyle(
                        color: c.faint,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      dayMonth(board),
                      style: fructaFonts.numeric(
                        color: c.text,
                        size: 12.5,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The two chips under a stock's hero price: which session the figure is
/// from, and whether the NSE is trading now. The info button explains VWAP.
class StockSessionChips extends ConsumerStatefulWidget {
  const StockSessionChips({super.key, required this.priceAsOf});

  /// The stock's `price_as_of`, YYYY-MM-DD.
  final String? priceAsOf;

  @override
  ConsumerState<StockSessionChips> createState() => _StockSessionChipsState();
}

class _StockSessionChipsState extends ConsumerState<StockSessionChips> {
  bool _why = false;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = ref.watch(marketSessionProvider);
    final raw = widget.priceAsOf;
    final asOf = raw == null ? null : DateTime.tryParse(raw);

    Widget chip({required Widget child, bool filled = false}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: filled ? c.s2 : null,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: filled ? c.line : c.line2),
      ),
      child: child,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (asOf != null)
                chip(
                  filled: true,
                  child: Text(
                    t('stocks.session.chip', {'date': dayMonth(asOf)}),
                    style: fructaFonts.numeric(
                      color: c.text,
                      size: 12,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
              chip(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (s.trading)
                      const PulseDot(size: 7)
                    else
                      const BreathingRing(size: 8, stroke: 1.5),
                    const SizedBox(width: 7),
                    Text(
                      s.trading
                          ? t('stocks.session.trading')
                          : '${t('stocks.session.closed')} \u00b7 ${s.opensLabel()}',
                      style: TextStyle(color: c.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: t('stocks.vwap.label'),
                onPressed: () => setState(() => _why = !_why),
                icon: Icon(Icons.info_outline, size: 18, color: c.muted),
              ),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _why
                ? Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 4, right: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: c.s2,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      t('stocks.vwap.body'),
                      style: TextStyle(
                        color: c.muted,
                        fontSize: 13,
                        height: 1.45,
                      ),
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

/// "Top movers, Fri": the movers pill names the session its moves are from.
/// Falls back to plain "Top movers" when no counter carries a date.
String moversLabel(DateTime? board) => board == null
    ? t('stocks.sort.movers')
    : t('stocks.sort.moversDay', {'day': shortDay(board)});
