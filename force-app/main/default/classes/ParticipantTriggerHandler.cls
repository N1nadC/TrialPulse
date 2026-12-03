public with sharing class ParticipantTriggerHandler {
  // Dispatches participant trigger operations to their handlers.
  public static void run(
    System.TriggerOperation operationType,
    List<Participant__c> newRecords,
    Map<Id, Participant__c> oldMap
  ) {
    if (operationType == null || newRecords == null || newRecords.isEmpty()) {
      return;
    }

    switch on operationType {
      when BEFORE_INSERT {
        beforeInsert(newRecords);
      }
      when BEFORE_UPDATE {
        beforeUpdate(newRecords, oldMap);
      }
      when AFTER_UNDELETE {
        afterUndelete(newRecords);
      }
      when else {
        throw new IllegalArgumentException(
          'Unsupported participant trigger operation.'
        );
      }
    }
  }

  // Dispatches new participants to before-insert services.
  private static void beforeInsert(List<Participant__c> newRecords) {
    ParticipantStatusService.deriveEnrollmentFields(newRecords);

    EnrollmentCapService.enforceCap(
      System.TriggerOperation.BEFORE_INSERT,
      newRecords,
      null
    );
  }

  // Dispatches participant updates to before-update services.
  private static void beforeUpdate(
    List<Participant__c> newRecords,
    Map<Id, Participant__c> oldMap
  ) {
    ParticipantStatusService.deriveEnrollmentFields(newRecords);

    ParticipantStatusService.validateTransitions(newRecords, oldMap);

    EnrollmentCapService.enforceCap(
      System.TriggerOperation.BEFORE_UPDATE,
      newRecords,
      oldMap
    );
  }

  // Dispatches restored participants to enrollment cap validation.
  private static void afterUndelete(List<Participant__c> newRecords) {
    EnrollmentCapService.enforceCap(
      System.TriggerOperation.AFTER_UNDELETE,
      newRecords,
      null
    );
  }
}
