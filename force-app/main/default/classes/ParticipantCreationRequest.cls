public class ParticipantCreationRequest {
  @AuraEnabled
  public String siteId { get; set; }
  @AuraEnabled
  public String status { get; set; }
  @AuraEnabled
  public Date screeningDate { get; set; }
  @AuraEnabled
  public Date consentDate { get; set; }
  @AuraEnabled
  public String ageBand { get; set; }
  @AuraEnabled
  public String screenFailReason { get; set; }
}
