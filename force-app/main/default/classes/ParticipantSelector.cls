public with sharing class ParticipantSelector {
  // Retrieves visible participants by their record IDs.
  public static List<Participant__c> selectByIds(Set<Id> participantIds) {
    if (participantIds == null || participantIds.isEmpty()) {
      return new List<Participant__c>();
    }

    return [
      SELECT
        Id,
        Name,
        Participant_ID__c,
        Site__c,
        Status__c,
        Screening_Date__c,
        Enrollment_Date__c,
        Consent_Date__c,
        Consent_Obtained__c,
        Counts_Toward_Enrollment__c,
        Screen_Fail_Reason__c,
        Age_Band__c
      FROM Participant__c
      WHERE Id IN :participantIds
      WITH USER_MODE
      ORDER BY Id
    ];
  }

  // Retrieves visible participants belonging to the supplied sites.
  public static List<Participant__c> selectBySiteIds(Set<Id> siteIds) {
    if (siteIds == null || siteIds.isEmpty()) {
      return new List<Participant__c>();
    }

    return [
      SELECT
        Id,
        Name,
        Participant_ID__c,
        Site__c,
        Status__c,
        Screening_Date__c,
        Enrollment_Date__c,
        Consent_Date__c,
        Consent_Obtained__c,
        Counts_Toward_Enrollment__c,
        Screen_Fail_Reason__c,
        Age_Band__c
      FROM Participant__c
      WHERE Site__c IN :siteIds
      WITH USER_MODE
      ORDER BY Site__c, Id
    ];
  }
}
