/// A device-local, account-scoped record of an actual DSH workflow outcome.
///
/// These notifications are not remote messages and do not contain an
/// approvable recovery proposal. Opening one can only navigate to the current
/// accepted itinerary for review.
enum DshLocalNotificationKind {
  reassessment,
  proposalAvailable,
  proposalUnavailable,
  superseded,
  approved,
  rejected,
}

class DshLocalNotification {
  const DshLocalNotification({
    required this.id,
    required this.accountId,
    required this.itineraryId,
    required this.itineraryRevision,
    required this.disruptionId,
    required this.disruptionVersion,
    required this.evidenceFingerprint,
    required this.kind,
    required this.title,
    required this.message,
    required this.source,
    required this.createdAt,
    this.proposalId,
    this.readAt,
  });

  final String id;
  final String accountId;
  final String itineraryId;
  final String itineraryRevision;
  final String disruptionId;
  final int disruptionVersion;
  final String evidenceFingerprint;
  final DshLocalNotificationKind kind;
  final String title;
  final String message;
  final String source;
  final DateTime createdAt;
  final String? proposalId;
  final DateTime? readAt;

  bool get isRead => readAt != null;

  /// Stable for the same account, itinerary revision, disruption version and
  /// outcome. Repeated assessment of the same evidence therefore upserts the
  /// same local item rather than creating duplicate alerts.
  static String stableId({
    required String accountId,
    required String itineraryId,
    required String itineraryRevision,
    required String disruptionId,
    required int disruptionVersion,
    required DshLocalNotificationKind kind,
    String? proposalId,
  }) => [
    accountId,
    itineraryId,
    itineraryRevision,
    disruptionId,
    '$disruptionVersion',
    kind.name,
    proposalId ?? '',
  ].map(Uri.encodeComponent).join(':');

  DshLocalNotification copyWith({DateTime? readAt}) => DshLocalNotification(
    id: id,
    accountId: accountId,
    itineraryId: itineraryId,
    itineraryRevision: itineraryRevision,
    disruptionId: disruptionId,
    disruptionVersion: disruptionVersion,
    evidenceFingerprint: evidenceFingerprint,
    kind: kind,
    title: title,
    message: message,
    source: source,
    createdAt: createdAt,
    proposalId: proposalId,
    readAt: readAt ?? this.readAt,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'accountId': accountId,
    'itineraryId': itineraryId,
    'itineraryRevision': itineraryRevision,
    'disruptionId': disruptionId,
    'disruptionVersion': disruptionVersion,
    'evidenceFingerprint': evidenceFingerprint,
    'kind': kind.name,
    'title': title,
    'message': message,
    'source': source,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'proposalId': proposalId,
    'readAt': readAt?.toUtc().toIso8601String(),
  };

  factory DshLocalNotification.fromJson(Map<String, Object?> json) {
    DateTime parseDate(Object? value, String field) {
      if (value is! String) throw FormatException('Missing $field.');
      final date = DateTime.tryParse(value);
      if (date == null || !date.isUtc) {
        throw FormatException('Invalid $field.');
      }
      return date;
    }

    final kindName = json['kind'];
    final kind = DshLocalNotificationKind.values
        .where((value) => value.name == kindName)
        .firstOrNull;
    final version = json['disruptionVersion'];
    if (kind == null || version is! int || version < 1) {
      throw const FormatException('Invalid DSH notification kind or version.');
    }
    String requiredText(String field) {
      final value = json[field];
      if (value is! String || value.trim().isEmpty) {
        throw FormatException('Invalid $field.');
      }
      return value;
    }

    final readAtValue = json['readAt'];
    return DshLocalNotification(
      id: requiredText('id'),
      accountId: requiredText('accountId'),
      itineraryId: requiredText('itineraryId'),
      itineraryRevision: requiredText('itineraryRevision'),
      disruptionId: requiredText('disruptionId'),
      disruptionVersion: version,
      evidenceFingerprint: requiredText('evidenceFingerprint'),
      kind: kind,
      title: requiredText('title'),
      message: requiredText('message'),
      source: requiredText('source'),
      createdAt: parseDate(json['createdAt'], 'createdAt'),
      proposalId: json['proposalId'] as String?,
      readAt: readAtValue == null ? null : parseDate(readAtValue, 'readAt'),
    );
  }
}
