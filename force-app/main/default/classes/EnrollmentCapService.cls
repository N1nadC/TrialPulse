public with sharing class EnrollmentCapService {
  // Identifies records that may consume a new trial enrollment slot.
  @TestVisible
  private static List<Participant__c> findPotentialCandidates(
    List<Participant__c> newRecords,
    Map<Id, Participant__c> oldMap
  ) {
    List<Participant__c> candidates = new List<Participant__c>();

    if (newRecords == null || newRecords.isEmpty()) {
      return candidates;
    }

    for (Participant__c participant : newRecords) {
      if (
        participant.hasErrors() ||
        participant.Counts_Toward_Enrollment__c != true
      ) {
        continue;
      }

      // Inserts and restored records have no oldMap.
      if (oldMap == null) {
        candidates.add(participant);
        continue;
      }

      Participant__c oldParticipant = oldMap.get(participant.Id);

      if (oldParticipant == null) {
        throw new IllegalArgumentException(
          'Previous participant record is missing.'
        );
      }

      if (
        oldParticipant.Counts_Toward_Enrollment__c != true ||
        participant.Site__c != oldParticipant.Site__c
      ) {
        candidates.add(participant);
      }
    }

    return candidates;
  }

  public static final String CAP_ERROR_MESSAGE = 'Enrollment cap of {0} reached for trial {1}';

  private static final String MAPPING_ERROR_MESSAGE = 'Unable to resolve trial for enrollment cap validation.';

  // Enforces trial-wide enrollment limits for incoming slot consumers.
  public static void enforceCap(
    System.TriggerOperation operationType,
    List<Participant__c> newRecords,
    Map<Id, Participant__c> oldMap
  ) {
    if (newRecords == null || newRecords.isEmpty()) {
      return;
    }

    Boolean isUpdate = operationType == System.TriggerOperation.BEFORE_UPDATE;

    Boolean isRestore = operationType == System.TriggerOperation.AFTER_UNDELETE;

    if (
      !isUpdate &&
      !isRestore &&
      operationType != System.TriggerOperation.BEFORE_INSERT
    ) {
      throw new IllegalArgumentException(
        'Unsupported enrollment cap operation.'
      );
    }

    if (isUpdate && oldMap == null) {
      throw new IllegalArgumentException(
        'Enrollment cap validation requires previous records.'
      );
    }

    List<Participant__c> potentialCandidates = findPotentialCandidates(
      newRecords,
      isUpdate ? oldMap : null
    );

    if (potentialCandidates.isEmpty()) {
      return;
    }

    // Collect destination sites and relevant previous sites.
    Set<Id> siteIds = new Set<Id>();

    for (Participant__c participant : potentialCandidates) {
      if (participant.Site__c != null) {
        siteIds.add(participant.Site__c);
      }

      if (isUpdate) {
        Participant__c oldParticipant = oldMap.get(participant.Id);

        if (
          oldParticipant.Counts_Toward_Enrollment__c == true &&
          oldParticipant.Site__c != null
        ) {
          siteIds.add(oldParticipant.Site__c);
        }
      }
    }

    Map<Id, Id> trialBySite = EnrollmentCapGuard.mapSitesToTrials(siteIds);

    Map<Id, List<Participant__c>> candidatesByTrial = new Map<Id, List<Participant__c>>();

    Set<Id> restoredIds = new Set<Id>();

    // Resolve actual candidates and exclude same-trial transfers.
    for (Participant__c participant : potentialCandidates) {
      Id destinationTrialId = trialBySite.get(participant.Site__c);

      if (destinationTrialId == null) {
        participant.addError(MAPPING_ERROR_MESSAGE);
        continue;
      }

      if (isUpdate) {
        Participant__c oldParticipant = oldMap.get(participant.Id);

        if (oldParticipant.Counts_Toward_Enrollment__c == true) {
          Id previousTrialId = trialBySite.get(oldParticipant.Site__c);

          if (previousTrialId == null) {
            participant.addError(MAPPING_ERROR_MESSAGE);
            continue;
          }

          if (previousTrialId == destinationTrialId) {
            continue;
          }
        }
      }

      if (!candidatesByTrial.containsKey(destinationTrialId)) {
        candidatesByTrial.put(destinationTrialId, new List<Participant__c>());
      }

      candidatesByTrial.get(destinationTrialId).add(participant);

      if (isRestore) {
        restoredIds.add(participant.Id);
      }
    }

    if (candidatesByTrial.isEmpty()) {
      return;
    }

    // Lock trials before calculating existing enrollment totals.
    Map<Id, Trial__c> lockedTrials = EnrollmentCapGuard.lockTrials(
      candidatesByTrial.keySet()
    );

    Set<Id> enforcedTrialIds = new Set<Id>();

    for (Id trialId : candidatesByTrial.keySet()) {
      Trial__c trial = lockedTrials.get(trialId);

      if (trial == null) {
        for (Participant__c participant : candidatesByTrial.get(trialId)) {
          participant.addError(MAPPING_ERROR_MESSAGE);
        }

        continue;
      }

      if (trial.Enforce_Enrollment_Cap__c == true) {
        enforcedTrialIds.add(trialId);
      }
    }

    if (enforcedTrialIds.isEmpty()) {
      return;
    }

    // Restored participants are excluded from the baseline count.
    Map<Id, Integer> slotsByTrial = EnrollmentCapGuard.countConsumedSlots(
      enforcedTrialIds,
      restoredIds
    );

    // Allocate capacity in original candidate order.
    for (Id trialId : enforcedTrialIds) {
      Trial__c trial = lockedTrials.get(trialId);

      if (
        trial.Target_Enrollment__c == null ||
        trial.Target_Enrollment__c < 1
      ) {
        for (Participant__c participant : candidatesByTrial.get(trialId)) {
          participant.addError('Invalid trial enrollment target.');
        }

        continue;
      }

      Integer target = trial.Target_Enrollment__c.intValue();

      Integer consumed = slotsByTrial.get(trialId);

      Integer remainingCapacity = Math.max(0, target - consumed);

      String errorMessage = String.format(
        CAP_ERROR_MESSAGE,
        new List<String>{ String.valueOf(target), trial.Protocol_Number__c }
      );

      for (Participant__c participant : candidatesByTrial.get(trialId)) {
        if (remainingCapacity > 0) {
          remainingCapacity--;
        } else {
          participant.addError(errorMessage);
        }
      }
    }
  }
}
