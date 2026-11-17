import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_vector_tiles/flutter_map_vector_tiles.dart' as vt;
import '../../core/theme.dart';

/// Fond de carte principal : OpenFreeMap (gratuit, sans clé, sans limite), carte vectorielle nette.
/// Peut être changé sans toucher au code (secret GitHub MAP_STYLE_URL).
const String mapStyleUrl = String.fromEnvironment('MAP_STYLE_URL', defaultValue: 'https://tiles.openfreemap.org/styles/liberty');

/// Fond de secours (CARTO Voyager, images) si OpenFreeMap ne répond pas.
/// CARTO exige une clé gratuite (secret GitHub CARTO_KEY). Une autre adresse complète peut être donnée (MAP_TILES_URL).
const String _cartoKey = String.fromEnvironment('CARTO_KEY');
const String _customTiles = String.fromEnvironment('MAP_TILES_URL');
const String freeMapTiles = _customTiles != ''
    ? _customTiles
    : 'https://basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}@2x.png?key=$_cartoKey';

/// Le style OpenFreeMap est lu une seule fois pour toute l'application.
class BaseMapStyle {
  static Future<vt.Style?>? _future;
  static bool usingFallback = false;

  static Future<vt.Style?> load() => _future ??= _read();

  static Future<vt.Style?> _read() async {
    try {
      final style = await vt.StyleReader(uri: mapStyleUrl).read().timeout(const Duration(seconds: 12));
      usingFallback = false;
      return style;
    } catch (_) {
      usingFallback = true; // fond de secours jusqu'au prochain démarrage de l'application
      return null;
    }
  }
}

/// Couche « fond de carte » à mettre en premier dans FlutterMap(children: [...]).
/// OpenFreeMap si possible, sinon CARTO.
class BaseMapLayer extends StatelessWidget {
  const BaseMapLayer({super.key});

  @override
  Widget build(BuildContext context) => FutureBuilder<vt.Style?>(
        future: BaseMapStyle.load(),
        builder: (context, snap) {
          final style = snap.data;
          if (style != null) {
            return vt.VectorTileLayer(
              theme: style.theme,
              tileProviders: style.providers,
              rasterSources: style.rasterSources,
              sprites: style.sprites,
              glyphs: style.glyphs,
            );
          }
          if (snap.connectionState != ConnectionState.done) {
            return const ColoredBox(color: Color(0xFFF2EFE9), child: SizedBox.expand());
          }
          return TileLayer(urlTemplate: freeMapTiles, userAgentPackageName: 'tn.houmti.app', maxNativeZoom: 18, maxZoom: 20);
        },
      );
}

/// Mention obligatoire des sources de la carte (en bas à gauche).
class MapCredit extends StatelessWidget {
  final AlignmentGeometry alignment;
  final double bottom;
  const MapCredit({super.key, this.alignment = AlignmentDirectional.bottomStart, this.bottom = 4});

  @override
  Widget build(BuildContext context) => FutureBuilder<vt.Style?>(
        future: BaseMapStyle.load(),
        builder: (context, snap) {
          final text = snap.data != null ? '© OpenFreeMap © OpenStreetMap' : '© OpenStreetMap © CARTO';
          return Align(
            alignment: alignment,
            child: Padding(
              padding: EdgeInsets.fromLTRB(6, 6, 6, bottom),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(6)),
                child: Text(text, style: const TextStyle(fontSize: 9.5, color: AppColors.textSecondary)),
              ),
            ),
          );
        },
      );
}
