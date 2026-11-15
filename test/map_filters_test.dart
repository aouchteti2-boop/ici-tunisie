import 'package:flutter_test/flutter_test.dart';
import 'package:ici_tunisie/features/search/search_repo.dart';

void main() {
  test('filtre distance et position du client', () {
    final f = SearchFilters(lat: 36.8, lng: 10.18, maxKm: 10);
    expect(f.activeCount, 1); // seule la distance maximale compte comme filtre
    final p = f.toParams();
    expect(p['p_lat'], 36.8);
    expect(p['p_lng'], 10.18);
    expect(p['p_max_km'], 10);
    final c = f.copy();
    expect(c.maxKm, 10);
    expect(c.lat, 36.8);
    expect(SearchFilters().toParams()['p_max_km'], isNull);
  });
}
