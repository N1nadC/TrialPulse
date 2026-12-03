public with sharing class SiteRiskService {
  public class PreparedUpdate {
    public Site__c siteUpdate { get; private set; }
    public String previousStatus { get; private set; }
    public Site_Risk_Alert__e alert { get; private set; }

    private PreparedUpdate(
      Site__c siteUpdate,
      String previousStatus,
      Site_Risk_Alert__e alert
    ) {
      this.siteUpdate = siteUpdate;
      this.previousStatus = previousStatus;
      this.alert = alert;
    }
  }

  // The caller supplies fields read with its intended access mode, including
  // Trial__r.Enrollment_End_Date__c, and owns any subsequent persistence.
  // Each output occupies the same index as its input site.
  public static List<PreparedUpdate> prepareUpdates(
    List<Site__c> sites,
    Decimal thresholdPercent,
    Integer minimumDaysActive,
    Date asOfDate,
    Datetime evaluatedOn
  ) {
    List<PreparedUpdate> prepared = new List<PreparedUpdate>();
    for (Site__c site : sites) {
      Date enrollmentEndDate = site.Trial__r?.Enrollment_End_Date__c;
      RiskEvaluator.Result evaluation = RiskEvaluator.evaluate(
        site.Activation_Date__c,
        enrollmentEndDate,
        site.Enrollment_Target__c,
        site.Enrolled_Count__c,
        asOfDate,
        thresholdPercent,
        minimumDaysActive
      );
      Site__c siteUpdate = new Site__c(
        Id = site.Id,
        Risk_Status__c = evaluation.status,
        Expected_Enrolled__c = evaluation.expectedEnrolled,
        Risk_Evaluated_On__c = evaluatedOn
      );
      String previousStatus = site.Risk_Status__c;
      Site_Risk_Alert__e alert;
      if (
        evaluation.status == RiskEvaluator.AT_RISK &&
        (previousStatus == RiskEvaluator.ON_TRACK ||
        previousStatus == RiskEvaluator.NOT_EVALUATED)
      ) {
        alert = new Site_Risk_Alert__e(
          Site_Id__c = String.valueOf(site.Id),
          Site_Code__c = site.Site_Code__c,
          Site_Name__c = site.Name,
          Previous_Status__c = previousStatus,
          New_Status__c = evaluation.status,
          Enrolled_Count__c = site.Enrolled_Count__c,
          Expected_Enrolled__c = evaluation.expectedEnrolled,
          Evaluated_On__c = evaluatedOn
        );
      }
      prepared.add(new PreparedUpdate(siteUpdate, previousStatus, alert));
    }
    return prepared;
  }
}
