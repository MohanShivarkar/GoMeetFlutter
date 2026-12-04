import 'package:flutter_test/flutter_test.dart';
import 'package:dating/data/models/getblocklistapimodel.dart';

void main() {
  test('blockedUids merges both directions and stringifies numeric ids', () {
    final m = GetblockListApi.fromJson({
      'block_by_me': ['a1'],
      'block_by_other': ['b2', 42],
    });
    expect(m.blockedUids, {'a1', 'b2', '42'});
  });

  test('blockedUids is empty for null or missing lists', () {
    expect(GetblockListApi().blockedUids, isEmpty);
    expect(GetblockListApi.fromJson({}).blockedUids, isEmpty);
  });
}
