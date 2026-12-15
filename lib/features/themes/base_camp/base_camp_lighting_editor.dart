import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'base_camp_lighting_configuration.dart';
import 'base_camp_map_configuration.dart';
import 'widgets/base_camp_map.dart';
import 'widgets/base_camp_operation_panel.dart';

class BaseCampLightingEditor extends ChangeNotifier {
  BaseCampLightingEditor(this.defaults, this.value);

  final BaseCampLightingConfiguration defaults;
  BaseCampLightingConfiguration value;
  BaseCampLightingPreview preview = BaseCampLightingPreview.auto;
  final _undo = <BaseCampLightingConfiguration>[];
  final _redo = <BaseCampLightingConfiguration>[];
  final _canvasKey = GlobalKey();
  String? id;
  int regionIndex = 0, vertex = 0;
  bool pickingSample = false, addingVertex = false;
  int _nextId = 0;
  bool _framePending = false, _disposed = false;

  BaseCampLightArea? get selected =>
      value.areas.where((area) => area.id == id).firstOrNull ??
      value.areas.firstOrNull;
  BaseCampLightRegion? get region {
    final regions = selected?.regions;
    if (regions == null) return null;
    return regions[regionIndex.clamp(0, regions.length - 1)];
  }

  void select(BaseCampLightArea area, [int index = 0]) {
    id = area.id;
    regionIndex = index;
    vertex = 0;
    pickingSample = addingVertex = false;
    notifyListeners();
  }

  void checkpoint() {
    _undo.add(value);
    if (_undo.length > 80) _undo.removeAt(0);
    _redo.clear();
  }

  void replace(BaseCampLightArea area, {bool record = true}) {
    if (record) checkpoint();
    value = BaseCampLightingConfiguration(
      value.areas.map((old) => old.id == area.id ? area : old),
    );
    _refresh();
  }

  void _refresh() {
    if (_framePending) return;
    _framePending = true;
    SchedulerBinding.instance.scheduleFrameCallback((_) {
      _framePending = false;
      if (!_disposed) notifyListeners();
    });
  }

  void jump(BaseCampLightingConfiguration configuration) {
    checkpoint();
    value = configuration;
    regionIndex = vertex = 0;
    notifyListeners();
  }

  void _history(
    List<BaseCampLightingConfiguration> from,
    List<BaseCampLightingConfiguration> to,
  ) {
    to.add(value);
    value = from.removeLast();
    regionIndex = vertex = 0;
    notifyListeners();
  }

  void add({bool duplicate = false}) {
    if (value.areas.length >= 96) return;
    String newId;
    do {
      newId = 'custom-${++_nextId}';
    } while (value.areas.any((a) => a.id == newId));
    final existing = selected;
    final area = duplicate && existing != null
        ? existing.copyWith(
            id: newId,
            name: '${existing.name} copy'.substring(
              0,
              math.min(80, existing.name.length + 5),
            ),
          )
        : BaseCampLightArea(
            id: newId,
            name: 'New light',
            target: 'terrain',
            mode: BaseCampLightMode.correction,
            brightness: -35,
            saturation: 65,
            regions: [
              BaseCampLightRegion(BaseCampLightShape.ellipse, [
                const Offset(.475, .475),
                const Offset(.525, .525),
              ]),
            ],
          );
    jump(BaseCampLightingConfiguration([...value.areas, area]));
    select(area);
  }

  void changeRegion(BaseCampLightRegion replacement, {bool record = true}) {
    final area = selected!;
    final index = regionIndex.clamp(0, area.regions.length - 1);
    // Dragging through a degenerate/collinear shape retains the last valid edit.
    try {
      BaseCampLightRegion.parse(replacement.toJson());
    } on Object {
      return;
    }
    replace(
      area.copyWith(regions: [...area.regions]..[index] = replacement),
      record: record,
    );
  }

  void changeShape(BaseCampLightShape shape) {
    final current = region!;
    final box = current.bounds;
    changeRegion(
      current.withPoints(
        shape == BaseCampLightShape.ellipse
            ? [box.topLeft, box.bottomRight]
            : [box.topLeft, box.topRight, box.bottomRight, box.bottomLeft],
        type: shape,
      ),
    );
    vertex = 0;
  }

  void addRegion() {
    final area = selected!;
    if (area.regions.length >= 8) return;
    final bounds = region!.bounds;
    replace(
      area.copyWith(
        regions: [
          ...area.regions,
          BaseCampLightRegion(
            BaseCampLightShape.ellipse,
            [bounds.topLeft, bounds.bottomRight],
            effects: const {'mode': 'correction'},
          ),
        ],
      ),
    );
    regionIndex = area.regions.length;
  }

  void adjustRegion(String key, Object value, {bool record = true}) {
    final current = region;
    if (current == null) return;
    changeRegion(current.withEffects({key: value}), record: record);
  }

  void removeRegion() {
    final area = selected!;
    if (area.regions.length <= 1) return;
    replace(
      area.copyWith(
        regions: [...area.regions]
          ..removeAt(regionIndex.clamp(0, area.regions.length - 1)),
      ),
    );
    regionIndex = vertex = 0;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class BaseCampLightingControls extends StatelessWidget {
  const BaseCampLightingControls(
    this.editor, {
    super.key,
    required this.onImport,
  });
  final BaseCampLightingEditor editor;
  final Future<void> Function() onImport;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: editor,
    builder: (context, _) {
      final area = editor.selected;
      final region = editor.region;
      final effect = area == null || region == null
          ? null
          : area.forRegion(region);
      return Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 6,
              children: [
                for (final phase in BaseCampLightingPreview.values)
                  ChoiceChip(
                    label: Text(phase.name.toUpperCase()),
                    selected: editor.preview == phase,
                    onSelected: (_) {
                      editor.preview = phase;
                      editor._refresh();
                    },
                  ),
              ],
            ),
            DropdownButton<String>(
              key: const ValueKey('base-camp-light-area'),
              isExpanded: true,
              value: area?.id,
              hint: const Text('Select light area'),
              items: [
                for (final item in editor.value.areas)
                  DropdownMenuItem(
                    value: item.id,
                    child: Text(
                      '${item.id} · ${item.name}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (id) => editor.select(
                editor.value.areas.firstWhere((a) => a.id == id),
              ),
            ),
            Wrap(
              spacing: 5,
              children: [
                TextButton(onPressed: editor.add, child: const Text('ADD')),
                TextButton(
                  onPressed: area == null
                      ? null
                      : () => editor.add(duplicate: true),
                  child: const Text('DUPLICATE'),
                ),
                TextButton(
                  onPressed: area == null
                      ? null
                      : () => editor.jump(
                          BaseCampLightingConfiguration(
                            editor.value.areas.where((a) => a.id != area.id),
                          ),
                        ),
                  child: const Text('DELETE'),
                ),
                TextButton(
                  onPressed: editor._undo.isEmpty
                      ? null
                      : () => editor._history(editor._undo, editor._redo),
                  child: const Text('UNDO'),
                ),
                TextButton(
                  onPressed: editor._redo.isEmpty
                      ? null
                      : () => editor._history(editor._redo, editor._undo),
                  child: const Text('REDO'),
                ),
                TextButton(
                  onPressed: onImport,
                  child: const Text('IMPORT LIGHTING JSON'),
                ),
                TextButton(
                  onPressed: () async {
                    if (await showBaseCampOperationConfirmation(
                          context,
                          title: 'RESET ALL LIGHTING',
                          message:
                              'Replace all lighting edits with the 22 refined presets?',
                          confirmLabel: 'RESET',
                        ) &&
                        context.mounted) {
                      editor.jump(editor.defaults);
                    }
                  },
                  child: const Text('RESET ALL LIGHTING'),
                ),
              ],
            ),
            if (area != null && region != null && effect != null) ...[
              TextFormField(
                key: ValueKey('${area.id}:${area.name}'),
                initialValue: area.name,
                readOnly: true,
                decoration: const InputDecoration(
                  labelText: 'AREA NAME',
                  suffixIcon: Icon(Icons.edit_outlined),
                ),
                onTap: () async {
                  final name = await _rename(context, area.name);
                  if (context.mounted && name != null) {
                    editor.replace(area.copyWith(name: name));
                  }
                },
              ),
              SwitchListTile(
                title: const Text('ENABLED'),
                value: area.enabled,
                onChanged: (enabled) =>
                    editor.replace(area.copyWith(enabled: enabled)),
              ),
              Text('SOURCE ARTWORK · ${area.target.toUpperCase()}'),
              Wrap(
                spacing: 4,
                children: [
                  for (var i = 0; i < area.regions.length; i++)
                    ChoiceChip(
                      label: Text(
                        '${area.regions[i].role.name.toUpperCase()} ${i + 1}',
                      ),
                      selected: editor.regionIndex == i,
                      onSelected: (_) => editor.select(area, i),
                    ),
                  TextButton(
                    onPressed: area.regions.length >= 8
                        ? null
                        : editor.addRegion,
                    child: const Text('ADD SUBREGION'),
                  ),
                  TextButton(
                    onPressed: area.regions.length < 2
                        ? null
                        : editor.removeRegion,
                    child: const Text('DELETE SUBREGION'),
                  ),
                ],
              ),
              DropdownButton<BaseCampLightShape>(
                value: region.shape,
                items: [
                  for (final shape in BaseCampLightShape.values)
                    DropdownMenuItem(
                      value: shape,
                      child: Text(shape.name.toUpperCase()),
                    ),
                ],
                onChanged: (shape) => editor.changeShape(shape!),
              ),
              if (region.shape == BaseCampLightShape.polygon)
                Wrap(
                  children: [
                    TextButton(
                      onPressed: () {
                        editor.addingVertex = !editor.addingVertex;
                        editor.pickingSample = false;
                        editor._refresh();
                      },
                      child: Text(
                        editor.addingVertex ? 'TAP TO ADD' : 'ADD VERTEX',
                      ),
                    ),
                    TextButton(
                      onPressed: region.points.length <= 3
                          ? null
                          : () {
                              editor.changeRegion(
                                region.withPoints(
                                  [...region.points]..removeAt(
                                    editor.vertex.clamp(
                                      0,
                                      region.points.length - 1,
                                    ),
                                  ),
                                ),
                              );
                              editor.vertex = 0;
                            },
                      child: const Text('DELETE VERTEX'),
                    ),
                  ],
                ),
              DropdownButton<BaseCampLightMode>(
                value: effect.mode,
                items: [
                  for (final mode in BaseCampLightMode.values)
                    DropdownMenuItem(
                      value: mode,
                      enabled:
                          mode != BaseCampLightMode.authored ||
                          region.patch != null,
                      child: Text(mode.name.toUpperCase()),
                    ),
                ],
                onChanged: (mode) => editor.adjustRegion('mode', mode!.name),
              ),
              SwitchListTile(
                title: const Text('SUBREGION ENABLED'),
                value: (region.effects['enabled'] as bool?) ?? true,
                onChanged: (enabled) => editor.adjustRegion('enabled', enabled),
              ),
              TextButton(
                onPressed: () {
                  final preset = editor.defaults.areas
                      .where((item) => item.id == area.id)
                      .firstOrNull;
                  final original = preset?.regions
                      .where((r) => r.patch == region.patch)
                      .firstOrNull;
                  editor.changeRegion(
                    original ??
                        BaseCampLightRegion(
                          region.shape,
                          region.points,
                          patch: region.patch,
                          role: region.role,
                          authoredBounds: region.authoredBounds,
                          effects: region.patch == null
                              ? const {'mode': 'correction'}
                              : const {},
                        ),
                  );
                },
                child: const Text('RESET SUBREGION'),
              ),
              if (effect.mode == BaseCampLightMode.clone)
                TextButton(
                  onPressed: () {
                    editor.pickingSample = !editor.pickingSample;
                    editor.addingVertex = false;
                    editor._refresh();
                  },
                  child: Text(
                    editor.pickingSample
                        ? 'TAP SOURCE SAMPLE'
                        : 'PICK SOURCE SAMPLE',
                  ),
                ),
              _slider('MASK STRENGTH', effect.strength, 0, 100, 1, 'strength'),
              _slider(
                'BRIGHTNESS',
                effect.brightness,
                -100,
                100,
                1,
                'brightness',
              ),
              _slider('WARMTH', effect.warmth, -100, 100, 1, 'warmth'),
              _slider('SATURATION', effect.saturation, 0, 200, 5, 'saturation'),
              _slider('FEATHER (px)', effect.feather, 0, 64, 1, 'feather'),
              _slider(
                'REPLACEMENT STRENGTH',
                effect.replacement,
                0,
                100,
                1,
                'replacement',
              ),
              _slider('OPTIONAL NIGHT GLOW', effect.glow, 0, 100, 1, 'glow'),
              TextButton(
                onPressed: () {
                  final preset = editor.defaults.areas
                      .where((item) => item.id == area.id)
                      .firstOrNull;
                  editor.replace(
                    preset ??
                        BaseCampLightArea(
                          id: area.id,
                          name: area.name,
                          target: area.target,
                          regions: area.regions,
                          mode: BaseCampLightMode.correction,
                        ),
                  );
                  editor.regionIndex = 0;
                },
                child: const Text('RESET AREA'),
              ),
            ],
          ],
        ),
      );
    },
  );

  Widget _slider(
    String title,
    int value,
    int low,
    int high,
    int step,
    String setting,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('$title  $value'),
      Slider(
        semanticFormatterCallback: (value) => '$title ${value.round()}',
        value: value.toDouble(),
        min: low.toDouble(),
        max: high.toDouble(),
        divisions: (high - low) ~/ step,
        onChangeStart: (_) => editor.checkpoint(),
        onChanged: (v) =>
            editor.adjustRegion(setting, v.round(), record: false),
      ),
    ],
  );

  static BaseCampLightingConfiguration? decode(String text) {
    try {
      final raw = jsonDecode(text);
      return BaseCampLightingConfiguration.tryParse(
        raw is Map && raw.containsKey('lighting') ? raw['lighting'] : raw,
      );
    } on FormatException {
      return null;
    }
  }

  static Future<String?> _rename(BuildContext context, String previous) async {
    var name = previous;
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('RENAME AREA'),
        content: TextFormField(
          initialValue: previous,
          maxLength: 80,
          autofocus: true,
          onChanged: (value) => name = value.trim(),
          onFieldSubmitted: (_) {
            if (name.isNotEmpty) Navigator.pop(context, name);
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('CANCEL'),
          ),
          TextButton(
            onPressed: () {
              if (name.isNotEmpty) Navigator.pop(context, name);
            },
            child: const Text('APPLY'),
          ),
        ],
      ),
    );
  }
}

// The editor viewer uses the full 1254px child. Rotate facility pixels
// around the exact same anchor as the production object widget.
class BaseCampLightCoordinates {
  BaseCampLightCoordinates(this.configuration, this.geometry);
  final BaseCampMapConfiguration configuration;
  final BaseCampMapGeometry geometry;
  static const _aspects = {
    'food': 1609 / 977,
    'training': 308 / 166,
    'command-center': 1523 / 1033,
    'status': 281 / 133,
    'activity': 292 / 141,
  };

  BaseCampMapObject? _object(String target) => configuration.objects.values
      .where((object) => object.assetId == target && object.visible)
      .firstOrNull;

  Rect? frame(String target) {
    if (target == 'terrain') return geometry.imageRect;
    final object = _object(target);
    if (object == null) return null;
    final rect = baseCampObjectViewportRect(object, geometry);
    return Alignment.center.inscribe(
      applyBoxFit(
        BoxFit.contain,
        Size(_aspects[target]!, 1),
        rect.size,
      ).destination,
      rect,
    );
  }

  Offset _rotate(String target, Offset point, {bool inverse = false}) {
    final object = _object(target);
    if (object == null || object.rotation == 0) return point;
    final center = geometry.sourceToViewport(object.position);
    final delta = point - center;
    final angle = object.rotation * (inverse ? -1 : 1);
    return center +
        Offset(
          delta.dx * math.cos(angle) - delta.dy * math.sin(angle),
          delta.dx * math.sin(angle) + delta.dy * math.cos(angle),
        );
  }

  Offset toViewport(String target, Rect rect, Offset p) => _rotate(
    target,
    Offset(rect.left + p.dx * rect.width, rect.top + p.dy * rect.height),
  );
  Offset fromViewport(String target, Rect rect, Offset p) {
    final point = _rotate(target, p, inverse: true);
    return Offset(
      (point.dx - rect.left) / rect.width,
      (point.dy - rect.top) / rect.height,
    );
  }
}

class BaseCampLightingHandles extends StatelessWidget {
  const BaseCampLightingHandles(this.editor, this.coordinates, {super.key});
  final BaseCampLightingEditor editor;
  final BaseCampLightCoordinates coordinates;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: editor,
    builder: (context, _) {
      final area = editor.selected;
      final region = editor.region;
      final frame = area == null ? null : coordinates.frame(area.target);
      final root = editor._canvasKey;
      Offset at(Offset global) {
        final point = (root.currentContext!.findRenderObject() as RenderBox)
            .globalToLocal(global);
        final local = coordinates.fromViewport(area!.target, frame!, point);
        return Offset(local.dx.clamp(0.0, 1.0), local.dy.clamp(0.0, 1.0));
      }

      return Stack(
        key: root,
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: CustomPaint(
              painter: _BoundaryPainter(
                editor.value,
                area?.id,
                region,
                coordinates,
              ),
            ),
          ),
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTapUp: (event) {
                if (frame != null && region != null && area != null) {
                  if (editor.pickingSample) {
                    editor.pickingSample = false;
                    final sample = at(event.globalPosition);
                    editor.adjustRegion('sample', [sample.dx, sample.dy]);
                    return;
                  }
                  if (editor.addingVertex && region.points.length < 40) {
                    final point = at(event.globalPosition);
                    final edge = _nearestEdge(region.points, point);
                    editor.addingVertex = false;
                    editor.vertex = edge + 1;
                    editor.changeRegion(
                      region.withPoints(
                        [...region.points]..insert(edge + 1, point),
                      ),
                    );
                    return;
                  }
                }
                for (final candidate in editor.value.areas.reversed) {
                  final bounds = coordinates.frame(candidate.target);
                  if (bounds == null) continue;
                  final point = coordinates.fromViewport(
                    candidate.target,
                    bounds,
                    event.localPosition,
                  );
                  for (var i = 0; i < candidate.regions.length; i++) {
                    if (candidate.regions[i]
                        .path(const Rect.fromLTWH(0, 0, 1, 1))
                        .contains(point)) {
                      editor.select(candidate, i);
                      return;
                    }
                  }
                }
              },
            ),
          ),
          if (area != null &&
              frame != null &&
              region != null &&
              !editor.pickingSample &&
              !editor.addingVertex) ...[
            for (var i = 0; i < region.points.length; i++)
              _handle(
                coordinates.toViewport(area.target, frame, region.points[i]),
                'Vertex ${i + 1}',
                () {
                  editor.vertex = i;
                  editor.checkpoint();
                },
                (event) => editor.changeRegion(
                  region.withPoints(
                    [...region.points]..[i] = at(event.globalPosition),
                  ),
                  record: false,
                ),
              ),
            _handle(
              coordinates.toViewport(area.target, frame, region.bounds.center),
              'Move area',
              editor.checkpoint,
              (event) {
                final center = region.bounds.center;
                final next = at(event.globalPosition);
                final delta = Offset(
                  (next.dx - center.dx).clamp(
                    -region.bounds.left,
                    1 - region.bounds.right,
                  ),
                  (next.dy - center.dy).clamp(
                    -region.bounds.top,
                    1 - region.bounds.bottom,
                  ),
                );
                editor.changeRegion(
                  region.withPoints(region.points.map((p) => p + delta)),
                  record: false,
                );
              },
            ),
          ],
        ],
      );
    },
  );

  static int _nearestEdge(List<Offset> points, Offset point) {
    var result = 0;
    var best = double.infinity;
    for (var i = 0; i < points.length; i++) {
      final a = points[i];
      final edge = points[(i + 1) % points.length] - a;
      final delta = point - a;
      final t =
          ((delta.dx * edge.dx + delta.dy * edge.dy) / edge.distanceSquared)
              .clamp(0.0, 1.0);
      final distance = (delta - edge * t).distanceSquared;
      if (distance < best) {
        best = distance;
        result = i;
      }
    }
    return result;
  }

  Widget _handle(
    Offset p,
    String label,
    VoidCallback start,
    GestureDragUpdateCallback drag,
  ) => Positioned(
    left: p.dx - 18,
    top: p.dy - 18,
    width: 36,
    height: 36,
    child: Semantics(
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (_) => start(),
        onPanUpdate: drag,
        onTap: () {
          if (label.startsWith('Vertex')) {
            editor.vertex = int.parse(label.substring(7)) - 1;
          }
        },
        child: Center(
          child: Container(
            width: 11,
            height: 11,
            decoration: BoxDecoration(
              color: const Color(0xffb6ffa1),
              border: Border.all(color: Colors.black),
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    ),
  );
}

class _BoundaryPainter extends CustomPainter {
  _BoundaryPainter(
    this.configuration,
    this.selected,
    this.selectedRegion,
    this.coordinates,
  );
  final BaseCampLightingConfiguration configuration;
  final String? selected;
  final BaseCampLightRegion? selectedRegion;
  final BaseCampLightCoordinates coordinates;
  @override
  void paint(Canvas canvas, Size size) {
    for (final area in configuration.areas) {
      final frame = coordinates.frame(area.target);
      if (frame == null) continue;
      final p0 = coordinates.toViewport(area.target, frame, Offset.zero);
      final right =
          coordinates.toViewport(area.target, frame, const Offset(1, 0)) - p0;
      final angle = math.atan2(right.dy, right.dx);
      canvas.save();
      canvas.translate(p0.dx, p0.dy);
      canvas.rotate(angle);
      final local = Offset.zero & frame.size;
      final active = area.id == selected;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = active ? 4 : 2
        ..color = active
            ? const Color(0xffb6ffa1)
            : area.enabled
            ? const Color(0xffd4b65d)
            : Colors.grey;
      for (final region in area.regions) {
        canvas.drawPath(
          region.path(local),
          paint
            ..color = active && identical(selectedRegion, region)
                ? const Color(0xffb6ffa1)
                : area.enabled && area.forRegion(region).enabled
                ? const Color(0xffd4b65d)
                : Colors.grey,
        );
      }
      final region = selectedRegion;
      if (active &&
          region != null &&
          area.forRegion(region).mode == BaseCampLightMode.clone) {
        final bounds = region.bounds;
        final sample = area.forRegion(region).sample;
        final left = (sample.dx - bounds.width / 2).clamp(
          0.0,
          1 - bounds.width,
        );
        final top = (sample.dy - bounds.height / 2).clamp(
          0.0,
          1 - bounds.height,
        );
        canvas.drawRect(
          Rect.fromLTWH(
            left * frame.width,
            top * frame.height,
            bounds.width * frame.width,
            bounds.height * frame.height,
          ),
          paint..color = Colors.cyanAccent,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_BoundaryPainter old) =>
      old.configuration != configuration ||
      old.selectedRegion != selectedRegion ||
      old.selected != selected ||
      old.coordinates != coordinates;
}
