import 'package:dating/presentation/widgets/profile_match_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ProfileMatchCard', () {
    test('formatDistanceLabel avoids duplicating Away on unavailable distances', () {
      expect(
        ProfileMatchCard.formatDistanceLabel('Distance unavailable'),
        'Distance unavailable',
      );
      expect(
        ProfileMatchCard.formatDistanceLabel('3.2 km'),
        '3.2 km Away',
      );
      expect(
        ProfileMatchCard.formatDistanceLabel('5 km away'),
        '5 km away',
      );
      expect(ProfileMatchCard.formatDistanceLabel(''), '');
      expect(ProfileMatchCard.formatDistanceLabel('null'), '');
    });

    test('formatMatchPercent clamps and rounds cleanly', () {
      expect(ProfileMatchCard.formatMatchPercent(100), '100');
      expect(ProfileMatchCard.formatMatchPercent('87.6'), '88');
      expect(ProfileMatchCard.formatMatchPercent(null), '0');
    });

    testWidgets('renders cleanly inside narrow 2-column grid without overflow', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 390,
                height: 600,
                child: GridView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 15),
                  itemCount: 2,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    mainAxisExtent: 250,
                  ),
                  itemBuilder: (_, __) => const ProfileMatchCard(
                    name: 'LoveCloud Local QA B',
                    age: 36,
                    bio: 'Local discovery verification profile with a very long bio sentence.',
                    distance: 'Distance unavailable',
                    matchRatio: 100,
                    images: [],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('100% Match'), findsNWidgets(2));
      expect(find.text('Distance unavailable'), findsNWidgets(2));
      expect(find.textContaining('Distance unavailable Away'), findsNothing);
      expect(find.text('LoveCloud Local QA B, 36'), findsNWidgets(2));
    });

    testWidgets('wideLayout renders trailing actions cleanly without overflow', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 390,
              height: 250,
              child: ProfileMatchCard(
                name: 'Priya Sharma',
                age: 27,
                bio: 'Product Designer in Mumbai who loves coffee and travel.',
                distance: '2.4 km',
                matchRatio: 94.2,
                images: const [],
                wideLayout: true,
                onTap: () => tapped = true,
                trailingActions: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.close, color: Colors.white),
                    SizedBox(width: 8),
                    Icon(Icons.favorite, color: Colors.white),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('94% Match'), findsOneWidget);
      expect(find.text('2.4 km Away'), findsOneWidget);
      expect(find.text('Priya Sharma, 27'), findsOneWidget);

      await tester.tap(find.byType(ProfileMatchCard));
      expect(tapped, isTrue);
    });
  });
}
