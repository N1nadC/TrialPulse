public class SiteDashboardRow {
  @AuraEnabled
  public Id siteId { get; private set; }
  @AuraEnabled
  public String siteName { get; private set; }
  @AuraEnabled
  public String siteCode { get; private set; }
  @AuraEnabled
  public Id trialId { get; private set; }
  @AuraEnabled
  public Decimal enrollmentTarget { get; private set; }
  @AuraEnabled
  public Decimal enrolledCount { get; private set; }
  @AuraEnabled
  public Decimal enrollmentPercentage { get; private set; }
  @AuraEnabled
  public String riskStatus { get; private set; }
  @AuraEnabled
  public Decimal expectedEnrollment { get; private set; }
  @AuraEnabled
  public Datetime riskEvaluatedOn { get; private set; }
  @AuraEnabled
  public Integer openDeviationCount { get; private set; }
  public SiteDashboardRow(Site__c site, Integer openDeviationCount) {
    siteId = site.Id;
    siteName = site.Name;
    siteCode = site.Site_Code__c;
    trialId = site.Trial__c;
    enrollmentTarget = site.Enrollment_Target__c;
    enrolledCount = site.Enrolled_Count__c;
    enrollmentPercentage = site.Enrollment_Pct__c;
    riskStatus = site.Risk_Status__c;
    expectedEnrollment = site.Expected_Enrolled__c;
    riskEvaluatedOn = site.Risk_Evaluated_On__c;
    this.openDeviationCount = openDeviationCount;
  }
}
