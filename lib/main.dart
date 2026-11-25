import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'app/app_root.dart';
import 'app/deep_link.dart';
import 'app/lock_gate.dart';
import 'core/analytics.dart';
import 'core/i18n.dart';
import 'core/local_notify.dart';
import 'core/push.dart';
import 'core/settings_prefs.dart';
import 'core/theme.dart';
import 'core/theme_controller.dart';
import 'data/pro/pro_service.dart';

Future<void> main() async {
  // The whole boot runs inside a guarded zone. Anything uncaught during
  // startup lands in the handler at the bottom and is printed to logcat rather
  // than silently freezing the launch screen, which is precisely what left the
  // release build stuck on the splash: an init threw or hung before runApp, so
  // the first frame never painted and there was nothing in the log to show why.
  runZonedGuarded<Future<void>>(
    () async {
      WidgetsFlutterBinding.ensureInitialized();

      // Draw behind the status and navigation bars (Android 15 edge-to-edge); SafeArea pads content.
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

      // Surface framework errors to logcat. print survives release builds
      // (unlike asserts / kDebugMode code), so this line is visible under the
      // `flutter` tag on a shipped APK.
      FlutterError.onError = (details) {
        FlutterError.presentError(details);
        debugPrint('[fructa] FlutterError: ${details.exceptionAsString()}');
        if (details.stack != null) debugPrint('[fructa] ${details.stack}');
      };

      // Hive is local and required before first paint: providers read these
      // boxes synchronously (settingsBoxProvider, Hive.box('settings') in
      // providers.dart). Hive never touches the network, so it cannot hang on a
      // dead connection; if it throws, the zone handler surfaces it.
      await Hive.initFlutter();
      await Hive.openBox('rates'); // cached snapshot + etag
      await Hive.openBox('holdings'); // on-device portfolio
      final settings = await Hive.openBox('settings'); // app lock, prefs, theme
      await Hive.openBox('alerts'); // rate-change feed

      // Localisation is a bundled asset load. Guarded and time-boxed so a bad
      // load can never wedge the splash.
      try {
        await L10n.load().timeout(const Duration(seconds: 5));
      } catch (e, st) {
        debugPrint('[fructa] L10n.load failed: $e\n$st');
      }

      // Both paths route identically. A tap on a server push and a tap on the
      // local fallback should land the user on the same screen. These are plain
      // function pointers, safe to assign before the SDKs finish initialising;
      // OneSignal replays a cold-start tap once its click listener is
      // registered inside Push.init, and this gives that target somewhere to
      // land.
      Push.onOpenTarget = handlePushTarget;
      LocalNotify.onOpenTarget = handlePushTarget;
      startWebLinks();

      // FIRST PAINT. Everything past this point is off the boot path. Nothing
      // that touches a platform SDK or the network is allowed to block the
      // first frame. Blocking it is what froze the launch screen, and a frozen
      // launch registers as an ANR, the same policy family that pulled the app.
      runApp(
        ProviderScope(
          // Hand the opened box to the theme controller (and settings prefs).
          overrides: [settingsBoxProvider.overrideWithValue(settings)],
          child: const FructaApp(),
        ),
      );

      // Push + local notifications, initialised AFTER the UI is up. Each is
      // time-boxed so a stuck platform channel or an offline FCM token fetch
      // degrades that one feature instead of the whole app, and each catch
      // names the culprit in logcat if either was the thing hanging boot.
      unawaited(() async {
        // Firebase first: Analytics.init brings the core app up, and Push
        // diagnostics read better once an app instance id exists. Time-boxed
        // like its neighbours, because this is a platform channel and the one
        // rule on this path is that no SDK gets to wedge the launch.
        try {
          await Analytics.init().timeout(const Duration(seconds: 10));
        } catch (e, st) {
          debugPrint('[fructa] Analytics.init failed: $e\n$st');
        }
        // Store billing. Time-boxed like its neighbours; if it hangs, the Pro
        // providers keep the cached entitlement and the paywall shows its
        // retry state instead of waiting forever.
        try {
          await ProService.init().timeout(const Duration(seconds: 10));
        } catch (e, st) {
          debugPrint('[fructa] ProService.init failed: $e\n$st');
        }
        try {
          await Push.init().timeout(const Duration(seconds: 10));
        } catch (e, st) {
          debugPrint('[fructa] Push.init failed: $e\n$st');
        }
        try {
          await LocalNotify.init().timeout(const Duration(seconds: 10));
        } catch (e, st) {
          debugPrint('[fructa] LocalNotify.init failed: $e\n$st');
        }

        // Reconcile hits the network. Fire and forget on cold start, as before:
        // blocking first paint on it would trade one bug for a worse one.
        unawaitedReconcile(settings);
      }());
    },
    (error, stack) {
      // Uncaught during boot. Printed, not swallowed, so a release-only failure
      // is diagnosable from `adb logcat | grep fructa` instead of a dead splash.
      debugPrint('[fructa] Uncaught zone error: $error\n$stack');
    },
  );
}

/// Bring OneSignal's tags into line with what this device believes it follows.
///
/// This replaces the old `Push.sync(subs)` call, which only ever ADDED tags and
/// only ever ran once at cold start. That left two holes:
///
///   - a follow whose tag write never reached OneSignal stayed broken forever,
///     because the next launch re-queued the same write into the same hole and
///     nothing ever checked whether it had landed;
///   - an unfollow performed offline never reached OneSignal at all, so the user
///     kept getting alerts for a fund they had dropped.
///
/// Reconcile reads the tags OneSignal actually holds, and writes only the
/// difference. Running it on resume as well as launch means a device self-heals
/// within one app open rather than never.
void unawaitedReconcile(Box settings) {
  final funds =
      ((settings.get('subs', defaultValue: <String>[]) as List).cast<String>())
          .toSet();
  final stocks =
      ((settings.get('stockSubs', defaultValue: <String>[]) as List)
              .cast<String>())
          .toSet();

  // The mute set is derived by SettingsPrefs.muteTagsFrom so main() never
  // hand-rolls the tag key names. main() runs before the ProviderScope exists,
  // so it cannot read settingsControllerProvider and has to go to the box
  // directly, but there is still exactly one definition of what a mute tag is.
  Push.reconcile(
    funds: funds,
    stocks: stocks,
    digest: settings.get('pref_weeklyDigest', defaultValue: true) as bool,
    mutes: SettingsPrefs.muteTagsFrom(settings),
  );
}

class FructaApp extends ConsumerStatefulWidget {
  const FructaApp({super.key});

  @override
  ConsumerState<FructaApp> createState() => _FructaAppState();
}

class _FructaAppState extends ConsumerState<FructaApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Resume is the one moment we know the user is present, the process is
    // alive, and the network is probably up. It is the cheapest place to notice
    // that a tag never landed and fix it. It also catches the case that matters
    // most: the user went to system settings, turned notifications ON, and came
    // back. Without this the app would not know until the next cold start.
    if (state == AppLifecycleState.resumed) {
      unawaitedReconcile(Hive.box('settings'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(themeControllerProvider);
    return MaterialApp(
      title: 'Fructa',
      debugShowCheckedModeBanner: false,
      navigatorKey: rootNavigatorKey, // notification taps push onto this
      // Emits screen_view for any route pushed with a RouteSettings name.
      // Unnamed MaterialPageRoute pushes produce nothing, which is why the
      // screens that matter also log explicitly (see Analytics.viewFund).
      navigatorObservers: [Analytics.observer],
      themeMode: t.mode, // System / Light / Dark from Settings
      theme: buildfructaTheme(brightness: Brightness.light, accent: t.accent),
      darkTheme: buildfructaTheme(
        brightness: Brightness.dark,
        accent: t.accent,
      ),
      // Global font-size setting: clamp the OS scale to the user's choice so
      // layouts stay predictable regardless of device accessibility settings.
      builder: (context, child) => MediaQuery.withClampedTextScaling(
        minScaleFactor: t.textScale,
        maxScaleFactor: t.textScale,
        child: child ?? const SizedBox.shrink(),
      ),
      // LockGate (biometric) wraps everything; AppRoot runs onboarding on
      // first launch, then the 3-tab scaffold.
      home: const LockGate(child: AppRoot()),
    );
  }
}
