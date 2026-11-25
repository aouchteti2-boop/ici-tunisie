import 'package:flutter_test/flutter_test.dart';
import 'package:ici_tunisie/core/search_words.dart';

void main() {
  final cats = [
    {'slug': 'lavage-auto', 'name_fr': 'Lavage auto', 'name_ar': 'غسيل السيارات'},
    {'slug': 'services-automobiles', 'name_fr': 'Services automobiles', 'name_ar': 'خدمات السيارات'},
    {'slug': 'cafes', 'name_fr': 'Cafés', 'name_ar': 'مقاهي'},
    {'slug': 'patisseries', 'name_fr': 'Pâtisseries', 'name_ar': 'مرطبات'},
    {'slug': 'plomberie', 'name_fr': 'Plomberie', 'name_ar': 'سباكة'},
    {'slug': 'boulangeries', 'name_fr': 'Boulangeries', 'name_ar': 'مخابز'},
    {'slug': 'coiffure', 'name_fr': 'Coiffure', 'name_ar': 'حلاقة'},
    {'slug': 'beaute-bien-etre', 'name_fr': 'Beauté et bien-être', 'name_ar': 'تجميل'},
  ];
  String first(String q) => matchCategories(q, cats).first['slug'] as String;

  test('derja en lettres latines', () {
    expect(first('nghassel karhba'), 'lavage-auto');
    expect(first('9ahwa'), 'cafes');
    expect(first('ched9a 7loua'), 'patisseries');
    expect(first('khobz'), 'boulangeries');
  });

  test('français avec ou sans accents', () {
    expect(first('Café'), 'cafes');
    expect(first('plombier'), 'plomberie');
    expect(first('coiffeur'), 'coiffure');
    expect(first('pâtisserie'), 'patisseries');
  });

  test('arabe, avec voyelles', () {
    expect(first('سبّاك'), 'plomberie');
    expect(first('حجّام'), 'coiffure');
  });

  test('rien pour un texte inconnu ou trop court', () {
    expect(matchCategories('x', cats), isEmpty);
    expect(matchCategories('zzzz', cats), isEmpty);
  });

  test('une fuite d eau ne propose pas la beauté', () {
    expect(matchCategories("fuite d'eau", cats).map((c) => c['slug']),
        isNot(contains('beaute-bien-etre')));
  });
}
