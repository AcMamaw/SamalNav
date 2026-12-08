import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/algorithms/cars_budget_assessment.dart';
import 'package:samal_nav/algorithms/cars_provisional_budget_compatibility_scorer.dart';
import 'package:samal_nav/models/cars_models.dart';
import 'package:samal_nav/models/itinerary_draft.dart';

void main() {
  const scorer = CarsProvisionalBudgetCompatibilityScorer();
  final now = DateTime.utc(2026, 11, 28, 4);

  TripConfiguration trip({
    int? groupSize = 2,
    int children = 0,
    int elders = 0,
    String? currency = 'PHP',
  }) => TripConfiguration(
    durationDays: 2,
    availableHoursPerDay: 8,
    budgetMaximum: 1000,
    budgetBasis: BudgetBasis.totalGroup,
    currency: currency,
    totalGroupSize: groupSize,
    childrenCount: children,
    eldersCount: elders,
  );

  BudgetCostItem cost({
    String id = 'entrance-1',
    BudgetCostComponent component = BudgetCostComponent.entrance,
    double? amount = 120,
    String? currency = 'PHP',
    BudgetPricingUnit? unit = BudgetPricingUnit.perGroup,
    double? quantity,
    BudgetPriceVerification verification = BudgetPriceVerification.verified,
    String? source = 'tourism-office-price-list',
    DateTime? retrievedAt,
    DateTime? freshUntil,
    String? coveredByPackageId,
    Set<BudgetCostComponent> includedComponents = const {},
    bool? mandatory = true,
  }) => BudgetCostItem(
    id: id,
    component: component,
    amount: amount,
    currency: currency,
    pricingUnit: unit,
    verification: verification,
    source: source,
    retrievedAt: retrievedAt ?? now.subtract(const Duration(days: 1)),
    freshUntil: freshUntil ?? now.add(const Duration(days: 1)),
    quantity: quantity,
    coveredByPackageId: coveredByPackageId,
    includedComponents: includedComponents,
    mandatory: mandatory,
  );

  Map<BudgetCostComponent, BudgetComponentCoverage> coverage({
    Set<BudgetCostComponent> incomplete = const {},
    Set<BudgetCostComponent> complete = const {BudgetCostComponent.entrance},
  }) => {
    for (final component in [
      BudgetCostComponent.entrance,
      BudgetCostComponent.activity,
      BudgetCostComponent.transport,
      BudgetCostComponent.food,
      BudgetCostComponent.accommodation,
    ])
      component: BudgetComponentCoverage(
        disposition: incomplete.contains(component)
            ? BudgetComponentDisposition.incomplete
            : complete.contains(component)
            ? BudgetComponentDisposition.complete
            : BudgetComponentDisposition.notRequired,
        verified: true,
        source: 'tourist-cost-review',
        retrievedAt: now.subtract(const Duration(days: 1)),
        freshUntil: now.add(const Duration(days: 1)),
      ),
  };

  CarsProvisionalBudgetCompatibilityScore score({
    double? budget = 100,
    TripConfiguration? tripInput,
    List<BudgetCostItem>? costs,
    Map<BudgetCostComponent, BudgetComponentCoverage>? coverageInput,
    bool verifiedFreeEvidence = false,
  }) => scorer.score(
    trip: tripInput ?? trip(),
    perPersonDestinationVisitBudget: budget,
    costs: costs ?? [cost()],
    coverage: coverageInput ?? coverage(),
    assessedAt: now,
    verifiedFreeEvidence: verifiedFreeEvidence,
  );

  test('verified free destination scores 1.0 and preserves provenance', () {
    final retrievedAt = now.subtract(const Duration(hours: 2));
    final result = score(
      budget: 0,
      costs: [cost(amount: 0, retrievedAt: retrievedAt)],
      verifiedFreeEvidence: true,
    );

    expect(result.status, CarsBudgetCompatibilityScoreStatus.scored);
    expect(result.score, 1);
    expect(CarsScoreContract.accepts(result.score!), isTrue);
    expect(result.isProvisional, isTrue);
    expect(result.evidence!.perPersonDestinationVisitBudget, 0);
    expect(result.evidence!.costs.single.source, 'tourism-office-price-list');
    expect(result.evidence!.costs.single.retrievedAt, retrievedAt);
    expect(result.assessment.currency, 'PHP');
  });

  test('budget equal to per-person cost scores 1.0', () {
    final result = score(budget: 60, costs: [cost(amount: 120)]);

    expect(result.score, 1);
    expect(result.assessment.totalCost, 120);
    expect(result.assessment.groupSize, 2);
  });

  test('budget below per-person cost produces the approved fraction', () {
    final result = score(budget: 30, costs: [cost(amount: 120)]);

    expect(result.status, CarsBudgetCompatibilityScoreStatus.scored);
    expect(result.score, 0.5);
    expect(result.assessment.status, BudgetAssessmentStatus.overBudget);
    expect(CarsScoreContract.accepts(result.score!), isTrue);
  });

  test('budget above per-person cost is capped at 1.0', () {
    final result = score(budget: 100, costs: [cost(amount: 120)]);

    expect(result.score, 1);
    expect(CarsScoreContract.accepts(result.score!), isTrue);
  });

  test('a genuine zero score remains distinct from missing evidence', () {
    final zeroScore = score(budget: 0, costs: [cost(amount: 120)]);
    final missingCost = score(costs: const []);

    expect(zeroScore.status, CarsBudgetCompatibilityScoreStatus.scored);
    expect(zeroScore.score, 0);
    expect(CarsScoreContract.accepts(zeroScore.score!), isTrue);
    expect(
      missingCost.status,
      CarsBudgetCompatibilityScoreStatus.incompleteCostEvidence,
    );
    expect(missingCost.score, isNull);
  });

  test('missing destination-visit budget produces no score', () {
    final result = score(budget: null);

    expect(result.status, CarsBudgetCompatibilityScoreStatus.missingBudget);
    expect(result.score, isNull);
  });

  test('negative and non-finite destination budgets are rejected', () {
    for (final budget in [-1.0, double.nan, double.infinity]) {
      final result = score(budget: budget);

      expect(result.status, CarsBudgetCompatibilityScoreStatus.invalidEvidence);
      expect(result.score, isNull);
    }
  });

  test('missing cost rows are incomplete, never treated as free', () {
    final result = score(costs: const []);

    expect(
      result.status,
      CarsBudgetCompatibilityScoreStatus.incompleteCostEvidence,
    );
    expect(result.score, isNull);
    expect(result.reasons, isNotEmpty);
  });

  test(
    'missing mandatory classification is insufficient and optional charges are excluded',
    () {
      final unclassified = score(costs: [cost(mandatory: null)]);
      final optionalOnly = score(
        costs: [cost(mandatory: false)],
        coverageInput: coverage(complete: const {}),
      );

      expect(
        unclassified.status,
        CarsBudgetCompatibilityScoreStatus.incompleteCostEvidence,
      );
      expect(unclassified.score, isNull);
      expect(
        optionalOnly.status,
        isNot(CarsBudgetCompatibilityScoreStatus.scored),
      );
      expect(optionalOnly.score, isNull);
    },
  );

  test('unverified cost is rejected with its assessor reason', () {
    final result = score(
      costs: [cost(verification: BudgetPriceVerification.unverified)],
    );

    expect(
      result.status,
      CarsBudgetCompatibilityScoreStatus.unverifiedCostEvidence,
    );
    expect(result.reasons.join(' '), contains('not verified'));
  });

  test('stale cost evidence is rejected with its assessor reason', () {
    final result = score(costs: [cost(freshUntil: now)]);

    expect(result.status, CarsBudgetCompatibilityScoreStatus.staleCostEvidence);
    expect(result.reasons.join(' '), contains('expired'));
  });

  test('non-PHP destination cost evidence is rejected without conversion', () {
    final result = score(costs: [cost(currency: 'USD')]);

    expect(
      result.status,
      CarsBudgetCompatibilityScoreStatus.unsupportedCurrency,
    );
    expect(result.score, isNull);
    expect(result.reasons.join(' '), contains('only PHP is supported'));
  });

  test(
    'only destination cost scope affects evidence qualification and score',
    () {
      final result = score(
        budget: 20,
        costs: [
          cost(amount: 80),
          cost(
            id: 'optional-transport',
            component: BudgetCostComponent.transport,
            amount: 999,
            currency: 'USD',
          ),
        ],
        coverageInput: coverage(incomplete: {BudgetCostComponent.transport}),
      );

      expect(result.status, CarsBudgetCompatibilityScoreStatus.scored);
      expect(result.score, 0.5);
      expect(result.assessment.totalCost, 80);
      expect(result.evidence!.costs.map((item) => item.id), ['entrance-1']);
      expect(
        result.assessment.costBreakdown.containsKey(
          BudgetCostComponent.transport,
        ),
        isFalse,
      );
    },
  );

  test(
    'mixed-scope packages cannot add transport cost to destination scores',
    () {
      final result = score(
        budget: 20,
        costs: [
          cost(amount: 80),
          cost(
            id: 'mixed-package',
            component: BudgetCostComponent.packageBundle,
            amount: 500,
            includedComponents: {
              BudgetCostComponent.entrance,
              BudgetCostComponent.transport,
            },
          ),
        ],
        coverageInput: coverage(incomplete: {BudgetCostComponent.transport}),
      );

      expect(result.status, CarsBudgetCompatibilityScoreStatus.scored);
      expect(result.score, 0.5);
      expect(result.assessment.totalCost, 80);
      expect(result.evidence!.costs.map((item) => item.id), ['entrance-1']);
    },
  );

  test('incomplete required destination coverage cannot be scored', () {
    final result = score(
      coverageInput: coverage(incomplete: {BudgetCostComponent.activity}),
    );

    expect(
      result.status,
      CarsBudgetCompatibilityScoreStatus.incompleteCostEvidence,
    );
    expect(
      result.reasons.join(' '),
      contains('activity costs are unavailable'),
    );
  });

  test('negative and non-finite cost amounts are invalid, not zero', () {
    final negative = score(costs: [cost(amount: -1)]);
    final infinite = score(costs: [cost(amount: double.infinity)]);
    final notFinite = score(costs: [cost(amount: double.nan)]);

    for (final result in [negative, infinite, notFinite]) {
      expect(result.status, CarsBudgetCompatibilityScoreStatus.invalidEvidence);
      expect(result.score, isNull);
    }
  });

  test('ambiguous units and missing package quantities are not comparable', () {
    final ambiguous = score(costs: [cost(unit: BudgetPricingUnit.other)]);
    final noQuantity = score(
      costs: [cost(unit: BudgetPricingUnit.perRoom, quantity: null)],
    );
    final invalidPackage = score(
      costs: [
        cost(
          id: 'destination-package',
          component: BudgetCostComponent.packageBundle,
          unit: BudgetPricingUnit.perRoom,
          quantity: null,
          includedComponents: {BudgetCostComponent.entrance},
        ),
        cost(
          id: 'entrance-included',
          amount: 40,
          coveredByPackageId: 'destination-package',
        ),
      ],
    );

    for (final result in [ambiguous, noQuantity, invalidPackage]) {
      expect(
        result.status,
        CarsBudgetCompatibilityScoreStatus.incompleteCostEvidence,
      );
      expect(result.score, isNull);
    }
  });

  test('group package price is divided per person only with valid terms', () {
    final result = score(
      budget: 60,
      costs: [
        cost(
          id: 'destination-package',
          component: BudgetCostComponent.packageBundle,
          amount: 120,
          includedComponents: {
            BudgetCostComponent.entrance,
            BudgetCostComponent.activity,
          },
        ),
        cost(
          id: 'entrance-included',
          amount: 40,
          coveredByPackageId: 'destination-package',
        ),
        cost(
          id: 'activity-included',
          component: BudgetCostComponent.activity,
          amount: 20,
          coveredByPackageId: 'destination-package',
        ),
      ],
      coverageInput: coverage(
        complete: {BudgetCostComponent.entrance, BudgetCostComponent.activity},
      ),
    );

    expect(result.status, CarsBudgetCompatibilityScoreStatus.scored);
    expect(result.score, 1);
    expect(result.assessment.totalCost, 120);
    expect(
      result.assessment.costBreakdown[BudgetCostComponent.packageBundle],
      120,
    );
  });

  test(
    'a positive adult price with no adults is not proof of a free visit',
    () {
      final result = score(
        tripInput: trip(groupSize: 2, children: 2),
        costs: [cost(amount: 50, unit: BudgetPricingUnit.perAdult)],
      );

      expect(
        result.status,
        CarsBudgetCompatibilityScoreStatus.incompleteCostEvidence,
      );
      expect(result.score, isNull);
      expect(result.reasons.join(' '), contains('zero-price cost item'));
    },
  );

  test('per-person budget requires a complete group composition', () {
    final result = score(tripInput: trip(groupSize: null));

    expect(
      result.status,
      CarsBudgetCompatibilityScoreStatus.incompleteCostEvidence,
    );
    expect(result.score, isNull);
    expect(
      result.reasons.join(' '),
      contains('complete adult, child, and elder group composition'),
    );
  });
}
