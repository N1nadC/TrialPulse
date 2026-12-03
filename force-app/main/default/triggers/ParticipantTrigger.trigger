trigger ParticipantTrigger on Participant__c(
  before insert,
  before update,
  after undelete
) {
  ParticipantTriggerHandler.run(
    Trigger.operationType,
    Trigger.new,
    Trigger.oldMap
  );
}
