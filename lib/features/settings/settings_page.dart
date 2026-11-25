import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/main_scaffold.dart';
import '../../core/i18n.dart';
import '../../core/settings_prefs.dart';
import '../../core/theme.dart';
import '../../core/widgets/kit.dart';
import '../../data/drive_backup_service.dart';
import '../../data/drive_sync.dart';
import '../../data/pro/pro_providers.dart';
import '../../data/providers.dart';
import '../../data/snapshot_providers.dart';
import '../backup/backup_ui.dart';
import '../backup/drive_backup_page.dart';
import '../blog/blog_page.dart';
import '../learn/learn_home_page.dart';
import '../pro/pro_settings_group.dart';
import '../reports/report_notify.dart';
import '../reports/reports_page.dart';
import '../wrap/wrap_engine.dart';
import '../wrap/wrap_viewer.dart';
import 'following_page.dart';
import 'notifications_page.dart';
import 'widgets/app_version_footer.dart';
import 'widgets/appearance_section.dart';

/// The You tab.
///
/// Reads top down as: what is on this phone (a three-figure strip), the plan
/// (a card for free users, one quiet row for members), the four places the
/// user goes most (tiles), then settings in plain groups with short labels
/// and no subtitles. Anything longer lives on the page a row opens.
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final prefs = ref.watch(settingsControllerProvider);
    final ctrl = ref.read(settingsControllerProvider.notifier);
    // Live value the LockGate actually reads; the pref persists the choice.
    final lockOn = ref.watch(appLockProvider);
    final followCount = ref.watch(subscriptionsProvider).length;
    final cfg = ref.watch(remoteConfigProvider);
    final wrap = ref.watch(weeklyWrapProvider);
    final wrapNew = ref.watch(wrapUnseenProvider);
    final report = ref.watch(newReportProvider);

    void push(Widget page) =>
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

    final tiles = <Widget>[
      _QuickTile(
        icon: Icons.notifications_none,
        title: t('settings.notifications'),
        sub: t(prefs.masterAlerts ? 'you.notif.on' : 'you.notif.offShort'),
        onTap: () => push(const NotificationsPage()),
      ),
      _QuickTile(
        icon: Icons.star_outline,
        title: t('you.following'),
        sub: t(followCount == 1 ? 'you.followingOne' : 'you.followingMany', {
          'n': '$followCount',
        }),
        onTap: () => push(const FollowingPage()),
      ),
      if (wrap.market.isNotEmpty)
        _QuickTile(
          icon: Icons.play_circle_outline,
          title: t('you.wrap'),
          sub: t('wrap.card.count', {'n': '${wrap.market.length}'}),
          badge: wrapNew ? const NewTag() : null,
          onTap: () => openWeeklyWrap(context),
        ),
      _QuickTile(
        icon: Icons.summarize_outlined,
        title: t('reports.title'),
        sub: report == null
            ? t('you.reportsShort')
            : t('reports.ready', {
                'month': monthName(report.from).split(' ').first,
              }),
        badge: report == null ? null : const NewTag(),
        onTap: () => push(const ReportsPage()),
      ),
    ];

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.only(top: 4, bottom: 120),
          children: [
            DisplayHeader(title: t('nav.you'), sub: t('settings.sub')),
            const SizedBox(height: 14),
            const _PhoneStrip(),

            // The plan. Renders nothing while Pro sales are switched off and
            // this phone has no membership.
            const ProSettingsGroup(),

            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: _TileGrid(children: tiles),
            ),

            SectionHeader(title: t('settings.appearance')),
            const SizedBox(height: 4),
            const SettingsGroup(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(16, 14, 16, 16),
                  child: AppearanceSection(),
                ),
              ],
            ),

            SectionHeader(title: t('you.privacy')),
            const SizedBox(height: 4),
            SettingsGroup(
              children: [
                SettingsRow(
                  icon: Icons.lock_outline,
                  iconTint: c.accent,
                  title: t('settings.security.biometric'),
                  trailing: fructaToggle(
                    value: lockOn,
                    onChanged: (v) {
                      // set() persists to Hive and updates the live value.
                      ref.read(appLockProvider.notifier).set(v);
                      ctrl.setBiometricLock(v); // persisted mirror
                    },
                  ),
                ),
                SettingsRow(
                  icon: Icons.visibility_off_outlined,
                  iconTint: c.accent,
                  title: t('settings.security.hideBalances'),
                  showDivider: false,
                  trailing: fructaToggle(
                    value: prefs.hideBalances,
                    onChanged: ctrl.setHideBalances,
                  ),
                ),
              ],
            ),

            SectionHeader(title: t('you.backup')),
            const SizedBox(height: 4),
            SettingsGroup(
              children: [
                const _DriveRow(),
                SettingsRow(
                  icon: Icons.key_outlined,
                  iconTint: c.accent,
                  title: t('you.recoveryCode'),
                  onTap: () => showBackupSheet(context, ref),
                ),
                SettingsRow(
                  icon: Icons.settings_backup_restore,
                  iconTint: c.accent,
                  title: t('settings.data.restore'),
                  showDivider: false,
                  onTap: () => showRestoreSheet(context, ref),
                ),
              ],
            ),

            SectionHeader(title: t('settings.learn.title')),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: _TileGrid(
                children: [
                  _QuickTile(
                    icon: Icons.school_outlined,
                    title: cfg.string(
                      'learn.card.title',
                      t('settings.learn.title'),
                    ),
                    sub: t('you.learnShort'),
                    onTap: () => push(const LearnHomePage()),
                  ),
                  _QuickTile(
                    icon: Icons.menu_book_outlined,
                    title: t('settings.blog.title'),
                    sub: t('settings.blog.subtitle'),
                    onTap: () => push(const BlogPage()),
                  ),
                ],
              ),
            ),

            if (kDebugMode) const _DeveloperSection(),

            const SizedBox(height: 22),
            const AppVersionFooter(),
          ],
        ),
      ),
    );
  }
}

/// Holdings, follows and the Drive backup, as three tappable figures. What is
/// on this phone, at a glance. Counts only: never an amount.
class _PhoneStrip extends ConsumerWidget {
  const _PhoneStrip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final holdings = ref.watch(holdingsProvider).length;
    final follows = ref.watch(subscriptionsProvider).length;
    final drive = ref.watch(driveStatusProvider);
    final last = drive.lastBackup;
    final fresh =
        last != null && DateTime.now().difference(last).inDays < 7;
    final dot = !drive.connected
        ? c.faint
        : fresh
        ? c.up
        : c.accent;

    Widget cell({
      required Widget top,
      required String label,
      required VoidCallback onTap,
      bool divider = true,
    }) => Expanded(
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          decoration: BoxDecoration(
            border: divider
                ? Border(left: BorderSide(color: c.line))
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              top,
              const SizedBox(height: 2),
              Text(label, style: TextStyle(color: c.muted, fontSize: 12)),
            ],
          ),
        ),
      ),
    );

    Text figure(String v) => Text(
      v,
      style: fructaFonts.numeric(
        color: c.text,
        size: 22,
        weight: FontWeight.w600,
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Material(
        color: c.s1,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: c.line),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              cell(
                top: figure('$holdings'),
                label: t('you.stat.holdings'),
                divider: false,
                onTap: () => ref.read(selectedTabProvider.notifier).state =
                    AppTab.portfolio,
              ),
              cell(
                top: figure('$follows'),
                label: t('you.following'),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const FollowingPage()),
                ),
              ),
              cell(
                top: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: dot,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        !drive.connected
                            ? t('you.stat.backupOff')
                            : last == null
                            ? t('drive.never')
                            : driveAgo(last),
                        style: TextStyle(
                          color: c.text,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          height: 1.9,
                        ),
                      ),
                    ),
                  ],
                ),
                label: t('you.stat.backup'),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const DriveBackupPage()),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Two columns of tiles that grow with their text, so a large text size never
/// clips a label. An odd tile out sits alone on the last row.
class _TileGrid extends StatelessWidget {
  const _TileGrid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += 2) {
      final right = i + 1 < children.length ? children[i + 1] : null;
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: children[i]),
              const SizedBox(width: 10),
              Expanded(child: right ?? const SizedBox.shrink()),
            ],
          ),
        ),
      );
      if (right != null && i + 2 < children.length) {
        rows.add(const SizedBox(height: 10));
      }
    }
    return Column(children: rows);
  }
}

/// A place the user goes often: icon, name, and one short status line.
class _QuickTile extends StatelessWidget {
  const _QuickTile({
    required this.icon,
    required this.title,
    required this.sub,
    required this.onTap,
    this.badge,
  });

  final IconData icon;
  final String title;
  final String sub;
  final VoidCallback onTap;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Material(
      color: c.s1,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: c.line),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: c.accentSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, size: 18, color: c.accentInk),
                  ),
                  const Spacer(),
                  ?badge,
                ],
              ),
              const SizedBox(height: 10),
              Text(
                title,
                style: TextStyle(
                  color: c.text,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(sub, style: TextStyle(color: c.muted, fontSize: 12.5)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Google Drive with its state and the one action that fits it: back up now
/// when connected, connect when not.
class _DriveRow extends ConsumerStatefulWidget {
  const _DriveRow();

  @override
  ConsumerState<_DriveRow> createState() => _DriveRowState();
}

class _DriveRowState extends ConsumerState<_DriveRow> {
  bool _busy = false;

  Future<void> _backupNow() async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final at = await ref.read(driveBackupServiceProvider).backup();
      if (at != null) {
        await ref.read(driveStatusProvider.notifier).backedUp(at);
      }
    } catch (_) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(t('you.backupFailed'))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final drive = ref.watch(driveStatusProvider);
    final last = drive.lastBackup;
    void open() => Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const DriveBackupPage()));

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: open,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.line)),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: drive.connected ? c.upSoft : c.s2,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.add_to_drive_rounded,
                  size: 20,
                  color: drive.connected ? c.up : c.muted,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t('drive.name'),
                      style: TextStyle(
                        color: c.text,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      !drive.connected
                          ? t('drive.notConnected')
                          : last == null
                          ? t('drive.never')
                          : t('you.backedUp', {'when': driveAgo(last)}),
                      style: TextStyle(color: c.muted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                onPressed: drive.connected
                    ? (_busy ? null : _backupNow)
                    : open,
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.text,
                  side: BorderSide(color: c.line2),
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                child: _busy
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: c.accent,
                        ),
                      )
                    : Text(
                        t(drive.connected ? 'you.backupNow' : 'you.connect'),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Debug builds only, folded away: unlock Pro on this phone for testing.
class _DeveloperSection extends ConsumerStatefulWidget {
  const _DeveloperSection();

  @override
  ConsumerState<_DeveloperSection> createState() => _DeveloperSectionState();
}

class _DeveloperSectionState extends ConsumerState<_DeveloperSection> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final on = ref.watch(debugProProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
      child: Material(
        color: c.bg,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: c.line2),
        ),
        child: Column(
          children: [
            InkWell(
              onTap: () => setState(() => _open = !_open),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 13,
                ),
                child: Row(
                  children: [
                    Icon(Icons.code_rounded, size: 18, color: c.muted),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        t('you.dev'),
                        style: TextStyle(
                          color: c.muted,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      t('you.devHint'),
                      style: TextStyle(color: c.faint, fontSize: 11.5),
                    ),
                    const SizedBox(width: 6),
                    AnimatedRotation(
                      turns: _open ? 0.5 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: Icon(
                        Icons.expand_more_rounded,
                        size: 18,
                        color: c.faint,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _open
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              t('you.devPro'),
                              style: TextStyle(color: c.text, fontSize: 14),
                            ),
                          ),
                          fructaToggle(
                            value: on,
                            onChanged: (v) =>
                                ref.read(debugProProvider.notifier).set(v),
                          ),
                        ],
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }
}
