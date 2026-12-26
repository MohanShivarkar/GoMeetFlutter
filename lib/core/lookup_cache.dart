/// Lightweight in-memory TTL cache for rarely-changing lookup data
/// (interests, languages, religions, relationship goals, FAQs, legal pages, gifts).
class LookupCache {
  LookupCache._();
  static final LookupCache instance = LookupCache._();

  final Map<String, _CacheEntry> _entries = {};

  Future<T> getOrFetch<T>(
    String key,
    Future<T> Function() fetcher, {
    Duration ttl = const Duration(minutes: 5),
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh) {
      final existing = _entries[key];
      if (existing != null && !existing.isExpired && existing.value is T) {
        return existing.value as T;
      }
    }
    final value = await fetcher();
    _entries[key] = _CacheEntry(value, DateTime.now().add(ttl));
    return value;
  }

  T? peek<T>(String key) {
    final existing = _entries[key];
    if (existing != null && !existing.isExpired && existing.value is T) {
      return existing.value as T;
    }
    return null;
  }

  void invalidate(String key) => _entries.remove(key);

  void clear() => _entries.clear();
}

class _CacheEntry {
  final Object? value;
  final DateTime expiresAt;
  const _CacheEntry(this.value, this.expiresAt);
  bool get isExpired => DateTime.now().isAfter(expiresAt);
}
