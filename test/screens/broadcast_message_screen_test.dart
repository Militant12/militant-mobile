import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:militant/screens/broadcast_message_screen.dart';

Map<String, dynamic> _friend(int id) => {'id': id, 'username': 'ami$id'};

Widget _screen({
  required List<Map<String, dynamic>> friends,
  required Future<void> Function(int, String) sendTo,
}) => MaterialApp(
  home: BroadcastMessageScreen(
    loadFriends: (page) async => page == 1 ? friends : [],
    sendTo: sendTo,
  ),
);

Finder get _sendButton => find.byType(ElevatedButton);

void main() {
  testWidgets('envoie le même texte à chaque personne cochée', (tester) async {
    final sent = <(int, String)>[];
    await tester.pumpWidget(
      _screen(
        friends: [_friend(1), _friend(2), _friend(3)],
        sendTo: (id, text) async => sent.add((id, text)),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.widget<ElevatedButton>(_sendButton).onPressed, isNull);
    await tester.enterText(find.byType(TextField), '  Réunion jeudi  ');
    await tester.tap(find.text('ami1'));
    await tester.tap(find.text('ami3'));
    await tester.pump();
    expect(tester.widget<ElevatedButton>(_sendButton).onPressed, isNotNull);

    await tester.tap(_sendButton);
    await tester.pumpAndSettle();
    expect(sent, [(1, 'Réunion jeudi'), (3, 'Réunion jeudi')]);
  });

  testWidgets('refuse plus de $kBroadcastMaxRecipients destinataires', (
    tester,
  ) async {
    final friends = List.generate(
      kBroadcastMaxRecipients + 2,
      (i) => _friend(i + 1),
    );
    // Écran haut : toutes les lignes de la liste sont construites.
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_screen(friends: friends, sendTo: (_, _) async {}));
    await tester.pumpAndSettle();

    for (var i = 1; i <= kBroadcastMaxRecipients; i++) {
      await tester.tap(find.text('ami$i'));
    }
    await tester.pump();
    expect(
      find.text('$kBroadcastMaxRecipients / $kBroadcastMaxRecipients'),
      findsOneWidget,
    );

    await tester.tap(find.text('ami${kBroadcastMaxRecipients + 1}'));
    await tester.pump();
    expect(
      find.text('$kBroadcastMaxRecipients / $kBroadcastMaxRecipients'),
      findsOneWidget,
    );
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('un échec laisse la personne cochée pour réessayer', (
    tester,
  ) async {
    final sent = <int>[];
    await tester.pumpWidget(
      _screen(
        friends: [_friend(1), _friend(2)],
        sendTo: (id, text) async {
          if (id == 2) throw Exception('refusé');
          sent.add(id);
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'bonjour');
    await tester.tap(find.text('ami1'));
    await tester.tap(find.text('ami2'));
    await tester.pump();
    await tester.tap(_sendButton);
    await tester.pumpAndSettle();

    expect(sent, [1]);
    expect(find.text('1 / $kBroadcastMaxRecipients'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
  });
}
