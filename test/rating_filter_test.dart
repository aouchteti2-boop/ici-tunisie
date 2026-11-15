import 'package:flutter_test/flutter_test.dart';
import 'package:ici_tunisie/features/search/search_repo.dart';

void main() {
  test('filtre note minimale', () {
    final f = SearchFilters(minRating: 4);
    expect(f.activeCount, 1);
    expect(f.toParams()['p_min_rating'], 4);
    expect(f.copy().minRating, 4);
    expect(SearchFilters().toParams()['p_min_rating'], isNull);
  });
}
