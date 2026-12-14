import 'package:flutter_test/flutter_test.dart';
import 'package:militant/utils/message_search.dart';

void main() {
  final messages = <dynamic>[
    {'id': 1, 'content': 'Réunion à la Maison du Peuple'},
    {'id': 2, 'content': '__militant_wallpaper__:reunion.jpg'},
    {'id': 3, 'content': ''},
  ];

  test('ignore la casse, les accents et les messages techniques', () {
    expect(searchMessages(messages, 'REUNION').map((m) => m['id']), [1]);
    expect(searchMessages(messages, '   '), isEmpty);
  });

  test('ne coupe pas un émoji aux bornes de l\'extrait', () {
    final content = '😀${'a' * 29}code${'b' * 89}😀fin';
    final excerpt = searchExcerpt(content, 'code');
    expect(excerpt.text.contains('😀a'), isTrue);
    expect(excerpt.text.contains('b😀'), isTrue);
  });

  test('les bornes de l\'extrait désignent le texte d\'origine', () {
    final content = '${'a ' * 40}Assemblée générale';
    final excerpt = searchExcerpt(content, 'assemblee');
    expect(excerpt.text.substring(excerpt.start, excerpt.end), 'Assemblée');
    expect(excerpt.text.startsWith('…'), isTrue);
  });
}
