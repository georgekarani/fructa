import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/analytics.dart';
import '../../core/config.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../data/pro/pro_providers.dart';
import '../../data/pro/pro_service.dart';
import 'pro_widgets.dart';

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _date(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

/// Settings block for Fructa Pro: current status, restore, and a route to the
/// store's own subscription page. Hidden entirely while Pro is switched off
/// remotely, so it ships dark with everything else.
class ProSettingsGroup extends ConsumerStatefulWidget {
  const ProSettingsGroup({super.key});

  @override
  ConsumerState<ProSettingsGroup> createState() => _ProSettingsGroupState();
}

class _ProSettingsGroupState extends ConsumerState<ProSettingsGroup> {
  bool _restoring = false;

  /// One line describing where the subscription stands. Billing trouble wins
  /// over everything else because it is the only state that needs action.
  String _statusLine(ProState s) {
    if (!s.active) return t('you.pro.pitch');
    if (s.billingIssue) return t('you.pro.billing');
    final end = s.expiresAt;
    if (end == null) return t('you.pro.active');
    final d = {'date': _date(end)};
    if (s.inTrial) {
      return t(s.willRenew ? 'you.pro.trialRenews' : 'you.pro.trialEnds', d);
    }
    return t(s.willRenew ? 'you.pro.renews' : 'you.pro.ends', d);
  }

  Future<void> _manage(ProState s) async {
    final fallback = defaultTargetPlatform == TargetPlatform.iOS
        ? Config.appleManageSubscriptionsUrl
        : Config.googleManageSubscriptionsUrl;
    final uri = Uri.tryParse(s.managementUrl ?? fallback);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('[fructa] manage subscription link failed: $e');
    }
  }

  Future<void> _restore() async {
    if (_restoring) return;
    final messenger = ScaffoldMessenger.of(context);
    final c = context.c;
    setState(() => _restoring = true);

    final outcome = await ref.read(proProvider.notifier).restore();
    Analytics.restorePurchases(outcome: outcome.name);
    if (!mounted) return;
    setState(() => _restoring = false);

    final msg = switch (outcome) {
      PurchaseOutcome.success => t('you.restore.done'),
      PurchaseOutcome.offline => t('you.restore.offline'),
      _ => t('you.restore.none'),
    };
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            msg,
            style: TextStyle(color: c.text, fontSize: 13.5, height: 1.4),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    // Subscribers keep Restore and Manage even while sales are switched off.
    if (!ref.watch(proEnabledProvider) && !ref.watch(isProProvider)) {
      return const SizedBox.shrink();
    }
    final s = ref.watch(proProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: s.active ? _member(context, s) : _pitch(context),
    );
  }

  /// Subscribers: one quiet row. Their membership, never the word Pro.
  Widget _member(BuildContext context, ProState s) {
    final c = context.c;
    final tone = s.billingIssue ? c.down : c.accent;
    return Material(
      color: c.s1,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: s.billingIssue ? c.down : c.line),
      ),
      child: InkWell(
        onTap: () => _manage(s),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: _accentGradient(tone),
                ),
                child: Icon(
                  Icons.workspace_premium_outlined,
                  size: 21,
                  color: s.billingIssue ? c.s1 : c.onAccent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t('you.membership'),
                      style: TextStyle(
                        color: c.text,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _statusLine(s),
                      style: TextStyle(
                        color: s.billingIssue ? c.down : c.muted,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                t('you.manage'),
                style: TextStyle(
                  color: c.accentInk,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.open_in_new, size: 16, color: c.faint),
            ],
          ),
        ),
      ),
    );
  }

  /// Free users: the plan as a card in the accent's own gradient, the four
  /// things it adds as chips, and the two actions. No paragraph of copy.
  Widget _pitch(BuildContext context) {
    final c = context.c;
    final ink = c.onAccent;
    final chips = [
      t('you.pro.chip.week'),
      t('you.pro.chip.statements'),
      t('you.pro.chip.alerts'),
      t('you.pro.chip.reports'),
    ];
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: _accentGradient(c.accent),
        boxShadow: [
          BoxShadow(
            color: c.accent.withValues(alpha: 0.28),
            blurRadius: 30,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -60,
            top: -70,
            child: IgnorePointer(
              child: Container(
                width: 220,
                height: 220,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      c.s1.withValues(alpha: 0.45),
                      c.s1.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.auto_awesome_rounded, size: 18, color: ink),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        t('you.pro.title'),
                        style: TextStyle(
                          color: ink,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      t('you.pro.kicker'),
                      style: TextStyle(
                        color: ink.withValues(alpha: 0.85),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final chip in chips)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: ink.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          chip,
                          style: TextStyle(
                            color: ink,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Material(
                      color: ink,
                      shape: const StadiumBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => openPaywall(context, source: 'settings'),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 12,
                          ),
                          child: Text(
                            t('you.pro.try'),
                            style: TextStyle(
                              color: c.accent,
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    TextButton(
                      onPressed: _restoring ? null : _restore,
                      child: _restoring
                          ? SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: ink,
                              ),
                            )
                          : Text(
                              t('you.pro.restoreShort'),
                              style: TextStyle(
                                color: ink.withValues(alpha: 0.9),
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The accent as a lit surface: a lighter top, the accent, a deeper bottom.
/// Shallow on purpose, so the accent's own text colour reads across all of it.
LinearGradient _accentGradient(Color accent) {
  final h = HSLColor.fromColor(accent);
  Color at(double l) => h.withLightness(l.clamp(0.0, 1.0)).toColor();
  return LinearGradient(
    begin: const Alignment(-0.6, -1),
    end: const Alignment(0.6, 1),
    colors: [at(h.lightness + 0.1), accent, at(h.lightness * 0.8)],
    stops: const [0, 0.5, 1],
  );
}
