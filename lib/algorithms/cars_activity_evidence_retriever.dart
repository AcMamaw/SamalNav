import 'cars_interest_activity_matcher.dart';

/// Raw activity data returned by an injected source. Nullable fields are
/// deliberate: malformed or unpublished rows must remain visible as
/// insufficient evidence rather than being silently discarded.
class CarsActivitySourceRecord {
  final String? activityIdentifier;
  final String? destinationIdentifier;
  final String? categoryCode;
  final bool? isActive;
  final bool? isPublished;

  const CarsActivitySourceRecord({
    required this.activityIdentifier,
    required this.destinationIdentifier,
    required this.categoryCode,
    required this.isActive,
    required this.isPublished,
  });
}

class CarsActivityEvidencePage {
  final List<CarsActivitySourceRecord> records;
  final bool hasMore;
  final String? nextPageToken;

  CarsActivityEvidencePage({
    required List<CarsActivitySourceRecord> records,
    required this.hasMore,
    required this.nextPageToken,
  }) : records = List.unmodifiable(records);
}

/// Data source contract for paging through one destination's activity set.
/// Implementations are injected; this package provides no database client.
abstract interface class CarsActivityEvidencePageSource {
  String get sourceReference;

  Future<CarsActivityEvidencePage> fetchPage({
    required String destinationIdentifier,
    required String? pageToken,
  });
}

enum CarsActivityEvidenceRetrievalStatus {
  complete,
  sourceUnavailable,
  pageFailed,
  invalidPagination,
}

enum CarsActivityEvidenceIssue {
  malformedRecord,
  duplicateActivityIdentifier,
  destinationRelationshipMismatch,
  activityStatusUnknown,
  publicationUnknown,
}

class CarsActivityEvidenceRetrievalResult {
  final CarsActivityEvidenceRetrievalStatus status;
  final CarsInterestActivityEvidence evidence;
  final String? failedPageToken;
  final Set<CarsActivityEvidenceIssue> issues;

  CarsActivityEvidenceRetrievalResult({
    required this.status,
    required this.evidence,
    required this.failedPageToken,
    required Set<CarsActivityEvidenceIssue> issues,
  }) : issues = Set.unmodifiable(issues);
}

/// Retrieves all pages for a candidate destination and converts the result to
/// the evidence contract consumed by [CarsInterestActivityMatcher].
///
/// A successful empty collection is complete only after a terminal page. Any
/// page failure or pagination protocol error retains already received records
/// and marks retrieval/pagination incomplete. No publication state is inferred
/// from active state.
class CarsActivityEvidenceRetriever {
  final CarsActivityEvidencePageSource source;
  final DateTime Function() _clock;

  CarsActivityEvidenceRetriever({
    required this.source,
    DateTime Function()? clock,
  }) : _clock = clock ?? _utcNow;

  Future<CarsActivityEvidenceRetrievalResult> retrieve({
    required String destinationIdentifier,
  }) async {
    final retrievedAt = _clock().toUtc();
    final sourceReference = source.sourceReference;
    final records = <CarsInterestActivityRecordEvidence>[];
    final issues = <CarsActivityEvidenceIssue>{};
    if (destinationIdentifier.trim().isEmpty ||
        sourceReference.trim().isEmpty) {
      return _result(
        status: CarsActivityEvidenceRetrievalStatus.sourceUnavailable,
        destinationIdentifier: destinationIdentifier,
        records: null,
        sourceReference: sourceReference,
        retrievedAt: retrievedAt,
        complete: false,
        paginationComplete: false,
        issues: issues,
      );
    }

    String? pageToken;
    final requestedTokens = <String>{};
    final activityIds = <String>{};
    while (true) {
      if (pageToken != null && !requestedTokens.add(pageToken)) {
        return _result(
          status: CarsActivityEvidenceRetrievalStatus.invalidPagination,
          destinationIdentifier: destinationIdentifier,
          records: records,
          sourceReference: sourceReference,
          retrievedAt: retrievedAt,
          complete: false,
          paginationComplete: false,
          issues: issues,
          failedPageToken: pageToken,
        );
      }

      late final CarsActivityEvidencePage page;
      try {
        page = await source.fetchPage(
          destinationIdentifier: destinationIdentifier,
          pageToken: pageToken,
        );
      } catch (_) {
        return _result(
          status: CarsActivityEvidenceRetrievalStatus.pageFailed,
          destinationIdentifier: destinationIdentifier,
          records: records,
          sourceReference: sourceReference,
          retrievedAt: retrievedAt,
          complete: false,
          paginationComplete: false,
          issues: issues,
          failedPageToken: pageToken,
        );
      }

      for (final raw in page.records) {
        final activityIdentifier = raw.activityIdentifier ?? '';
        final recordDestination = raw.destinationIdentifier ?? '';
        final categoryCode = raw.categoryCode ?? '';
        if (activityIdentifier.trim().isEmpty ||
            recordDestination.trim().isEmpty ||
            categoryCode.trim().isEmpty) {
          issues.add(CarsActivityEvidenceIssue.malformedRecord);
        }
        if (activityIdentifier.isNotEmpty &&
            !activityIds.add(activityIdentifier)) {
          issues.add(CarsActivityEvidenceIssue.duplicateActivityIdentifier);
        }
        if (recordDestination != destinationIdentifier) {
          issues.add(CarsActivityEvidenceIssue.destinationRelationshipMismatch);
        }
        if (raw.isActive == null) {
          issues.add(CarsActivityEvidenceIssue.activityStatusUnknown);
        }
        if (raw.isPublished == null) {
          issues.add(CarsActivityEvidenceIssue.publicationUnknown);
        }
        records.add(
          CarsInterestActivityRecordEvidence(
            activityIdentifier: activityIdentifier,
            destinationIdentifier: recordDestination,
            categoryIdentifier: categoryCode,
            isActive: raw.isActive,
            isPublished: raw.isPublished,
          ),
        );
      }

      if (!page.hasMore) {
        if (page.nextPageToken != null) {
          return _result(
            status: CarsActivityEvidenceRetrievalStatus.invalidPagination,
            destinationIdentifier: destinationIdentifier,
            records: records,
            sourceReference: sourceReference,
            retrievedAt: retrievedAt,
            complete: false,
            paginationComplete: false,
            issues: issues,
            failedPageToken: page.nextPageToken,
          );
        }
        return _result(
          status: CarsActivityEvidenceRetrievalStatus.complete,
          destinationIdentifier: destinationIdentifier,
          records: records,
          sourceReference: sourceReference,
          retrievedAt: retrievedAt,
          complete: true,
          paginationComplete: true,
          issues: issues,
        );
      }

      final nextPageToken = page.nextPageToken;
      if (nextPageToken == null || nextPageToken.trim().isEmpty) {
        return _result(
          status: CarsActivityEvidenceRetrievalStatus.invalidPagination,
          destinationIdentifier: destinationIdentifier,
          records: records,
          sourceReference: sourceReference,
          retrievedAt: retrievedAt,
          complete: false,
          paginationComplete: false,
          issues: issues,
        );
      }
      if (requestedTokens.contains(nextPageToken)) {
        return _result(
          status: CarsActivityEvidenceRetrievalStatus.invalidPagination,
          destinationIdentifier: destinationIdentifier,
          records: records,
          sourceReference: sourceReference,
          retrievedAt: retrievedAt,
          complete: false,
          paginationComplete: false,
          issues: issues,
          failedPageToken: nextPageToken,
        );
      }
      pageToken = nextPageToken;
    }
  }

  CarsActivityEvidenceRetrievalResult _result({
    required CarsActivityEvidenceRetrievalStatus status,
    required String destinationIdentifier,
    required List<CarsInterestActivityRecordEvidence>? records,
    required String sourceReference,
    required DateTime retrievedAt,
    required bool complete,
    required bool paginationComplete,
    required Set<CarsActivityEvidenceIssue> issues,
    String? failedPageToken,
  }) => CarsActivityEvidenceRetrievalResult(
    status: status,
    evidence: CarsInterestActivityEvidence(
      destinationIdentifier: destinationIdentifier,
      records: records,
      sourceReference: sourceReference,
      retrievedAt: retrievedAt,
      retrievalComplete: complete,
      paginationComplete: paginationComplete,
    ),
    failedPageToken: failedPageToken,
    issues: issues,
  );

  static DateTime _utcNow() => DateTime.now().toUtc();
}
