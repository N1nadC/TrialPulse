public with sharing class TrialSelector {
  // Retrieves trials visible to the current user for dashboard filtering.
  public static List<Trial__c> selectOptions() {
    return [
      SELECT Id, Name
      FROM Trial__c
      WITH USER_MODE
      ORDER BY Name ASC, Id ASC
    ];
  }
}
