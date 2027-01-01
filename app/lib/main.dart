import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:ui' show IsolateNameServer, PointerDeviceKind;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:window_manager/window_manager.dart';

import 'data/lang.dart';
import 'data/settings.dart';
import 'demo/demo.dart';
import 'demo/frames.dart';
import 'demo/wait.dart';
import 'motion/stage.dart';
import 'motion/style.dart';
import 'platform/files.dart';
import 'platform/one_window.dart';
import 'platform/start.dart';
import 'platform/work.dart';
import 'theme/tokens.dart';
import 'ui/app.dart';
import 'ui/flutter_texts.dart';
import 'ui/lock_screen.dart';
import 'ui/mates_screen.dart' show meetMates;
import 'ui/open.dart';
import 'ui/shell.dart';
import 'ui/splash.dart';
import 'ui/sync_screen.dart';
import 'ui/welcome.dart';
import 'ui/widgets.dart' show NoteLayer;

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  _forget();
  MediaKit.ensureInitialized();
  final set = args.where((a) => a.startsWith('--data=')).firstOrNull;
  final dir = set?.substring(7) ?? p.join((await getApplicationSupportDirectory()).path, demo ? 'demo' : 'main');
  final desktop = Platform.isLinux || Platform.isWindows, opened = Start.opened();
  final given = [...args.where((a) => !a.startsWith('-'))];
  if (desktop && !demo && await handedOver(dir, given, _fromOutside)) exit(0);
  final wait = demo && (Platform.environment['A4_GO'] ?? '').startsWith('wait') ? DemoWait.of(Platform.environment['A4_GO']!) : null;
  app = App.open(dir, narrator: wait?.narrator);
  demoWait = wait;
  if (demo) {
    await seedDemo(app);
    dressDemo(app);
  }
  final due = welcomeDue(app.settings, books: app.lib.everything.isNotEmpty);
  await Lang.use(app.settings.lang);
  if (desktop) await _window();
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  final (:window, :called) = await opened;
  final dusk = await Start.dusk();
  final (opening, hold) = demo ? demoOpening() : (openingOf(app.settings, plain: desktop ? given.isEmpty : window > 0, still: _still()), const <double>[]);
  final welcome = demo ? demoWelcome() : due && given.isEmpty && !called && !args.contains('--no-welcome');
  runApp(All4one(opening: opening, welcome: welcome, window: window, dusk: dusk, hold: hold));
  if (desktop) unawaited(_show());
  if (demo) measureFrames();
  unawaited(app.mediaKeys.start());
  Work.listen();
  app.onReady = meetMates;
  unawaited(app.tidy());
  Files.incoming.listen((f) {
    arrival.end();
    importPaths(f, move: true, open: true);
  });
  final first = [...given, ...await Files.listen()];
  await app.live.listen(_open);
  if (first.isNotEmpty && !demo) unawaited(importPaths(first, move: Files.copies, open: true));
  if (demo) {
    Timer(const Duration(milliseconds: 500), () async {
      if (first.isNotEmpty) await importPaths(first);
      await goDemo();
    });
  }
}

/// A debug build of media_kit keeps the address of a buffer in a file named after its process, for hot restarts. A later
/// process with the same number would write to that address and crash, so the first start in a process removes the file.
void _forget() {
  if (!kDebugMode || !Platform.isLinux && !Platform.isWindows) return;
  // This name outlives a hot restart, but not the process.
  if (!IsolateNameServer.registerPortWithName(RawReceivePort().sendPort, 'started')) return;
  try {
    final f = File(p.join(Directory.systemTemp.path, 'com.alexmercerind.media_kit.NativeReferenceHolder.$pid'));
    if (f.existsSync()) f.deleteSync();
  } on FileSystemException catch (e) {
    debugPrint('media_kit: $e');
  }
}

bool _still() {
  final s = app.settings, device = WidgetsBinding.instance.platformDispatcher.accessibilityFeatures;
  return !s.motion || s.motionReduce && device.disableAnimations || device.accessibleNavigation;
}

/// Opens the book of a notification that was tapped.
Future<void> _open(String id) async {
  final i = app.lib[id];
  if (i == null) return;
  await WidgetsBinding.instance.endOfFrame;
  arrival.end();
  app.navigator.currentState?.popUntil((r) => r.isFirst);
  final context = app.navigator.currentContext;
  if (context != null && context.mounted) await openBook(context, i);
}

Future<void> _fromOutside(List<String> files) async {
  if (await windowManager.isMinimized()) await windowManager.restore();
  await windowManager.show();
  await windowManager.focus();
  if (files.isEmpty) return;
  arrival.end();
  await importPaths(files, open: true);
}

Future<void> _window() async {
  await windowManager.ensureInitialized();
  final s = app.settings;
  final fixed = demo ? (Platform.environment['A4_SIZE'] ?? '').split('x').map(double.tryParse).toList() : null;
  var w = fixed?.elementAtOrNull(0) ?? (s.raw('windowW') as num?)?.toDouble() ?? 1180, h = fixed?.elementAtOrNull(1) ?? (s.raw('windowH') as num?)?.toDouble() ?? 780;
  final screen = WidgetsBinding.instance.platformDispatcher.displays.firstOrNull;
  if (screen != null && !demo) {
    // Leaves room for the taskbar and the title bar.
    w = min(w, screen.size.width / screen.devicePixelRatio - 40);
    h = min(h, screen.size.height / screen.devicePixelRatio - 110);
  }
  final max = s.raw('windowMax') == true;
  await windowManager.waitUntilReadyToShow(WindowOptions(size: Size(w, h), minimumSize: const Size(360, 560), center: true, title: 'one4all'));
  if (max && Platform.isLinux) await windowManager.maximize();
  await Start.window(w, h, max: max);
  await windowManager.setPreventClose(true);
  windowManager.addListener(_Window());
}

/// The runner shows the window with the first frame in it. Shown any earlier it is empty, or holds a frame of another size.
Future<void> _show() async {
  await WidgetsBinding.instance.waitUntilFirstFrameRasterized;
  await windowManager.show();
  await windowManager.focus();
}

class _Window with WindowListener {
  @override
  Future<void> onWindowClose() async {
    await app.close();
    await windowManager.destroy();
  }

  @override
  Future<void> onWindowResized() async {
    final s = await windowManager.getSize();
    if (await windowManager.isFullScreen()) return;
    app.settings
      ..set('windowW', s.width)
      ..set('windowH', s.height);
  }

  @override
  void onWindowMaximize() => app.settings.set('windowMax', true);
  @override
  void onWindowUnmaximize() => app.settings.set('windowMax', false);
}

class All4one extends StatefulWidget {
  const All4one({super.key, this.opening = Opening.none, this.welcome = false, this.window = 0, this.dusk = false, this.hold = const []});
  final Opening opening;
  final bool dusk;

  /// Whether the first pages lie over the library.
  final bool welcome;

  /// For the film, see [Splash].
  final int window;
  final List<double> hold;
  @override
  State<All4one> createState() => _All4oneState();
}

class _All4oneState extends State<All4one> with WidgetsBindingObserver {
  late bool _locked = app.settings.pinHash != null, _opening = widget.opening != Opening.none;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.opening.film) arrival.begin();
    app.settings.addListener(_dress);
    _dress();
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
    _again = Timer.periodic(const Duration(minutes: 5), (_) => _sync());
  }

  Timer? _again;

  ThemePick? _worn;
  void _dress() {
    if (app.settings.lang != Lang.code) unawaited(Lang.use(app.settings.lang));
    if (_worn == app.settings.theme) return;
    _worn = app.settings.theme;
    unawaited(Start.theme(_worn!.name));
  }

  Future<void> _sync() async {
    await app.sync.run();
    // Nobody wants a question in the middle of a page.
    final nav = app.navigator.currentState;
    if (mounted && !_locked && nav != null && !nav.canPop() && app.sync.ahead.isNotEmpty) await askSync(app.rootContext);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      app.player.savePlace(quiet: true);
      unawaited(app.live.nudge());
      unawaited(app.sync.run());
      if (Platform.isAndroid) app.mates.sleep(true);
      if (Platform.isAndroid && app.settings.pinHash != null) setState(() => _locked = true);
    } else if (state == AppLifecycleState.resumed) {
      Work.resumed();
      app.conversions.wake(back: true);
      app.mates.sleep(false);
      app.packs.nudge();
      app.matcher.nudge();
      _sync();
    }
  }

  void _unlock() {
    setState(() => _locked = false);
    // Nothing below could take the keyboard while it was locked.
    WidgetsBinding.instance.addPostFrameCallback((_) => holdKeys?.call());
  }

  @override
  void didHaveMemoryPressure() => unawaited(app.relax());

  static Route<void> _shell() => MaterialPageRoute<void>(builder: (_) => const Shell());

  static final _themes = <A4Colors, ThemeData>{};
  static ThemeData _theme(A4Colors c) {
    final base = c.dark ? Brightness.dark : Brightness.light;
    return ThemeData(
    brightness: base,
    colorScheme: ColorScheme.fromSeed(seedColor: c.accent, brightness: base, surface: c.surface, primary: c.accent, onPrimary: c.onAccent),
    scaffoldBackgroundColor: c.canvas,
    fontFamily: 'Reddit Sans',
    fontFamilyFallback: T.letters,
    textSelectionTheme: TextSelectionThemeData(cursorColor: c.accent, selectionColor: c.accent.withValues(alpha: .35), selectionHandleColor: c.accent),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: c.surface3, borderRadius: BorderRadius.circular(6)),
      textStyle: T.bodyS.copyWith(color: c.text),
    ),
  );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app.settings,
    builder: (context, _) {
      final pick = app.settings.theme;
      final bright = WidgetsBinding.instance.platformDispatcher.platformBrightness;
      final c = switch (pick) {
        ThemePick.light => A4Colors.day,
        ThemePick.black => A4Colors.black,
        ThemePick.system => bright == Brightness.light ? A4Colors.day : A4Colors.night,
        _ => A4Colors.night,
      };
      return A4Theme(
        colors: c,
        child: MaterialApp(
          title: 'one4all',
          locale: Locale(Lang.code),
          supportedLocales: [for (final c in Lang.names.keys) Locale(c)],
          localizationsDelegates: flutterTexts,
          navigatorKey: app.navigator,
          debugShowCheckedModeBanner: false,
          scrollBehavior: const _Scroll(),
          theme: _themes[c] ??= _theme(c),
          builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
            value: (c.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
              statusBarColor: const Color(0x00000000),
              systemNavigationBarColor: const Color(0x00000000),
              systemNavigationBarContrastEnforced: false,
            ),
            child: MediaQuery(
              data: demo ? MediaQuery.of(context).copyWith(padding: EdgeInsets.only(top: demoTop()), textScaler: TextScaler.linear(demoText())) : MediaQuery.of(context),
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.6,
                child: MotionScope(
                  settings: app.settings,
                  child: FxOverlay(
                    child: Stack(
                      children: [
                        // Behind the lock no key reaches the app.
                        ExcludeFocus(excluding: _locked, child: Curtain(child: NoteLayer(child: child!))),
                        if (_locked) BlockSemantics(child: Curtain(child: LockScreen(onOpen: _unlock))),
                        if (_opening) Splash(widget.opening, window: widget.window, dusk: widget.dusk, hold: widget.hold, held: demo ? demoShot : null, settings: app.settings, onEnd: () => setState(() => _opening = false)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          home: widget.welcome ? null : const Shell(),
          onGenerateRoute: widget.welcome ? (_) => _shell() : null,
          onGenerateInitialRoutes: widget.welcome ? (_) => [_shell(), WelcomeRoute()] : null,
        ),
      );
    },
  );

  @override
  void dispose() {
    _again?.cancel();
    app.settings.removeListener(_dress);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

class _Scroll extends MaterialScrollBehavior {
  const _Scroll();

  // The mouse of a test machine stands in for a finger.
  @override
  Set<PointerDeviceKind> get dragDevices => demo ? PointerDeviceKind.values.toSet() : super.dragDevices;
}
