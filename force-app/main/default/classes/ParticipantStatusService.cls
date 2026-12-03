public with sharing class ParticipantStatusService {
  private static final String ENROLLED_STATUS = 'Enrolled';

  private static final Set<String> ENROLLMENT_STATUSES = new Set<String>{
    ENROLLED_STATUS,
    'Withdrawn',
    'Completed'
  };

  // Derives enrollment flags and defaults missing enrollment dates.
  public static void deriveEnrollmentFields(List<Participant__c> participants) {
    if (participants == null || participants.isEmpty()) {
      return;
    }

    for (Participant__c participant : participants) {
      participant.Counts_Toward_Enrollment__c = ENROLLMENT_STATUSES.contains(
        participant.Status__c
      );

      if (
        participant.Status__c == ENROLLED_STATUS &&
        participant.Enrollment_Date__c == null
      ) {
        participant.Enrollment_Date__c = Date.today();
      }
    }
  }

  public static final String INVALID_TRANSITION_MESSAGE = 'Status cannot change from {0} to {1}';

  private static Map<String, Set<String>> cachedTransitions;

  // Loads permitted status transitions once per transaction.
  private static Map<String, Set<String>> getAllowedTransitions() {
    if (cachedTransitions == null) {
      cachedTransitions = new Map<String, Set<String>>();

      for (
        Status_Transition__mdt transition : Status_Transition__mdt.getAll()
          .values()
      ) {
        String fromStatus = transition.From_Status__c;
        String toStatus = transition.To_Status__c;

        if (String.isBlank(fromStatus) || String.isBlank(toStatus)) {
          continue;
        }

        if (!cachedTransitions.containsKey(fromStatus)) {
          cachedTransitions.put(fromStatus, new Set<String>());
        }

        cachedTransitions.get(fromStatus).add(toStatus);
      }
    }

    return cachedTransitions;
  }

  // Validates changed statuses against configured transitions.
  public static void validateTransitions(
    List<Participant__c> participants,
    Map<Id, Participant__c> oldMap
  ) {
    if (participants == null || participants.isEmpty()) {
      return;
    }

    validateTransitions(participants, oldMap, getAllowedTransitions());
  }

  // Allows isolated tests to supply their own transition rules.
  @TestVisible
  private static void validateTransitions(
    List<Participant__c> participants,
    Map<Id, Participant__c> oldMap,
    Map<String, Set<String>> allowedTransitions
  ) {
    if (participants == null || participants.isEmpty()) {
      return;
    }

    if (oldMap == null || allowedTransitions == null) {
      throw new IllegalArgumentException(
        'Transition validation requires previous records and rules.'
      );
    }

    for (Participant__c participant : participants) {
      Participant__c oldParticipant = oldMap.get(participant.Id);

      if (oldParticipant == null) {
        throw new IllegalArgumentException(
          'Previous participant record is missing.'
        );
      }

      String oldStatus = oldParticipant.Status__c;
      String newStatus = participant.Status__c;

      if (oldStatus == newStatus) {
        continue;
      }

      Set<String> allowedStatuses = allowedTransitions.get(oldStatus);

      if (allowedStatuses == null || !allowedStatuses.contains(newStatus)) {
        participant.Status__c.addError(
          String.format(
            INVALID_TRANSITION_MESSAGE,
            new List<String>{ oldStatus, newStatus }
          )
        );
      }
    }
  }
}
