import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:militant/widgets/fediverse_social_icon.dart';

void main() {
  testWidgets('chaque reseau du profil a son logo', (tester) async {
    const keys = [
      'mastodon', 'pixelfed', 'loops', 'misskey', 'lemmy', 'friendica',
      'bluesky', 'twitter', 'instagram', 'facebook', 'tiktok',
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Wrap(
            children: [
              for (final key in keys) FediverseSocialIcons.buildIcon(key),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(SvgPicture), findsNWidgets(keys.length));
    expect(keys.every(FediverseSocialIcons.hasIcon), isTrue);
  });
}
