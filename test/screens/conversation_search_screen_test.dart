import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:militant/screens/conversation_search_screen.dart';

Map<String, dynamic> _message(int id, String content) => {
  'id': id,
  'content': content,
  'username': 'louise',
  'created_at': '2026-12-01 10:00:00',
};

void main() {
  testWidgets('cherche au-delà de la première page et ouvre le contexte', (
    tester,
  ) async {
    final pages = <int>[];
    Future<List<dynamic>> loadPage(int page) async {
      pages.add(page);
      if (page == 1) {
        return List.generate(
          conversationSearchPageSize,
          (i) => _message(1000 - i, 'bonjour'),
        );
      }
      return [_message(2, 'le code du local'), _message(1, 'à demain')];
    }

    await tester.pumpWidget(
      MaterialApp(home: ConversationSearchScreen(loadPage: loadPage)),
    );
    await tester.enterText(find.byType(TextField), 'code');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));

    expect(pages, [1, 2]);
    expect(find.byType(ListTile), findsOneWidget);

    await tester.tap(find.byType(ListTile));
    await tester.pumpAndSettle();
    expect(find.text('à demain'), findsOneWidget);
  });

  testWidgets('contexte chronologique avec des pages de groupe et un média', (
    tester,
  ) async {
    Map<String, dynamic> at(int id, String content) => {
      ..._message(id, content),
      'created_at': '2026-12-01 10:00:${id.toString().padLeft(2, '0')}',
    };
    Future<List<dynamic>> loadPage(int page) async => [
      at(1, 'avant'),
      at(2, ''),
      at(3, 'le code'),
    ];

    await tester.pumpWidget(
      MaterialApp(home: ConversationSearchScreen(loadPage: loadPage)),
    );
    await tester.enterText(find.byType(TextField), 'code');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    await tester.tap(find.byType(ListTile));
    await tester.pumpAndSettle();

    final tiles = find.byType(ListTile);
    expect(tiles, findsNWidgets(3));
    expect(
      tester.getTopLeft(find.text('avant')).dy,
      lessThan(tester.getTopLeft(find.text('le code')).dy),
    );
    expect(find.textContaining('['), findsOneWidget);
  });

  testWidgets('cache les messages éphémères échus', (tester) async {
    Future<List<dynamic>> loadPage(int page) async => [
      _message(1, 'code périmé'),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: ConversationSearchScreen(
          loadPage: loadPage,
          autoDeleteMinutes: 1,
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'code');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));

    expect(find.byType(ListTile), findsNothing);
  });

  testWidgets('retire un message qui expire pendant la lecture', (
    tester,
  ) async {
    var now = DateTime.utc(2026, 12, 1, 10, 0, 30);
    Future<List<dynamic>> loadPage(int page) async => [
      _message(1, 'code éphémère'),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: ConversationSearchScreen(
          loadPage: loadPage,
          autoDeleteMinutes: 1,
          now: () => now,
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'code');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    await tester.tap(find.byType(ListTile));
    await tester.pumpAndSettle();
    expect(find.text('code éphémère'), findsOneWidget);

    now = now.add(const Duration(minutes: 2));
    await tester.pump(const Duration(seconds: 10));

    expect(find.text('code éphémère'), findsNothing);
  });

  testWidgets('signale un échec et permet de réessayer', (tester) async {
    var calls = 0;
    Future<List<dynamic>> loadPage(int page) async {
      if (calls++ == 0) throw Exception('réseau');
      return [_message(1, 'code retrouvé')];
    }

    await tester.pumpWidget(
      MaterialApp(home: ConversationSearchScreen(loadPage: loadPage)),
    );
    await tester.enterText(find.byType(TextField), 'code');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    await tester.tap(find.byType(TextButton));
    await tester.pumpAndSettle();

    expect(find.byType(ListTile), findsOneWidget);
  });
}
