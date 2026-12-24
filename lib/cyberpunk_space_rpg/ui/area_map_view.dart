import 'package:flutter/material.dart';

import '../creatures/regions.dart';
import '../game/area_map.dart';
import '../game/game_state.dart';
import 'dialog_chrome.dart';

/// Menu map: current-area silhouette, Kaela, and main-objective pins.
class AreaMapView extends StatefulWidget {
  const AreaMapView({super.key});

  @override
  State<AreaMapView> createState() => _AreaMapViewState();
}

class _AreaMapViewState extends State<AreaMapView> {
  late final String _mapId = AreaObjectives.currentMapId();
  late final Future<AreaMapLayout> _layout = AreaMapLayout.load(_mapId);

  @override
  Widget build(BuildContext context) {
    final region = GameState.regionIds[GameState.levelForMap(_mapId)] ??
        Regions.current;
    return AnimatedBuilder(
      animation: Listenable.merge([
        GameState.objective,
        GameState.portalUnlocked,
        GameState.fragmentsCollected,
      ]),
      builder: (_, __) {
        final markers = AreaObjectives.forMap(_mapId);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'AREA MAP  ·  ${Regions.nameOf(region).toUpperCase()}',
              style: const TextStyle(
                color: DialogChrome.cyan,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              GameState.objective.value.isEmpty
                  ? 'You are the cyan mark. Gold pins are the mission in this area.'
                  : GameState.objective.value,
              style: const TextStyle(
                color: DialogChrome.bodyDim,
                fontSize: 11,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: FutureBuilder<AreaMapLayout>(
                future: _layout,
                builder: (context, snap) {
                  final layout = snap.data;
                  if (layout == null) {
                    return DialogChrome.hudTrackerShell(
                      accent: DialogChrome.cyan,
                      child: Center(
                        child: Text(
                          snap.hasError ? 'MAP UNAVAILABLE' : 'LOADING MAP',
                          style: const TextStyle(
                            color: DialogChrome.bodyDim,
                            fontSize: 11,
                            letterSpacing: 1.6,
                          ),
                        ),
                      ),
                    );
                  }
                  final you = AreaObjectives.playerWorld(
                    spawnX: layout.spawnX,
                    spawnY: layout.spawnY,
                  );
                  return DialogChrome.hudTrackerShell(
                    accent: DialogChrome.cyan,
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                    child: Column(
                      children: [
                        Expanded(
                          child: CustomPaint(
                            key: const ValueKey('menu-area-map'),
                            painter: _AreaMapPainter(
                              layout: layout,
                              markers: markers,
                              playerX: you.x,
                              playerY: you.y,
                            ),
                            child: const SizedBox.expand(),
                          ),
                        ),
                        const SizedBox(height: 6),
                        const _MapLegend(),
                        const SizedBox(height: 4),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 2,
                            children: [
                              for (final m in markers)
                                Text(
                                  m.done ? '${m.label} ✓' : m.label,
                                  key: ValueKey('menu-map-pin-${m.id}'),
                                  style: TextStyle(
                                    color: m.done
                                        ? DialogChrome.mute
                                        : DialogChrome.body,
                                    fontSize: 9,
                                    letterSpacing: 0.8,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _MapLegend extends StatelessWidget {
  const _MapLegend();

  @override
  Widget build(BuildContext context) {
    Widget item(Color color, String label, {Key? key}) => Row(
          key: key,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 7, height: 7, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(
                color: DialogChrome.bodyDim,
                fontSize: 9,
                letterSpacing: 1,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        );
    return Row(
      children: [
        item(DialogChrome.cyan, 'YOU', key: const ValueKey('menu-map-you')),
        const SizedBox(width: 12),
        item(const Color(0xFFFFE08A), 'OBJECTIVE'),
        const SizedBox(width: 12),
        item(DialogChrome.mute, 'DONE'),
      ],
    );
  }
}

class _AreaMapPainter extends CustomPainter {
  final AreaMapLayout layout;
  final List<AreaMapMarker> markers;
  final double playerX;
  final double playerY;

  _AreaMapPainter({
    required this.layout,
    required this.markers,
    required this.playerX,
    required this.playerY,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (layout.cols <= 0 || layout.rows <= 0 || size.isEmpty) return;
    final sx = size.width / layout.cols;
    final sy = size.height / layout.rows;
    final cell = sx < sy ? sx : sy;
    final mapW = cell * layout.cols;
    final mapH = cell * layout.rows;
    final ox = (size.width - mapW) / 2;
    final oy = (size.height - mapH) / 2;

    final walk = Paint()..color = const Color(0xFF16352C);
    final wall = Paint()..color = const Color(0xFF071018);
    final rim = Paint()
      ..color = DialogChrome.cyan.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    canvas.drawRect(Rect.fromLTWH(ox, oy, mapW, mapH), wall);
    for (var ty = 0; ty < layout.rows; ty++) {
      for (var tx = 0; tx < layout.cols; tx++) {
        final r = Rect.fromLTWH(ox + tx * cell, oy + ty * cell, cell + 0.4, cell + 0.4);
        canvas.drawRect(r, layout.isBlocked(tx, ty) ? wall : walk);
      }
    }
    canvas.drawRect(Rect.fromLTWH(ox, oy, mapW, mapH), rim);

    Offset toScreen(double x, double y) => Offset(
          ox + (x / layout.worldWidth) * mapW,
          oy + (y / layout.worldHeight) * mapH,
        );

    final placed = <Rect>[];
    for (final m in markers) {
      final p = toScreen(m.x, m.y);
      final fill = Paint()
        ..color = m.done ? DialogChrome.mute : const Color(0xFFFFE08A);
      canvas.drawRect(Rect.fromCenter(center: p, width: 6, height: 6), fill);
      final tp = TextPainter(
        text: TextSpan(
          text: m.label,
          style: TextStyle(
            color: m.done ? DialogChrome.mute : const Color(0xFFFFE08A),
            fontSize: 9,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.4,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final candidates = <Offset>[
        Offset(p.dx + 6, p.dy - tp.height - 1),
        Offset(p.dx - tp.width - 6, p.dy - tp.height - 1),
        Offset(p.dx + 6, p.dy + 3),
        Offset(p.dx - tp.width - 6, p.dy + 3),
        Offset(p.dx - tp.width / 2, p.dy - tp.height - 8),
        Offset(p.dx - tp.width / 2, p.dy + 8),
      ];
      Offset chosen = candidates.first;
      for (final c in candidates) {
        var lx = c.dx.clamp(ox, ox + mapW - tp.width);
        var ly = c.dy.clamp(oy, oy + mapH - tp.height);
        final box = Rect.fromLTWH(lx, ly, tp.width, tp.height).inflate(1);
        if (placed.every((r) => !r.overlaps(box))) {
          chosen = Offset(lx, ly);
          placed.add(box);
          break;
        }
        chosen = Offset(lx, ly);
      }
      if (!placed.any((r) => r.contains(chosen))) {
        placed.add(Rect.fromLTWH(chosen.dx, chosen.dy, tp.width, tp.height));
      }
      tp.paint(canvas, chosen);
    }

    final you = toScreen(playerX, playerY);
    final youPaint = Paint()..color = DialogChrome.cyan;
    canvas.drawRect(Rect.fromCenter(center: you, width: 7, height: 7), youPaint);
    canvas.drawRect(
      Rect.fromCenter(center: you, width: 11, height: 11),
      Paint()
        ..color = DialogChrome.cyan
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    final youLabel = TextPainter(
      text: const TextSpan(
        text: 'YOU',
        style: TextStyle(
          color: DialogChrome.cyan,
          fontSize: 8,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    youLabel.paint(canvas, Offset(you.dx + 7, you.dy + 4));
  }

  @override
  bool shouldRepaint(covariant _AreaMapPainter old) =>
      old.layout != layout ||
      old.playerX != playerX ||
      old.playerY != playerY ||
      old.markers != markers;
}
