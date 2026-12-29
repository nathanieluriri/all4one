import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';

import '../data/lang.dart';
import '../data/settings.dart';
import '../motion/stage.dart' show Calm;
import '../motion/style.dart' show Motion;
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'about_screen.dart' show appVersion;
import 'app.dart';
import 'nook.dart';
import 'splash.dart';
import 'welcome_pages.dart';
import 'widgets.dart';

/// Whether the first pages have to be shown. Who has books on the first start of this version knows the app and gets
/// [NewsCard] instead. A new reader gets the language of the device, which the first page only asks to confirm.
bool welcomeDue(Settings s, {required bool books}) {
  if (s.raw('welcomed') == null) {
    s.note('welcomed', books);
    if (!books && s.raw('lang') == null) s.note('lang', Lang.device);
  }
  return s.raw('welcomed') == false;
}

/// Lies over the library until the welcome is over. [again] is for who wants to see it once more: nothing is written
/// down then but what is chosen.
class WelcomeRoute extends PageRouteBuilder<void> {
  WelcomeRoute({bool again = false})
      : super(
          transitionDuration: const Duration(milliseconds: 260),
          reverseTransitionDuration: const Duration(milliseconds: 320),
          pageBuilder: (_, _, _) => Welcome(again: again),
          transitionsBuilder: (context, way, _, child) {
            final k = CurvedAnimation(parent: way, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
            return FadeTransition(opacity: k, child: SlideTransition(position: Tween(begin: const Offset(0, .06), end: Offset.zero).animate(k), child: child));
          },
        );
}

class Welcome extends StatefulWidget {
  const Welcome({super.key, this.again = false});
  final bool again;
  @override
  State<Welcome> createState() => _WelcomeState();
}

class _WelcomeState extends State<Welcome> {
  static const _last = 3;
  late int _page = widget.again ? 0 : (app.settings.raw('welcomePage') as int? ?? 0).clamp(0, _last);
  late final _pages = PageController(initialPage: _page);
  bool _over = false;

  final _keys = FocusNode(debugLabel: 'welcome', skipTraversal: true);

  /// The pages of the app below take the keyboard as they are built, and none of their buttons can be seen.
  void _hold() {
    final now = FocusManager.instance.primaryFocus;
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
    final here = FocusScope.of(context);
    if (now != here && !(now?.ancestors.contains(here) ?? false)) _keys.requestFocus();
  }

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_hold);
    WidgetsBinding.instance.addPostFrameCallback((_) => _hold());
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_hold);
    _keys.dispose();
    _pages.dispose();
    super.dispose();
  }

  void _go(int to) {
    if (to < 0 || to > _last) return to < 0 ? _leave() : _end();
    if (!widget.again) app.settings.note('welcomePage', to);
    setState(() => _page = to);
    final look = Motion.read(context);
    if (!look.on || look.reduced || MediaQuery.disableAnimationsOf(context)) return _pages.jumpToPage(to);
    unawaited(_pages.animateToPage(to, duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic));
  }

  /// Back on the first page.
  void _leave() => widget.again ? Navigator.pop(context) : unawaited(SystemNavigator.pop());

  void _end() {
    if (_over || !mounted) return;
    _over = true;
    _seal();
    Navigator.pop(context);
  }

  /// It won't come again by itself.
  void _seal() {
    if (widget.again) return;
    app.settings
      ..note('welcomed', true)
      ..note('newsSeen', appVersion)
      ..note('welcomePage', null);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, size = MediaQuery.sizeOf(context), last = _page == _last;
    final side = max(20.0, (size.width - 1080) / 2), wide = size.width >= 600;
    // Upright, the buttons stand under the column of the page.
    final foot = wide && size.height > size.width ? (size.width - 560) / 2 : side;
    return PopScope(
      canPop: widget.again && _page == 0,
      onPopInvokedWithResult: (did, _) => did ? null : _go(_page - 1),
      child: CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => _page > 0 || widget.again ? _go(_page - 1) : null},
        child: Focus(focusNode: _keys, child: Material(
          color: c.canvas,
          child: SafeArea(
            child: FocusTraversalGroup(
              policy: OrderedTraversalPolicy(),
              child: Column(children: [
                SizedBox(
                  height: size.height < 480 ? 48 : 60,
                  child: Padding(
                    padding: EdgeInsets.only(left: side, right: side - 12),
                    child: Row(children: [
                      const Nook(home: 2),
                      const SizedBox(width: 16),
                      Expanded(child: Rise(child: _Steps(_page, _last + 1))),
                      const SizedBox(width: 4),
                      FocusTraversalOrder(order: const NumericFocusOrder(3), child: Rise(child: A4Button(t('welcome.skip'), _end, look: Look.text, say: t('welcome.skipSay')))),
                    ]),
                  ),
                ),
                Expanded(
                  child: FocusTraversalOrder(
                    order: const NumericFocusOrder(1),
                    child: PageView(
                      controller: _pages,
                      // The pages have bubbles and dials that are dragged themselves.
                      physics: const NeverScrollableScrollPhysics(),
                      children: [LanguageStep(side), BuddyStep(side), LivelyStep(side), BooksStep(side, onSeal: _seal, onEnd: _end)],
                    ),
                  ),
                ),
                FocusTraversalOrder(
                  order: const NumericFocusOrder(2),
                  child: Rise(
                    wait: .2,
                    // The pages are loud enough.
                    child: Calm(child: Padding(
                      padding: EdgeInsets.fromLTRB(foot - 8, 8, foot, size.height < 480 ? 10 : 18),
                      child: Row(children: [
                        if (_page > 0 || widget.again) ...[IconBtn(A4Icons.arrowLeft, t('welcome.back'), () => _go(_page - 1)), const SizedBox(width: 8)] else const SizedBox(width: 8),
                        if (wide) const Spacer(),
                        _wide(wide, last ? A4Button(t('welcome.later'), () => _go(_page + 1), look: Look.tonal, expand: true) : A4Button(t('welcome.next'), () => _go(_page + 1), expand: true)),
                      ]),
                    )),
                  ),
                ),
              ]),
            ),
          ),
        )),
      ),
    );
  }

  Widget _wide(bool wide, Widget button) => wide ? ConstrainedBox(constraints: const BoxConstraints(minWidth: 240, maxWidth: 320), child: SizedBox(width: 260, child: button)) : Expanded(child: button);
}

/// Where we are: the dash of this page is long.
class _Steps extends StatelessWidget {
  const _Steps(this.now, this.all);
  final int now, all;
  @override
  Widget build(BuildContext context) => Semantics(
        label: t('welcome.step', {'page': now + 1, 'pages': all}),
        liveRegion: true,
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < all; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              width: i == now ? 26 : 8,
              height: 8,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(color: i <= now ? context.c.accent : context.c.surface3, borderRadius: BorderRadius.circular(4)),
            ),
        ]),
      );
}
