import 'dart:math' as math;

import '../models/cars_models.dart';
import '../models/itinerary_draft.dart';
import 'cars_budget_assessment.dart';

enum CarsBudgetCompatibilityScoreStatus {
  scored,
  missingBudget,
  unsupportedCurrency,
  incompatibleCurrency,
  invalidEvidence,
  staleCostEvidence,
  unverifiedCostEvidence,
  incompleteCostEvidence,
}

/// Evidence retained with the provisional per-person budget score.
class CarsBudgetCompatibilityEvidence {
  final TripConfiguration trip;
  final double? perPersonDestinationVisitBudget;
  final List<BudgetCostItem> costs;
  final Map<BudgetCostComponent, BudgetComponentCoverage> componentCoverage;
  final CarsBudgetAssessment assessment;
  final bool verifiedFreeEvidence;

  CarsBudgetCompatibilityEvidence({
    required this.trip,
    required this.perPersonDestinationVisitBudget,
    required List<BudgetCostItem> costs,
    required Map<BudgetCostComponent, BudgetComponentCoverage>
    componentCoverage,
    required this.assessment,
    required this.verifiedFreeEvidence,
  }) : costs = List.unmodifiable(costs),
       componentCoverage = Map.unmodifiable(componentCoverage);
}

class CarsProvisionalBudgetCompatibilityScore {
  final CarsBudgetCompatibilityScoreStatus status;
  final double? score;
  final CarsBudgetAssessment assessment;
  final List<String> reasons;
  final CarsBudgetCompatibilityEvidence? evidence;
  final String? policyId;

  CarsProvisionalBudgetCompatibilityScore({
    required this.status,
    required this.score,
    required this.assessment,
    required List<String> reasons,
    required this.evidence,
    required this.policyId,
  }) : reasons = List.unmodifiable(reasons);

  bool get isProvisional => true;
}

/// Provisional scorer over verified destination-visit cost evidence.
class CarsProvisionalBudgetCompatibilityScorer {
  static const String policyId = 'provisional-budget-per-person-ratio-v1';
  static const String _currency = 'PHP';
  static const Set<BudgetCostComponent> _destinationFeeComponents = {
    BudgetCostComponent.entrance,
    BudgetCostComponent.activity,
  };
  static const Set<BudgetCostComponent> _destinationCostComponents = {
    BudgetCostComponent.entrance,
    BudgetCostComponent.activity,
    BudgetCostComponent.packageBundle,
  };

  final CarsBudgetAssessmentService _assessmentService;

  const CarsProvisionalBudgetCompatibilityScorer({
    CarsBudgetAssessmentService assessmentService =
        const CarsBudgetAssessmentService(),
  }) : _assessmentService = assessmentService;

  CarsProvisionalBudgetCompatibilityScore score({
    required TripConfiguration trip,
    required double? perPersonDestinationVisitBudget,
    required List<BudgetCostItem> costs,
    required Map<BudgetCostComponent, BudgetComponentCoverage> coverage,
    required DateTime assessedAt,
    bool verifiedFreeEvidence = false,
  }) {
    final destinationRelevant = costs.where(
      (item) =>
          _destinationCostComponents.contains(item.component) &&
          item.coveredByPackageId == null,
    );
    if (destinationRelevant.any((item) => item.mandatory == null)) {
      final incompleteAssessment = _assessmentService.assess(
        trip: _budgetAssessmentTrip(trip, perPersonDestinationVisitBudget),
        costs: const [],
        coverage: coverage,
        now: assessedAt,
        componentsToAssess: _destinationCostComponents,
      );
      return _result(
        CarsBudgetCompatibilityScoreStatus.incompleteCostEvidence,
        incompleteAssessment,
        const ['Mandatory or optional status is missing for a visit cost.'],
      );
    }
    final destinationCosts = costs
        .where(
          (item) =>
              item.mandatory == true &&
                  _destinationFeeComponents.contains(item.component) ||
              item.mandatory == true &&
                  (item.component == BudgetCostComponent.packageBundle &&
                      item.includedComponents.isNotEmpty &&
                      item.includedComponents.every(
                        _destinationFeeComponents.contains,
                      )),
        )
        .toList();
    final assessment = _assessmentService.assess(
      trip: _budgetAssessmentTrip(trip, perPersonDestinationVisitBudget),
      costs: destinationCosts,
      coverage: coverage,
      now: assessedAt,
      componentsToAssess: _destinationCostComponents,
    );

    if (perPersonDestinationVisitBudget == null) {
      return _result(
        CarsBudgetCompatibilityScoreStatus.missingBudget,
        assessment,
        const ['A per-person destination-visit budget was not supplied.'],
      );
    }
    if (!perPersonDestinationVisitBudget.isFinite ||
        perPersonDestinationVisitBudget < 0) {
      return _result(
        CarsBudgetCompatibilityScoreStatus.invalidEvidence,
        assessment,
        const [
          'Per-person destination-visit budget must be finite and nonnegative.',
        ],
      );
    }

    BudgetCostItem? foreignCurrencyItem;
    for (final item in destinationCosts) {
      final itemCurrency = _normalizeCurrency(item.currency);
      if (itemCurrency != null && itemCurrency != _currency) {
        foreignCurrencyItem = item;
        break;
      }
    }
    if (foreignCurrencyItem != null) {
      final itemCurrency = _normalizeCurrency(foreignCurrencyItem.currency)!;
      return _result(
        CarsBudgetCompatibilityScoreStatus.unsupportedCurrency,
        assessment,
        [
          'Cost item ${foreignCurrencyItem.id} uses $itemCurrency; only $_currency is supported and no conversion is configured.',
        ],
      );
    }

    if (assessment.status == BudgetAssessmentStatus.insufficientData) {
      return _result(
        _classifyIncompleteAssessment(assessment.missingInformation),
        assessment,
        assessment.missingInformation,
      );
    }

    final evidence = CarsBudgetCompatibilityEvidence(
      trip: trip,
      perPersonDestinationVisitBudget: perPersonDestinationVisitBudget,
      costs: destinationCosts,
      componentCoverage: coverage,
      assessment: assessment,
      verifiedFreeEvidence: verifiedFreeEvidence,
    );
    final totalCost = assessment.totalCost;
    final groupSize = assessment.groupSize;
    if (totalCost == null ||
        !totalCost.isFinite ||
        totalCost < 0 ||
        groupSize == null ||
        groupSize <= 0) {
      return _result(
        CarsBudgetCompatibilityScoreStatus.invalidEvidence,
        assessment,
        const ['Assessed destination cost or group size is invalid.'],
        evidence: evidence,
      );
    }

    if (totalCost == 0 &&
        (!evidence.verifiedFreeEvidence ||
            !destinationCosts.any(
              (item) => item.amount == 0 && item.coveredByPackageId == null,
            ))) {
      return _result(
        CarsBudgetCompatibilityScoreStatus.incompleteCostEvidence,
        assessment,
        const [
          'A zero total requires a verified zero-price cost item; zero derived only from a pricing-unit multiplier is insufficient.',
        ],
        evidence: evidence,
      );
    }

    final perPersonCost = totalCost / groupSize;
    if (!perPersonCost.isFinite || perPersonCost < 0) {
      return _result(
        CarsBudgetCompatibilityScoreStatus.invalidEvidence,
        assessment,
        const ['Per-person destination cost must be finite and nonnegative.'],
        evidence: evidence,
      );
    }

    final value = perPersonCost == 0
        ? 1.0
        : math
              .min(1.0, perPersonDestinationVisitBudget / perPersonCost)
              .toDouble();
    if (!CarsScoreContract.accepts(value)) {
      return _result(
        CarsBudgetCompatibilityScoreStatus.invalidEvidence,
        assessment,
        const ['The calculated score is outside the shared 0-1 contract.'],
        evidence: evidence,
      );
    }

    return _result(
      CarsBudgetCompatibilityScoreStatus.scored,
      assessment,
      const [],
      evidence: evidence,
      score: value,
    );
  }

  TripConfiguration _budgetAssessmentTrip(
    TripConfiguration trip,
    double? perPersonBudget,
  ) => TripConfiguration(
    durationDays: trip.durationDays,
    availableHoursPerDay: trip.availableHoursPerDay,
    budgetMaximum: perPersonBudget,
    budgetBasis: BudgetBasis.perPerson,
    currency: _currency,
    totalGroupSize: trip.totalGroupSize,
    childrenCount: trip.childrenCount,
    eldersCount: trip.eldersCount,
  );

  CarsBudgetCompatibilityScoreStatus _classifyIncompleteAssessment(
    List<String> reasons,
  ) {
    final text = reasons.join(' ').toLowerCase();
    if (text.contains('expired') || text.contains('freshness')) {
      return CarsBudgetCompatibilityScoreStatus.staleCostEvidence;
    }
    if (text.contains('not verified') || text.contains('unverified')) {
      return CarsBudgetCompatibilityScoreStatus.unverifiedCostEvidence;
    }
    if (text.contains('no valid amount') ||
        text.contains('invalid') ||
        text.contains('must be finite')) {
      return CarsBudgetCompatibilityScoreStatus.invalidEvidence;
    }
    return CarsBudgetCompatibilityScoreStatus.incompleteCostEvidence;
  }

  CarsProvisionalBudgetCompatibilityScore _result(
    CarsBudgetCompatibilityScoreStatus status,
    CarsBudgetAssessment assessment,
    List<String> reasons, {
    CarsBudgetCompatibilityEvidence? evidence,
    String? policyId,
    double? score,
  }) => CarsProvisionalBudgetCompatibilityScore(
    status: status,
    score: score,
    assessment: assessment,
    reasons: reasons,
    evidence: evidence,
    policyId: policyId ?? CarsProvisionalBudgetCompatibilityScorer.policyId,
  );

  String? _normalizeCurrency(String? currency) {
    final normalized = currency?.trim().toUpperCase();
    return normalized == null || normalized.isEmpty ? null : normalized;
  }
}
