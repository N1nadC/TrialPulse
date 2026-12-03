public without sharing class EnrollmentCapGuard {
  // Resolves site IDs to trial IDs for global cap enforcement.
  public static Map<Id, Id> mapSitesToTrials(Set<Id> siteIds) {
    Map<Id, Id> trialBySite = new Map<Id, Id>();

    if (siteIds == null || siteIds.isEmpty()) {
      return trialBySite;
    }

    for (Site__c site : [
      SELECT Id, Trial__c
      FROM Site__c
      WHERE Id IN :siteIds
      WITH SYSTEM_MODE
    ]) {
      trialBySite.put(site.Id, site.Trial__c);
    }

    return trialBySite;
  }

  // Locks trial records before calculating available enrollment capacity.
  public static Map<Id, Trial__c> lockTrials(Set<Id> trialIds) {
    if (trialIds == null || trialIds.isEmpty()) {
      return new Map<Id, Trial__c>();
    }

    return new Map<Id, Trial__c>(
      [
        SELECT
          Id,
          Protocol_Number__c,
          Target_Enrollment__c,
          Enforce_Enrollment_Cap__c
        FROM Trial__c
        WHERE Id IN :trialIds
        WITH SYSTEM_MODE
        FOR UPDATE
      ]
    );
  }

  // Counts existing enrollment slots across the supplied trials.
  public static Map<Id, Integer> countConsumedSlots(
    Set<Id> trialIds,
    Set<Id> excludedParticipantIds
  ) {
    Map<Id, Integer> slotsByTrial = new Map<Id, Integer>();

    if (trialIds == null || trialIds.isEmpty()) {
      return slotsByTrial;
    }

    Set<Id> excludedIds = excludedParticipantIds == null
      ? new Set<Id>()
      : excludedParticipantIds;

    for (Id trialId : trialIds) {
      slotsByTrial.put(trialId, 0);
    }

    for (AggregateResult result : [
      SELECT Site__r.Trial__c trialId, COUNT(Id) slots
      FROM Participant__c
      WHERE
        Site__r.Trial__c IN :trialIds
        AND Counts_Toward_Enrollment__c = TRUE
        AND Id NOT IN :excludedIds
      WITH SYSTEM_MODE
      GROUP BY Site__r.Trial__c
    ]) {
      slotsByTrial.put(
        (Id) result.get('trialId'),
        (Integer) result.get('slots')
      );
    }

    return slotsByTrial;
  }
}
