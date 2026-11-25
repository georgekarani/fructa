import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/category_colors.dart';
import '../../core/i18n.dart';
import '../../core/local_notify.dart';
import '../../core/motion/motion.dart';
import '../../core/settings_prefs.dart';
import '../../core/theme.dart';
import '../../core/widgets/fund_logo.dart';
import '../../core/widgets/reveal_text.dart';
import '../../data/providers.dart';
import '../../data/snapshot_providers.dart';
import '../company/company_page.dart';
import '../pro/pro_widgets.dart';
import '../statements/statement_controller.dart';
import '../reports/report_archive.dart';
import '../reports/report_notify.dart';
import 'wrap_chart.dart';
import 'wrap_engine.dart';
import 'wrap_feed.dart';
import 'wrap_for_you.dart';

/// Opens the Weekly wrap full screen at [start].
Future<void> openWeeklyWrap(BuildContext context, {int start = 0}) =>
    openWrap(context, WrapViewer(start: start));

/// Opens any wrap (a saved week, a month) full screen.
Future<void> openWrap(BuildContext context, WrapViewer viewer) =>
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (_, _, _) => viewer,
        transitionsBuilder: (_, a, _, child) => FadeTransition(
          opacity: a,
          child: ScaleTransition(
            scale: Tween(
              begin: 0.96,
              end: 1.0,
            ).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
            child: child,
          ),
        ),
      ),
    );

/// Story colours. Stories are always drawn on the dark palette, in both app
/// themes, so they feel like their own full-screen space and a shared card
/// looks the same whoever posts it.
final _d = fructaColors.dark(fructaAccent.gold);

Color _tone(WrapTone t) => switch (t) {
  WrapTone.up => _d.up,
  WrapTone.down => _d.down,
  WrapTone.info => fundTypeColor('fixed_income'),
  WrapTone.tbill => categoryColor('tbill'),
  WrapTone.accent => _d.accent,
};

/// The Weekly wrap: market stories, then the user's own (Pro).
///
/// Tap the right side for the next story, the left for the previous; each
/// advances by itself after six seconds, and holding a finger down pauses it.
class WrapViewer extends ConsumerStatefulWidget {
  const WrapViewer({
    super.key,
    this.start = 0,
    this.slides,
    this.kicker,
    this.range,
    this.onPdf,
  });

  final int start;

  /// A fixed set of slides (a saved week, a month). Null plays this week's
  /// live wrap, with the Pro gate on the personal part.
  final List<WrapSlide>? slides;

  /// Header overrides for a fixed set, e.g. "October wrap".
  final String? kicker;
  final String? range;

  /// Shown as "Save as PDF" on the last slide.
  final Future<void> Function()? onPdf;

  @override
  ConsumerState<WrapViewer> createState() => _WrapViewerState();
}

class _WrapViewerState extends ConsumerState<WrapViewer>
    with SingleTickerProviderStateMixin {
  late int _i = widget.start;
  late final AnimationController _clock =
      AnimationController(vsync: this, duration: const Duration(seconds: 6))
        ..addStatusListener((s) {
          if (s == AnimationStatus.completed) _next();
        });
  final _shot = GlobalKey();

  /// True for the frame the story is captured in: buttons give way to the
  /// share footer and every animation shows its final state.
  bool _sharing = false;

  /// The current story's glow colour, kept for the share image's margins.
  Color _glow = _d.accent;
  int _count = 1;

  @override
  void initState() {
    super.initState();
    _clock.forward();
    // Opening the live wrap counts as watching it: the NEW tag clears and
    // Friday's notification is no longer needed.
    if (widget.slides == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final to = ref.read(weeklyWrapProvider).to;
        ref.read(wrapSeenProvider.notifier).mark(WrapArchive.weekId(to));
        LocalNotify.cancelIds([wrapNotificationId(to)]);
      });
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  void _go(int i) {
    if (i < 0) return;
    if (i >= _count) {
      Navigator.of(context).maybePop();
      return;
    }
    setState(() => _i = i);
    _clock
      ..reset()
      ..forward();
  }

  void _next() => _go(_i + 1);

  Future<void> _share() async {
    _clock.stop();
    setState(() => _sharing = true);
    try {
      // Two frames: one to lay out the share footer, one to paint it.
      await WidgetsBinding.instance.endOfFrame;
      await WidgetsBinding.instance.endOfFrame;
      final boundary =
          _shot.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final shot = await boundary.toImage(pixelRatio: 3);
      final image = await _storyFrame(shot, _glow);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) return;
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/fructa-story.png');
      await file.writeAsBytes(bytes.buffer.asUint8List());
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path)], text: t('wrap.shareText')),
      );
    } finally {
      if (mounted) {
        setState(() => _sharing = false);
        _clock.forward();
      }
    }
  }

  /// Places the captured story on a 1080 by 1920 frame, the size stories and
  /// status updates use, with the same glow filling any margin.
  static Future<ui.Image> _storyFrame(ui.Image shot, Color glow) async {
    const w = 1080.0;
    const h = 1920.0;
    const frame = Rect.fromLTWH(0, 0, w, h);
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec, frame);
    canvas.drawRect(frame, Paint()..color = _d.bg);
    canvas.drawRect(
      frame,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.6, -1.1),
          radius: 1.3,
          colors: [glow.withValues(alpha: 0.30), _d.bg.withValues(alpha: 0)],
        ).createShader(frame),
    );
    final scale = math.min(w / shot.width, h / shot.height);
    final dw = shot.width * scale;
    final dh = shot.height * scale;
    canvas.drawImageRect(
      shot,
      Rect.fromLTWH(0, 0, shot.width.toDouble(), shot.height.toDouble()),
      Rect.fromLTWH((w - dw) / 2, (h - dh) / 2, dw, dh),
      Paint()..filterQuality = FilterQuality.high,
    );
    return rec.endRecording().toImage(w.toInt(), h.toInt());
  }

  @override
  Widget build(BuildContext context) {
    final wrap = ref.watch(weeklyWrapProvider);
    final unlocked = ref.watch(wrapPersonalUnlockedProvider);
    final fixed = widget.slides;
    final slides = fixed ?? [...wrap.market, if (unlocked) ...wrap.personal];
    // A free user with personal data gets one locked "Your week" slide.
    final locked = fixed == null && !unlocked && wrap.personal.isNotEmpty;
    _count = slides.length + (locked ? 1 : 0);
    if (_count == 0) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => Navigator.of(context).maybePop(),
      );
      return const SizedBox.shrink();
    }
    final i = _i.clamp(0, _count - 1);
    final onLocked = locked && i == slides.length;
    final slide = onLocked ? null : slides[i];
    final tone = slide == null ? _d.accent : _tone(slide.tone);
    // The glow takes the fund's brand colour; the figures keep the story's
    // tone, so a drop still reads as a drop on any brand.
    final fundId = slide?.fundId;
    final brand = fundId == null ? null : ref.watch(brandColorProvider(fundId));
    final glow = brand == null ? tone : _d.brandOnBg(brand);
    _glow = glow;
    // Every story's history starts loading now, so each chart is ready (or
    // drawing from the snapshot line) the moment its story opens.
    for (final s in slides) {
      final id = s.fundId;
      if (id != null) ref.listen(historyProvider(id), (_, _) {});
    }

    return Scaffold(
      backgroundColor: _d.bg,
      body: GestureDetector(
        onLongPressStart: (_) => _clock.stop(),
        onLongPressEnd: (_) => _clock.forward(),
        onTapUp: (e) {
          final w = MediaQuery.sizeOf(context).width;
          e.globalPosition.dx < w * 0.3 ? _go(i - 1) : _go(i + 1);
        },
        child: Stack(
          children: [
            Positioned.fill(
              child: AnimatedContainer(
                duration: Duration(
                  milliseconds: reduceMotion(context) ? 0 : 420,
                ),
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(-0.6, -1.1),
                    radius: 1.3,
                    colors: [
                      glow.withValues(alpha: 0.30),
                      _d.bg.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Progress bars redraw every frame; decorative, so kept out
                  // of the semantics tree.
                  ExcludeSemantics(
                    child: _Bars(count: _count, index: i, clock: _clock),
                  ),
                  _Header(
                    kicker:
                        widget.kicker ??
                        t(
                          onLocked || (slide?.personal ?? false)
                              ? 'wrap.kickerYou'
                              : 'wrap.kickerMarket',
                        ),
                    range:
                        widget.range ??
                        t('wrap.range', {'range': _range(wrap.from, wrap.to)}),
                    onShare: onLocked ? null : _share,
                  ),
                  Expanded(
                    child: onLocked
                        ? _LockedSlide(onUnlocked: () => setState(() {}))
                        : RepaintBoundary(
                            key: _shot,
                            child: AnimatedContainer(
                              duration: Duration(
                                milliseconds: reduceMotion(context) ? 0 : 420,
                              ),
                              // The glow continues under the story, so the
                              // shared image carries it too.
                              decoration: BoxDecoration(
                                color: _d.bg,
                                gradient: RadialGradient(
                                  center: const Alignment(-0.7, -1.25),
                                  radius: 1.25,
                                  colors: [
                                    glow.withValues(alpha: 0.18),
                                    _d.bg.withValues(alpha: 0),
                                  ],
                                ),
                              ),
                              child: _SlideBody(
                                key: ValueKey(i),
                                slide: slide!,
                                tone: tone,
                                index: i,
                                sharing: _sharing,
                                // Scrubbing a chart holds the story, like a
                                // long press does.
                                onScrub: (on) =>
                                    on ? _clock.stop() : _clock.forward(),
                              ),
                            ),
                          ),
                  ),
                  if (widget.onPdf != null && i == _count - 1)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: _d.text,
                          foregroundColor: _d.bg,
                          minimumSize: const Size.fromHeight(50),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () async {
                          _clock.stop();
                          await widget.onPdf!();
                        },
                        icon: const Icon(
                          Icons.picture_as_pdf_outlined,
                          size: 18,
                        ),
                        label: Text(t('reports.savePdf')),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _range(DateTime a, DateTime b) => '${a.day} to ${dayLabel(b)}';
}

class _Bars extends StatelessWidget {
  const _Bars({required this.count, required this.index, required this.clock});

  final int count;
  final int index;
  final AnimationController clock;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: Row(
        children: [
          for (var k = 0; k < count; k++) ...[
            if (k > 0) const SizedBox(width: 4),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: SizedBox(
                  height: 3,
                  child: k == index
                      ? AnimatedBuilder(
                          animation: clock,
                          builder: (_, _) => LinearProgressIndicator(
                            value: clock.value,
                            backgroundColor: _d.text.withValues(alpha: 0.25),
                            valueColor: AlwaysStoppedAnimation(_d.text),
                          ),
                        )
                      : ColoredBox(
                          color: _d.text.withValues(
                            alpha: k < index ? 1 : 0.25,
                          ),
                        ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.kicker, required this.range, this.onShare});

  final String kicker;
  final String range;
  final VoidCallback? onShare;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 10, 6, 0),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  kicker,
                  style: TextStyle(
                    color: _d.text,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(range, style: TextStyle(color: _d.muted, fontSize: 12)),
              ],
            ),
          ),
          if (onShare != null)
            IconButton(
              tooltip: t('wrap.share'),
              onPressed: onShare,
              icon: Icon(Icons.ios_share_rounded, color: _d.text),
            ),
          IconButton(
            tooltip: t('common.close'),
            onPressed: () => Navigator.of(context).maybePop(),
            icon: Icon(Icons.close_rounded, color: _d.text),
          ),
        ],
      ),
    );
  }
}

class _SlideBody extends ConsumerWidget {
  const _SlideBody({
    super.key,
    required this.slide,
    required this.tone,
    required this.index,
    required this.onScrub,
    this.sharing = false,
  });

  final WrapSlide slide;
  final Color tone;
  final int index;
  final ValueChanged<bool> onScrub;

  /// Capturing for share: final frame, no buttons, the share footer.
  final bool sharing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(
      settingsControllerProvider.select((p) => p.hideBalances),
    );
    final masked = hidden && slide.personal && slide.big.startsWith('+KES');
    final funds = ref.watch(fundsByIdProvider);
    final fund = slide.fundId == null ? null : funds[slide.fundId];
    final charted = slide.chart != WrapChartKind.none;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The fund's own logo beside the story tag; stories about the market
          // as a whole keep the tag alone.
          Row(
            children: [
              if (fund != null) ...[
                FundLogo(
                  domain: fund.logoDomain,
                  seed: fund.manager,
                  logoUrl: ref.watch(logoUrlProvider(fund.id)),
                  brandColor: ref.watch(brandColorProvider(fund.id)),
                  size: 40,
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t(slide.tagKey),
                      style: TextStyle(
                        color: tone,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.1,
                      ),
                    ),
                    if (fund != null && fund.manager.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        fund.manager,
                        style: TextStyle(color: _d.muted, fontSize: 12),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            slide.title,
            style: TextStyle(
              color: _d.text,
              fontSize: 22,
              height: 1.25,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 14),
          StretchSwap(
            value: index,
            playOnMount: true,
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: _CountUp(
                masked ? 'KES \u2022\u2022\u2022\u2022' : slide.big,
                done: sharing,
                style: fructaFonts.numeric(
                  color: tone,
                  size: 64,
                  weight: FontWeight.w600,
                  letterSpacing: -2,
                  height: 1,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            slide.unit,
            style: TextStyle(color: _d.muted, fontSize: 15, height: 1.35),
          ),
          if (charted) ...[
            const SizedBox(height: 14),
            // Takes the room left on short phones, never more than 260.
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 260),
                  child: StoryChart(
                    slide: slide,
                    tone: tone,
                    palette: _d,
                    onScrub: onScrub,
                    finished: sharing,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TrendStrip(slide: slide, palette: _d),
            const SizedBox(height: 10),
          ] else
            const SizedBox(height: 22),
          RevealText(
            slide.line,
            collapsedLines: charted ? 2 : 3,
            style: TextStyle(color: _d.text, fontSize: 17, height: 1.45),
          ),
          // What this story means for the user's own money. Never in a
          // shared image.
          if (!sharing) ...[
            const SizedBox(height: 12),
            ForYouPanel(slide: slide, palette: _d),
          ],
          if (!charted) const Spacer() else const SizedBox(height: 16),
          if (sharing)
            const _ShareFooter()
          else if (fund != null)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: _d.text,
                  side: BorderSide(color: _d.text.withValues(alpha: 0.3)),
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () => Navigator.of(
                  context,
                ).push(MaterialPageRoute(builder: (_) => CompanyPage(fund))),
                child: Text(t('wrap.openFund')),
              ),
            ),
          if (!sharing) ...[
            const SizedBox(height: 10),
            // Branding inside the captured area, so every shared card says
            // where it came from.
            Text(
              t('wrap.brand'),
              style: TextStyle(color: _d.faint, fontSize: 11.5),
            ),
          ],
        ],
      ),
    );
  }
}

/// What a shared story ends with in place of its buttons: the Fructa mark,
/// the address and one line on what Fructa is.
class _ShareFooter extends StatelessWidget {
  const _ShareFooter();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Image.asset('assets/icons/logo.png', width: 24, height: 24),
        ),
        const SizedBox(width: 8),
        Text(
          t('wrap.share.site'),
          style: TextStyle(
            color: _d.text,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            t('wrap.share.tagline'),
            textAlign: TextAlign.right,
            style: TextStyle(color: _d.faint, fontSize: 11.5),
          ),
        ),
      ],
    ),
  );
}

/// The headline figure counting up from zero to its value, keeping the sign,
/// decimals and digit grouping of the text. Text with no number, or reduced
/// motion, shows as is.
class _CountUp extends StatefulWidget {
  const _CountUp(this.text, {required this.style, this.done = false});

  final String text;
  final TextStyle style;

  /// Shows the final value at once (the story is being captured).
  final bool done;

  @override
  State<_CountUp> createState() => _CountUpState();
}

class _CountUpState extends State<_CountUp>
    with SingleTickerProviderStateMixin {
  static final _number = RegExp(r'\d[\d,]*(?:\.\d+)?');

  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    reduceMotion(context) ? _c.value = 1 : _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  String _at(double p) {
    final m = _number.firstMatch(widget.text);
    if (m == null || p >= 1) return widget.text;
    final raw = m.group(0)!;
    final grouped = raw.contains(',');
    final clean = raw.replaceAll(',', '');
    final dot = clean.indexOf('.');
    final dp = dot < 0 ? 0 : clean.length - dot - 1;
    var out = (double.parse(clean) * p).toStringAsFixed(dp);
    if (grouped) out = _group(out);
    return widget.text.replaceRange(m.start, m.end, out);
  }

  /// Thousands separators on the whole part.
  static String _group(String s) {
    final parts = s.split('.');
    final whole = parts.first.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return parts.length > 1 ? '$whole.${parts[1]}' : whole;
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, _) => Text(
      widget.done ? widget.text : _at(Curves.easeOutCubic.transform(_c.value)),
      style: widget.style,
    ),
  );
}

/// "Now, your week" for a free user: what Pro would show, blurred.
class _LockedSlide extends ConsumerWidget {
  const _LockedSlide({required this.onUnlocked});

  final VoidCallback onUnlocked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(26, 60, 26, 24),
      child: Column(
        children: [
          const ProBadge(),
          const SizedBox(height: 18),
          Text(
            t('wrap.locked.title'),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _d.text,
              fontSize: 28,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            t('wrap.locked.body'),
            textAlign: TextAlign.center,
            style: TextStyle(color: _d.muted, fontSize: 15.5, height: 1.5),
          ),
          const SizedBox(height: 28),
          ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 7, sigmaY: 7),
            child: Container(
              width: 220,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _d.s2,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                children: [
                  Text(
                    '+KES 1,2xx',
                    style: fructaFonts.numeric(
                      color: _d.up,
                      size: 34,
                      weight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    t('wrap.locked.earned'),
                    style: TextStyle(color: _d.text, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
          const Spacer(),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _d.text,
                foregroundColor: _d.bg,
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: () async {
                if (await ensurePro(context, ref, source: 'weekly_wrap')) {
                  onUnlocked();
                }
              },
              child: Text(
                t('wrap.locked.cta'),
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Week last written to the archive this session, so the card saves once.
String? _archivedWeek;

/// Today's way in: the week's lead story as a card, with the next two
/// stories peeking out behind it in their brand colours.
///
/// The front card is a small story: the fund's logo and brand glow, the tag,
/// the figure and its line drawing in. "+N more stories" says what else is
/// waiting. Market stories only, so Today never shows an amount. The cards
/// behind bob gently; nothing moves under reduced motion.
class WeeklyWrapCard extends ConsumerStatefulWidget {
  const WeeklyWrapCard({super.key, this.leading = false});

  /// The card leads Today (weekends), straight under the ticker, so it drops
  /// the gap it keeps when it follows another section.
  final bool leading;

  @override
  ConsumerState<WeeklyWrapCard> createState() => _WeeklyWrapCardState();
}

class _WeeklyWrapCardState extends ConsumerState<WeeklyWrapCard>
    with SingleTickerProviderStateMixin {
  // Created in initState so it can never be first touched in dispose().
  late final AnimationController _bob;

  @override
  void initState() {
    super.initState();
    _bob = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _bob.stop();
    } else if (!_bob.isAnimating) {
      _bob.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _bob.dispose();
    super.dispose();
  }

  /// A story's palette: from its fund's brand colour, or from the story's
  /// own tone when it has no fund.
  _StoryPalette _paletteOf(WrapSlide s) {
    final id = s.fundId;
    final brand = id == null ? null : ref.watch(brandColorProvider(id));
    return _StoryPalette.of(brand ?? _tone(s.tone));
  }

  @override
  Widget build(BuildContext context) {
    final wrap = ref.watch(weeklyWrapProvider);
    if (wrap.market.isEmpty && ref.watch(todayWrapProvider) == null) {
      return const SizedBox.shrink();
    }
    final week = WrapArchive.weekId(wrap.to);
    if (_archivedWeek != week) {
      _archivedWeek = week;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => ref.read(wrapArchiveProvider.notifier).saveWeek(wrap),
      );
    }
    final unlocked = ref.watch(wrapPersonalUnlockedProvider);
    // A day when something moved leads the card until it is watched; then
    // the card goes back to the week.
    final day = ref.watch(todayWrapProvider);
    final dayNew = day != null && ref.watch(daySeenProvider) != day.id;
    final daySlides = day?.slides ?? const <WrapSlide>[];
    final dayId = day?.id ?? '';
    if (!dayNew && wrap.market.isEmpty) return const SizedBox.shrink();
    final unseen = dayNew || ref.watch(wrapUnseenProvider);
    final total =
        wrap.market.length +
        (wrap.personal.isNotEmpty ? (unlocked ? wrap.personal.length : 1) : 0);
    final lead = dayNew ? daySlides.first : wrap.market.first;
    final behind = [
      if (dayNew) ...daySlides.skip(1),
      ...wrap.market.skip(dayNew ? 0 : 1),
    ].take(2).toList();
    final now = DateTime.now();
    // The week publishes Friday evening; on that day the card says so.
    final weekLater = now.weekday == DateTime.friday && now.hour < 18;
    final kicker = dayNew
        ? t('wrap.card.today', {'date': '${_weekday(now)} ${dayLabel(now)}'})
        : t('wrap.card.kicker', {
            'range': '${wrap.from.day} to ${dayLabel(wrap.to)}',
          });
    final footer = dayNew
        ? [
            if (daySlides.length > 1)
              t('wrap.card.moreToday', {'n': '${daySlides.length - 1}'}),
            if (weekLater) t('wrap.card.weekLater'),
          ].join(' · ')
        : !unseen
        ? t('wrap.card.watched')
        : total > 1
        ? t('wrap.card.more', {'n': '${total - 1}'})
        : t('wrap.card.title');
    void open() {
      if (dayNew) {
        ref.read(daySeenProvider.notifier).mark(dayId);
        openWrap(
          context,
          WrapViewer(
            slides: daySlides,
            kicker: t('wrap.kickerToday'),
            range: dayLabel(now),
          ),
        );
      } else {
        openWeeklyWrap(context);
      }
    }

    // The card is the lead story's own object: a cover in its brand gradient,
    // a slow blurred mesh, rings round the fund's logo and the week's line,
    // with a frosted panel carrying the words. It reads the same in both
    // themes; only the glass and the figure's shade follow the page.
    final c = context.c;
    final light = !c.isDark;
    final pal = _paletteOf(lead);
    final inkOn = light ? pal.ink : pal.inkLight;
    final onCover = _d.text;
    final funds = ref.watch(fundsByIdProvider);
    final fund = lead.fundId == null ? null : funds[lead.fundId];
    final calm = reduceMotion(context);
    final buttonBg = HSLColor.fromColor(pal.brand).lightness > 0.45
        ? pal.ink
        : pal.brand;

    // A card behind the front one: inset, raised, in its story's gradient.
    Widget peek(int depth, WrapSlide s) {
      final pp = _paletteOf(s);
      return AnimatedBuilder(
        animation: _bob,
        builder: (_, child) => Positioned(
          left: 12.0 * depth,
          right: 12.0 * depth,
          top: 18.0 - 9 * depth - 3 * Curves.easeInOut.transform(_bob.value),
          bottom: 18,
          child: child!,
        ),
        child: Opacity(
          opacity: light
              ? (depth == 1 ? 0.85 : 0.6)
              : (depth == 1 ? 0.75 : 0.5),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(26),
              gradient: pp.gradient,
            ),
          ),
        ),
      );
    }

    // One soft blob of the mesh, drifting a little with the bob.
    Widget blob(double left, double top, double w, double h, Color color) =>
        Positioned(
          left: left,
          top: top,
          child: Container(
            width: w,
            height: h,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.all(Radius.elliptical(w / 2, h / 2)),
            ),
          ),
        );

    final logo = Container(
      width: 64,
      height: 64,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: onCover,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(color: pal.shadow, blurRadius: 18, offset: const Offset(0, 6)),
        ],
      ),
      child: fund != null
          ? FundLogo(
              domain: fund.logoDomain,
              seed: fund.manager,
              logoUrl: ref.watch(logoUrlProvider(fund.id)),
              brandColor: pal.brand,
              size: 50,
            )
          : Icon(_toneIcon(lead.tone), size: 28, color: pal.ink),
    );

    final panel = ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 13, 14, 12),
          decoration: BoxDecoration(
            color: (light ? c.s1 : _d.s1).withValues(alpha: light ? 0.74 : 0.62),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: light
                  ? c.s1.withValues(alpha: 0.9)
                  : _d.text.withValues(alpha: 0.08),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t(lead.tagKey),
                style: TextStyle(
                  color: inkOn,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                lead.title,
                style: TextStyle(
                  color: c.text,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        lead.big,
                        style: fructaFonts.numeric(
                          color: inkOn,
                          size: 46,
                          weight: FontWeight.w600,
                          letterSpacing: -1.8,
                          height: 1,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    constraints: const BoxConstraints(minHeight: 40),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: unseen ? buttonBg : c.s2,
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: unseen
                          ? [
                              BoxShadow(
                                color: pal.shadow,
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ]
                          : null,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          unseen
                              ? Icons.play_arrow_rounded
                              : Icons.replay_rounded,
                          size: 18,
                          color: unseen ? onCover : c.text,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          t(unseen ? 'wrap.card.play' : 'wrap.card.again'),
                          style: TextStyle(
                            color: unseen ? onCover : c.text,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                footer.isEmpty ? t('wrap.card.todayOne') : footer,
                style: TextStyle(color: c.muted, fontSize: 12.5),
              ),
            ],
          ),
        ),
      ),
    );

    final cover = LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        return Stack(
          children: [
            Positioned.fill(
              child: Opacity(
                opacity: light ? 0.95 : 0.85,
                child: DecoratedBox(
                  decoration: BoxDecoration(gradient: pal.gradient),
                ),
              ),
            ),
            // The mesh: three blurred shapes in the brand, its partner shade
            // and the app accent, drifting with the bob.
            Positioned.fill(
              child: IgnorePointer(
                child: Opacity(
                  opacity: light ? 0.42 : 0.55,
                  child: ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(
                      sigmaX: 30,
                      sigmaY: 30,
                      tileMode: TileMode.decal,
                    ),
                    child: AnimatedBuilder(
                      animation: _bob,
                      builder: (_, _) {
                        final v = Curves.easeInOut.transform(_bob.value);
                        return Stack(
                          clipBehavior: Clip.none,
                          children: [
                            blob(-20 - 10 * v, -10 + 6 * v, 240, 200, pal.brand),
                            blob(w - 190 + 8 * v, 20 - 8 * v, 220, 200, pal.shift),
                            blob(
                              w * 0.42 - 12 * v,
                              150 + 6 * v,
                              200,
                              150,
                              c.accent.withValues(alpha: 0.55),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: CustomPaint(
                painter: _Rings(onCover.withValues(alpha: 0.22)),
              ),
            ),
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _Grain(
                    onCover.withValues(alpha: 0.10),
                    _d.bg.withValues(alpha: 0.08),
                  ),
                ),
              ),
            ),
            if (lead.series.length >= 2)
              Positioned(
                left: 0,
                right: 0,
                top: 70,
                height: 92,
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: calm ? 1.0 : 0.0, end: 1.0),
                  duration: const Duration(milliseconds: 1300),
                  curve: Curves.easeInOutCubic,
                  builder: (_, v, _) => CustomPaint(
                    painter: _CoverChart(lead.series, onCover, v),
                  ),
                ),
              ),
            Positioned(
              left: 16,
              right: 16,
              top: 15,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      kicker.toUpperCase(),
                      style: TextStyle(
                        color: onCover.withValues(alpha: 0.88),
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                  if (unseen)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: onCover,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        t('common.new'),
                        style: TextStyle(
                          color: pal.ink,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Positioned(right: 26, top: 40, child: logo),
            Positioned(left: 10, right: 10, bottom: 10, child: panel),
          ],
        );
      },
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(16, widget.leading ? 6 : 20, 16, 0),
      child: Semantics(
        button: true,
        label:
            '${t('wrap.card.title')}. ${t(lead.tagKey)}, ${lead.title}, ${lead.big}',
        child: SizedBox(
          height: 328,
          child: Stack(
            children: [
              for (var k = behind.length; k >= 1; k--) peek(k, behind[k - 1]),
              Positioned(
                left: 0,
                right: 0,
                top: 18,
                bottom: 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(26),
                    boxShadow: [
                      BoxShadow(
                        color: pal.shadowSoft,
                        blurRadius: 34,
                        offset: const Offset(0, 14),
                      ),
                    ],
                  ),
                  child: Material(
                    color: light ? c.s1 : _d.s1,
                    clipBehavior: Clip.antiAlias,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(26),
                      side: BorderSide(
                        color: light
                            ? c.line
                            : _d.text.withValues(alpha: 0.08),
                      ),
                    ),
                    child: Stack(
                      children: [
                        Positioned.fill(child: cover),
                        Positioned.fill(
                          child: Material(
                            type: MaterialType.transparency,
                            child: InkWell(onTap: open),
                          ),
                        ),
                      ],
                    ),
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

/// A story's colours, all derived from ONE brand colour so every fund gets
/// its own palette with no design work: a lighter, more saturated top, the
/// brand itself, a deep bottom, a hue-shifted partner for the mesh, a deep
/// ink that reads on white, a light ink that reads on the dark glass, and a
/// tinted shadow.
class _StoryPalette {
  const _StoryPalette._({
    required this.brand,
    required this.top,
    required this.bottom,
    required this.shift,
    required this.ink,
    required this.inkLight,
    required this.shadow,
    required this.shadowSoft,
  });

  factory _StoryPalette.of(Color brand) {
    final h = HSLColor.fromColor(brand);
    Color at(double dh, double s, double l, [double a = 1]) =>
        HSLColor.fromAHSL(
          a,
          ((h.hue + dh) % 360 + 360) % 360,
          s.clamp(0.0, 1.0),
          l.clamp(0.0, 1.0),
        ).toColor();
    final s = h.saturation;
    final l = h.lightness;
    return _StoryPalette._(
      brand: brand,
      top: at(-8, s * 1.1 + 0.1, l + 0.14),
      bottom: at(12, s * 0.9, l * 0.55),
      shift: at(40, s + 0.1, l + 0.1),
      ink: at(0, s, math.min(l, 0.32)),
      inkLight: at(0, s + 0.1, 0.72),
      shadow: at(0, s, l * 0.7, 0.38),
      shadowSoft: at(0, s, l, 0.18),
    );
  }

  final Color brand;
  final Color top;
  final Color bottom;
  final Color shift;
  final Color ink;
  final Color inkLight;
  final Color shadow;
  final Color shadowSoft;

  /// The cover, light at the top left to deep at the bottom right.
  LinearGradient get gradient => LinearGradient(
    begin: const Alignment(-0.6, -1),
    end: const Alignment(0.6, 1),
    colors: [top, brand, bottom],
    stops: const [0, 0.48, 1],
  );
}

/// The mark on the logo badge for a story with no fund.
IconData _toneIcon(WrapTone tone) => switch (tone) {
  WrapTone.up => Icons.trending_up_rounded,
  WrapTone.down => Icons.trending_down_rounded,
  WrapTone.info => Icons.insights_rounded,
  WrapTone.tbill => Icons.account_balance_rounded,
  WrapTone.accent => Icons.auto_awesome_rounded,
};

/// Concentric rings round the logo badge, like the grooves of a record.
class _Rings extends CustomPainter {
  const _Rings(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final centre = Offset(size.width - 58, 72);
    for (var i = 0; i < 6; i++) {
      canvas.drawCircle(centre, 44.0 + 30 * i, paint);
    }
  }

  @override
  bool shouldRepaint(_Rings old) => old.color != color;
}

/// Fine print-like grain: light and dark specks at fixed, seeded positions,
/// so the gradient reads as printed rather than flat.
class _Grain extends CustomPainter {
  const _Grain(this.light, this.dark);

  final Color light;
  final Color dark;

  void _specks(Canvas canvas, Size size, int seed, Color color) {
    final r = math.Random(seed);
    final n = (size.width * size.height / 70).round();
    final pts = [
      for (var i = 0; i < n; i++)
        Offset(r.nextDouble() * size.width, r.nextDouble() * size.height),
    ];
    canvas.drawPoints(
      ui.PointMode.points,
      pts,
      Paint()
        ..color = color
        ..strokeWidth = 1
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    _specks(canvas, size, 7, light);
    _specks(canvas, size, 11, dark);
  }

  @override
  bool shouldRepaint(_Grain old) => old.light != light || old.dark != dark;
}

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
String _weekday(DateTime d) => _weekdays[d.weekday - 1];

/// The lead story's recent line across the cover: a soft fill under a line
/// that draws in to [progress].
class _CoverChart extends CustomPainter {
  const _CoverChart(this.points, this.color, this.progress);

  final List<double> points;
  final Color color;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final lo = points.reduce(math.min);
    final hi = points.reduce(math.max);
    final span = hi - lo < 1e-9 ? 1.0 : hi - lo;
    final pts = [
      for (var i = 0; i < points.length; i++)
        Offset(
          size.width * i / (points.length - 1),
          hi - lo < 1e-9
              ? size.height / 2
              : size.height - 8 - (points[i] - lo) / span * (size.height - 26),
        ),
    ];
    final line = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (final p in pts.skip(1)) {
      line.lineTo(p.dx, p.dy);
    }
    final area = Path.from(line)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: 0.32 * progress),
            color.withValues(alpha: 0),
          ],
        ).createShader(Offset.zero & size),
    );
    final drawn = Path();
    for (final m in line.computeMetrics()) {
      drawn.addPath(m.extractPath(0, m.length * progress), Offset.zero);
    }
    canvas.drawPath(
      drawn,
      Paint()
        ..color = color.withValues(alpha: 0.95)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_CoverChart old) =>
      old.progress != progress || old.color != color || old.points != points;
}

/// Small accent tag for something the user has not opened yet.
class NewTag extends StatelessWidget {
  const NewTag({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: c.accent,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        t('common.new'),
        style: TextStyle(
          color: c.onAccent,
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}
