import 'package:dating/Logic/cubits/match_cubit/match_cubit.dart';
import 'package:dating/Logic/cubits/match_cubit/match_states.dart';
import 'package:dating/core/lookup_cache.dart';
import 'package:dating/data/models/favoritelistmodel.dart';
import 'package:dating/data/models/likememodel.dart';
import 'package:dating/data/models/newmatchmodel.dart';
import 'package:dating/data/models/passedmodel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LookupCache', () {
    setUp(() => LookupCache.instance.clear());

    test('returns cached value within TTL without calling fetcher again', () async {
      int calls = 0;
      final first = await LookupCache.instance.getOrFetch<String>(
        'test:goals',
        () async {
          calls++;
          return 'payload_v1';
        },
      );
      final second = await LookupCache.instance.getOrFetch<String>(
        'test:goals',
        () async {
          calls++;
          return 'payload_v2';
        },
      );
      expect(first, 'payload_v1');
      expect(second, 'payload_v1');
      expect(calls, 1);

      final refreshed = await LookupCache.instance.getOrFetch<String>(
        'test:goals',
        () async {
          calls++;
          return 'payload_v2';
        },
        forceRefresh: true,
      );
      expect(refreshed, 'payload_v2');
      expect(calls, 2);
    });
  });

  group('MatchCubit optimistic removal and rollback', () {
    test('optimisticRemoveProfile removes profile immediately and restoreState rolls back', () {
      final cubit = MatchCubit();
      final p1 = Profilelist(profileId: '101', profileName: 'Priya');
      final p2 = Profilelist(profileId: '102', profileName: 'Ananya');
      final initialState = MatchCompleteState(
        PassedModel(passedlist: []),
        LikeMeModel(likemelist: []),
        NewMatchModel(profilelist: [p1, p2]),
        FavlistModel(favlist: []),
      );
      cubit.emit(initialState);

      final snapshot = cubit.optimisticRemoveProfile('101');
      expect(snapshot, isNotNull);

      final afterRemove = cubit.state as MatchCompleteState;
      expect(afterRemove.newMatchModel.profilelist?.length, 1);
      expect(afterRemove.newMatchModel.profilelist?.first.profileId, '102');

      // Simulate server error -> rollback
      cubit.restoreState(snapshot!);
      final afterRollback = cubit.state as MatchCompleteState;
      expect(afterRollback.newMatchModel.profilelist?.length, 2);
      expect(afterRollback.newMatchModel.profilelist?.first.profileId, '101');
    });
  });
}
