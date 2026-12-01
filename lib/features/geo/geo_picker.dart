import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import '../../core/l10n.dart';
import '../../core/names.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'geo_repo.dart';
import 'location_controller.dart';

/// Deux listes liées : gouvernorat, puis délégations de ce gouvernorat.
class GeoPicker extends StatefulWidget {
  final int? governorateId;
  final int? delegationId;
  final bool requireDelegation;
  final void Function(int? governorate, int? delegation) onChanged;
  const GeoPicker({super.key, this.governorateId, this.delegationId, this.requireDelegation = true, required this.onChanged});
  @override
  State<GeoPicker> createState() => _GeoPickerState();
}

class _GeoPickerState extends State<GeoPicker> {
  List<DbRow> _gov = [];
  List<DbRow> _del = [];
  int? _g;
  int? _d;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _g = widget.governorateId;
    _d = widget.delegationId;
    _init();
  }

  Future<void> _init() async {
    try {
      final gov = await GeoRepo.governorates();
      final del = _g == null ? <DbRow>[] : await GeoRepo.delegations(_g!);
      if (mounted) setState(() { _gov = gov; _del = del; });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _pickGov(int? g) async {
    setState(() { _g = g; _d = null; _del = []; });
    widget.onChanged(_g, null);
    if (g == null) return;
    try {
      final del = await GeoRepo.delegations(g);
      if (mounted) setState(() => _del = del);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return Text(tr('error_generic'), style: const TextStyle(color: AppColors.error));
    return Column(children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: DropdownButtonFormField<int>(
          initialValue: _g,
          isExpanded: true,
          decoration: InputDecoration(labelText: tr('governorate')),
          items: [for (final g in _gov) DropdownMenuItem(value: g['id'] as int, child: Text(nameOf(g)))],
          onChanged: _pickGov,
          validator: (v) => v == null ? tr('required') : null,
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: DropdownButtonFormField<int>(
          key: ValueKey('del-$_g-${_del.length}'),
          initialValue: _d,
          isExpanded: true,
          decoration: InputDecoration(labelText: tr('delegation')),
          items: [for (final d in _del) DropdownMenuItem(value: d['id'] as int, child: Text(nameOf(d)))],
          onChanged: _g == null ? null : (v) { setState(() => _d = v); widget.onChanged(_g, v); },
          validator: widget.requireDelegation ? (v) => v == null ? tr('required') : null : null,
        ),
      ),
    ]);
  }
}

/// Bouton « 📍 zone » + fenêtre de choix. Le choix est mémorisé (utile pour la recherche, module M04).
class LocationChip extends StatefulWidget {
  const LocationChip({super.key});
  @override
  State<LocationChip> createState() => _LocationChipState();
}

class _LocationChipState extends State<LocationChip> {
  String? _text;

  @override
  void initState() {
    super.initState();
    LocationController.i.addListener(_resolve);
    _resolve();
  }

  @override
  void dispose() {
    LocationController.i.removeListener(_resolve);
    super.dispose();
  }

  Future<void> _resolve() async {
    final c = LocationController.i;
    if (c.governorateId == null) {
      if (mounted) setState(() => _text = null);
      return;
    }
    try {
      final gov = (await GeoRepo.governorates()).firstWhere((g) => g['id'] == c.governorateId);
      var text = nameOf(gov);
      if (c.delegationId != null) {
        final del = (await GeoRepo.delegations(c.governorateId!)).firstWhere((d) => d['id'] == c.delegationId);
        text = '${nameOf(del)} · $text';
      }
      if (mounted) setState(() => _text = text);
    } catch (_) {
      if (mounted) setState(() => _text = null);
    }
  }

  void _open() {
    int? g = LocationController.i.governorateId;
    int? d = LocationController.i.delegationId;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(24, 8, 24, 24 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('choose_location'), style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 16),
          GeoPicker(
            governorateId: g,
            delegationId: d,
            requireDelegation: false,
            onChanged: (gg, dd) { g = gg; d = dd; },
          ),
          AppButton(
            label: tr('confirm'),
            onPressed: () async {
              await LocationController.i.set(g, d);
              if (ctx.mounted) Navigator.pop(ctx);
            },
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: ActionChip(
          avatar: Icon(CupertinoIcons.location, size: 18, color: AppColors.primary),
          label: Text(_text ?? tr('location_none')),
          onPressed: _open,
        ),
      );
}

bool _zoneAsked = false;

/// Demande la 7ouma une fois (au lancement) quand le client ne l'a pas encore choisie :
/// sans zone, il ne reçoit pas les offres et promos des commerces près de chez lui.
Future<void> askZoneOnce(BuildContext context) async {
  if (_zoneAsked || LocationController.i.governorateId != null) return;
  _zoneAsked = true;
  int? g;
  int? d;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.of(ctx).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('📍', style: TextStyle(fontSize: 40), textAlign: TextAlign.center),
        const SizedBox(height: 6),
        Text(tr('zone_ask_title'),
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
        const SizedBox(height: 4),
        Text(tr('zone_ask_hint'), textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary)),
        const SizedBox(height: 16),
        GeoPicker(governorateId: g, delegationId: d, requireDelegation: false, onChanged: (gg, dd) {
          g = gg;
          d = dd;
        }),
        AppButton(
          label: tr('confirm'),
          onPressed: () async {
            if (g == null) return;
            await LocationController.i.set(g, d);
            if (ctx.mounted) Navigator.pop(ctx);
          },
        ),
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('later_word'))),
      ]),
    ),
  );
}
