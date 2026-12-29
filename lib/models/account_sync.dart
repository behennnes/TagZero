/// Status sinkronisasi akun yang aman ditampilkan di UI.
enum AccountSyncStatus {
  synced('synced'),
  profilePrivate('profile_private'),
  failed('failed');

  const AccountSyncStatus(this.id);

  final String id;

  static AccountSyncStatus? tryParse(Object? raw) {
    for (final value in values) {
      if (value.id == raw) return value;
    }
    return null;
  }
}

/// Satu game dari library hasil sinkronisasi (non-rahasia).
class SyncedGame {
  const SyncedGame({
    required this.id,
    required this.title,
    this.playtimeMinutes,
    this.steamAppId,
    this.url,
    this.coverUrl,
  });

  final String id;
  final String title;
  final int? playtimeMinutes;
  final int? steamAppId;
  final String? url;
  final String? coverUrl;

  double get playtimeHours => (playtimeMinutes ?? 0) / 60;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'title': title,
    if (playtimeMinutes != null) 'playtimeMinutes': playtimeMinutes,
    if (steamAppId != null) 'steamAppId': steamAppId,
    if (url != null) 'url': url,
    if (coverUrl != null) 'coverUrl': coverUrl,
  };

  static SyncedGame? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final id = map['id'];
    final title = map['title'];
    if (id is! String || id.trim().isEmpty) return null;
    if (title is! String || title.trim().isEmpty) return null;
    int? positiveInt(Object? value) {
      if (value is int && value >= 0) return value;
      if (value is num && value.isFinite && value >= 0) return value.round();
      return null;
    }

    String? text(Object? value) {
      if (value is! String) return null;
      final trimmed = value.trim();
      return trimmed.isEmpty ? null : trimmed;
    }

    return SyncedGame(
      id: id.trim(),
      title: title.trim(),
      playtimeMinutes: positiveInt(map['playtimeMinutes']),
      steamAppId: positiveInt(map['steamAppId']),
      url: text(map['url']),
      coverUrl: text(map['coverUrl']),
    );
  }
}

/// Snapshot hasil sinkronisasi satu akun. Tidak pernah memuat API key.
class AccountSyncRecord {
  AccountSyncRecord({
    required this.provider,
    required this.status,
    required this.lastAttemptAtUtc,
    this.lastSuccessAtUtc,
    this.message,
    this.displayName,
    this.username,
    this.profileUrl,
    this.avatarUrl,
    this.ownedCount,
    this.totalPlaytimeMinutes,
    List<SyncedGame> games = const <SyncedGame>[],
    this.truncated = false,
  }) : games = List<SyncedGame>.unmodifiable(games);

  final String provider;
  final AccountSyncStatus status;
  final DateTime lastAttemptAtUtc;
  final DateTime? lastSuccessAtUtc;
  final String? message;
  final String? displayName;
  final String? username;
  final String? profileUrl;
  final String? avatarUrl;
  final int? ownedCount;
  final int? totalPlaytimeMinutes;
  final List<SyncedGame> games;
  final bool truncated;

  bool get hasStats =>
      ownedCount != null && status != AccountSyncStatus.profilePrivate;
  bool get hasLibraryData => ownedCount != null;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'provider': provider,
    'status': status.id,
    'lastAttemptAtUtc': lastAttemptAtUtc.toUtc().toIso8601String(),
    if (lastSuccessAtUtc != null)
      'lastSuccessAtUtc': lastSuccessAtUtc!.toUtc().toIso8601String(),
    if (message != null) 'message': message,
    if (displayName != null) 'displayName': displayName,
    if (username != null) 'username': username,
    if (profileUrl != null) 'profileUrl': profileUrl,
    if (avatarUrl != null) 'avatarUrl': avatarUrl,
    if (ownedCount != null) 'ownedCount': ownedCount,
    if (totalPlaytimeMinutes != null)
      'totalPlaytimeMinutes': totalPlaytimeMinutes,
    if (games.isNotEmpty) 'games': games.map((game) => game.toJson()).toList(),
    if (truncated) 'truncated': true,
  };

  static AccountSyncRecord? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final provider = map['provider'];
    final status = AccountSyncStatus.tryParse(map['status']);
    final attemptRaw = map['lastAttemptAtUtc'];
    final attempt = attemptRaw is String ? DateTime.tryParse(attemptRaw) : null;
    if (provider is! String ||
        provider.isEmpty ||
        status == null ||
        attempt == null) {
      return null;
    }
    String? text(Object? value) {
      if (value is! String) return null;
      final trimmed = value.trim();
      return trimmed.isEmpty ? null : trimmed;
    }

    DateTime? date(Object? value) {
      if (value is! String) return null;
      return DateTime.tryParse(value)?.toUtc();
    }

    int? integer(Object? value) {
      if (value is int && value >= 0) return value;
      if (value is num && value.isFinite && value >= 0) return value.round();
      return null;
    }

    final rawGames = map['games'];
    final games = <SyncedGame>[];
    if (rawGames is List) {
      for (final item in rawGames) {
        final game = SyncedGame.tryFromJson(item);
        if (game != null) games.add(game);
      }
    }
    return AccountSyncRecord(
      provider: provider,
      status: status,
      lastAttemptAtUtc: attempt.toUtc(),
      lastSuccessAtUtc: date(map['lastSuccessAtUtc']),
      message: text(map['message']),
      displayName: text(map['displayName']),
      username: text(map['username']),
      profileUrl: text(map['profileUrl']),
      avatarUrl: text(map['avatarUrl']),
      ownedCount: integer(map['ownedCount']),
      totalPlaytimeMinutes: integer(map['totalPlaytimeMinutes']),
      games: games,
      truncated: map['truncated'] == true,
    );
  }
}
