public with sharing class RiskEvaluator {
  public static final String NOT_EVALUATED = 'Not Evaluated';
  public static final String ON_TRACK = 'On Track';
  public static final String AT_RISK = 'At Risk';

  public class Result {
    public String status { get; private set; }
    public Decimal expectedEnrolled { get; private set; }

    private Result(String status, Decimal expectedEnrolled) {
      this.status = status;
      this.expectedEnrolled = expectedEnrolled;
    }
  }

  // Missing dates or counts, negative counts, and invalid configuration
  // produce Not Evaluated. Zero counts and threshold endpoints are valid.
  public static Result evaluate(
    Date activationDate,
    Date enrollmentEndDate,
    Decimal target,
    Decimal enrolled,
    Date asOfDate,
    Decimal thresholdPercent,
    Integer minimumDaysActive
  ) {
    if (
      activationDate == null ||
      asOfDate == null ||
      asOfDate < activationDate ||
      minimumDaysActive == null ||
      minimumDaysActive < 0
    ) {
      return new Result(NOT_EVALUATED, 0.00);
    }

    Integer daysActive = activationDate.daysBetween(asOfDate);
    if (
      daysActive < minimumDaysActive ||
      enrollmentEndDate == null ||
      target == null ||
      target < 0 ||
      enrolled == null ||
      enrolled < 0 ||
      thresholdPercent == null ||
      thresholdPercent < 0 ||
      thresholdPercent > 100
    ) {
      return new Result(NOT_EVALUATED, 0.00);
    }

    Integer windowDays = activationDate.daysBetween(enrollmentEndDate);
    Decimal expectedNumerator = target;
    Decimal expectedDenominator = 1;
    if (windowDays > 0 && daysActive < windowDays) {
      expectedNumerator = target * daysActive;
      expectedDenominator = windowDays;
    }

    // Cross-multiply by the positive denominator to preserve exact boundaries.
    Boolean isAtRisk =
      enrolled * expectedDenominator * 100 <
      expectedNumerator * thresholdPercent;
    Decimal expectedEnrolled = expectedNumerator.divide(
      expectedDenominator,
      2,
      System.RoundingMode.HALF_UP
    );
    return new Result(isAtRisk ? AT_RISK : ON_TRACK, expectedEnrolled);
  }
}
