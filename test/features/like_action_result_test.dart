import 'package:dating/data/models/like_action_result.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LikeActionResult', () {
    test('parses a newly-created mutual match', () {
      final result = LikeActionResult.fromJson({
        'Result': 'true',
        'is_match': true,
        'match_created': true,
        'ResponseMsg': 'Like saved.',
      });

      expect(result.success, isTrue);
      expect(result.isMatch, isTrue);
      expect(result.matchCreated, isTrue);
      expect(result.message, 'Like saved.');
    });

    test('does not report a match for a one-way like', () {
      final result = LikeActionResult.fromJson({
        'Result': 'true',
        'is_match': false,
        'match_created': false,
      });

      expect(result.success, isTrue);
      expect(result.isMatch, isFalse);
      expect(result.matchCreated, isFalse);
    });

    test('does not treat a rejected action as successful', () {
      final result = LikeActionResult.fromJson({
        'Result': 'false',
        'is_match': true,
        'match_created': true,
        'ResponseMsg': 'This profile is no longer available.',
      });

      expect(result.success, isFalse);
      expect(result.isMatch, isFalse);
      expect(result.matchCreated, isFalse);
    });
  });
}
