class LikeActionResult {
  const LikeActionResult({
    required this.success,
    required this.isMatch,
    required this.matchCreated,
    this.message = '',
  });

  final bool success;
  final bool isMatch;
  final bool matchCreated;
  final String message;

  factory LikeActionResult.fromJson(Map<String, dynamic> json) {
    bool parseBool(dynamic value) =>
        value == true ||
        value == 1 ||
        value?.toString().toLowerCase() == 'true';

    final success = parseBool(json['Result']);
    return LikeActionResult(
      success: success,
      isMatch: success && parseBool(json['is_match']),
      matchCreated: success && parseBool(json['match_created']),
      message: json['ResponseMsg']?.toString() ?? '',
    );
  }
}
