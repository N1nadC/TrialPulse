public class ParticipantCreationOutcome {
  @AuraEnabled
  public Boolean success { get; set; }
  @AuraEnabled
  public Id participantId { get; set; }
  @AuraEnabled
  public List<String> messages { get; private set; }
  @AuraEnabled
  public Map<String, String> fieldMessages { get; private set; }
  public ParticipantCreationOutcome() {
    success = false;
    messages = new List<String>();
    fieldMessages = new Map<String, String>();
  }
}
