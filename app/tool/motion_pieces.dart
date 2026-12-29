import 'dart:math';

import 'package:all4one/motion/kit.dart';

/// Every drawing piece alone, for tool/motion_sheet.sh fx or fx.burst.
final pieces = <String, void Function(Fx f, Offset at)>{
  'puff': (f, at) => f.puff(at, size: 16),
  'burst': (f, at) => f.burst(at, r: 80, spikes: 17, life: .48),
  'shards': (f, at) => f.shards(at, n: 9, size: 9, arc: tau, speed: 220),
  'ring': (f, at) => f.ring(at),
  'splash': (f, at) => f.splash(at, w: 80, h: 60),
  'slash': (f, at) => f.slash(at),
  'lines': (f, at) => f.lines(at),
  'ticks': (f, at) => f.ticks(at, len: 14, n: 4),
  'donut': (f, at) => f.donut(at, r: 30),
  'wob': (f, at) => f
    ..wob(at + const Offset(20, 0))
    ..wob(at - const Offset(20, 0), dir: -1),
  'kira': (f, at) => f.kira(at, r: 20),
  'drops': (f, at) => f.drops(at),
  'yutaponCubes': (f, at) => f.yutaponCubes(at),
  'pebble': (f, at) => f.pebble(at, size: 14),
  'smokePlume': (f, at) => f.smokePlume(at + const Offset(-40, 50), startR: 30),
  'impactRays': (f, at) => f.impactRays(at, innerR: 40, outerR: 120),
  'kutsunaBolt': (f, at) => f.kutsunaBolt(at - const Offset(90, 50), at + const Offset(90, 40)),
  'animeBolt': (f, at) => f
    ..animeBolt(at - const Offset(60, 60), at + const Offset(-10, 50))
    ..animeBolt(at - const Offset(-10, 60), at + const Offset(60, 50), hot: true),
  'focusLines': (f, at) => f.focusLines(at, rx: 60, ry: 40, outer: 200),
  'suctionLines': (f, at) => f.suctionLines(at, rx: 60, ry: 26),
  'windRibbon': (f, at) => f.windRibbon(at),
  'windSpear': (f, at) => f.windSpear(at - const Offset(50, 0)),
  'smearTrail': (f, at) => f.smearTrail(at - const Offset(20, 0), const Size(120, 90)),
  'dryBrushFangs': (f, at) => f.dryBrushFangs(at, h: 120),
  'splashCrown': (f, at) => f.splashCrown(at + const Offset(0, 40)),
  'liquidBurst': (f, at) => f.liquidBurst(at, halfW: 50, topH: 20),
  'afterimageRoll': (f, at) => f.afterimageRoll(at + const Offset(0, 50), '04', '05', T.display),
  'impactFlash': (f, at) => f.impactFlash(at),
  'afterimageDash': (f, at) => f.afterimageDash(at.dx - 70, at.dx + 70, at.dy),
  'capeVortex': (f, at) => f
    ..capeVortex(at + const Offset(20, -20))
    ..capeVortex(at - const Offset(20, 20), dir: -1),
  'brakeDust': (f, at) => f.brakeDust(at + const Offset(30, 0)),
  'ignitionFlare': (f, at) => f.ignitionFlare(at),
  'beamJet': (f, at) => f.beamJet(at + const Offset(0, 70), height: 110),
  'smokeRingWisp': (f, at) => f.smokeRingWisp(at + const Offset(0, 40)),
  'groundSlamSmoke': (f, at) => f.groundSlamSmoke(at + const Offset(0, 50), halfW: 70, height: 70),
  'zipTail': (f, at) => f.zipTail(at + const Offset(0, 30), height: 130),
  'dialogZipDismiss': (f, at) => f.dialogZipDismiss(at + const Offset(0, 20), bladeH: 60, tailH: 70),
  'slashWrap': (f, at) => f.slashWrap(at, const Size(150, 90)),
  'inkBurst': (f, at) => f.inkBurst(at, r: 90),
  'inkBurst twice': (f, at) => f.inkBurst(at, r: 90, twice: true),
  'auraSwirl': (f, at) => f.auraSwirl(at, halfW: 70),
  'seamSlash': (f, at) => f.seamSlash(at, w: 150, life: .3),
  'zSlash': (f, at) => f.zSlash(at, w: 150),
  'starNova': (f, at) => f.starNova(at),
  'itanoContrail': (f, at) => f.itanoContrail((u) => at + Offset(-100 + 160 * u, 60 * sin(u * 5) - 20 * u), flames: true, body: 20),
  'scrollUnfurl': (f, at) => f.scrollUnfurl(at - const Offset(0, 60), w: 120, h: 100),
  'scrollRollShut': (f, at) => f.scrollRollShut(at - const Offset(0, 60), w: 120, h: 100),
  'mechaExhaust': (f, at) => f.mechaExhaust(at, halfW: 50),
  'dialBackfire': (f, at) => f.dialBackfire(at, rx: 40),
  'sfx': (f, at) => f
    ..sfx('don', at - const Offset(50, 50))
    ..sfx('pon', at + const Offset(50, -50), look: WordLook.hollow)
    ..sfx('zuza', at + const Offset(-50, 40), look: WordLook.dotted)
    ..sfx('kachi', at + const Offset(50, 40), look: WordLook.plain),
};

final pieceControls = [
  for (final e in pieces.entries)
    Control(Style.manga, e.key, skins: [Skin<int>((_) => _Piece(e.value))], film: Film((_) => 0, acts: tap(.02, hold: .02), shots: const [.08, .12, .18, .26, .36, .5, .7], size: const Size(230, 210))),
];

class _Piece extends StatefulWidget {
  const _Piece(this.run);
  final void Function(Fx f, Offset at) run;
  @override
  State<_Piece> createState() => _PieceState();
}

class _PieceState extends State<_Piece> with FxControl {
  @override
  FxRole get role => FxRole.read;
  @override
  Widget build(BuildContext context) => GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => widget.run(front, Offset.zero), child: const SizedBox(width: 1, height: 1));
}
