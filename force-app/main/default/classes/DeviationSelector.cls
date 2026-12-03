public with sharing class DeviationSelector {
  private static final String CLOSED_STATUS = 'Closed';

  // Counts visible non-closed deviations for the supplied sites.
  public static Map<Id, Integer> countOpenBySiteIds(Set<Id> siteIds) {
    Map<Id, Integer> countsBySite = new Map<Id, Integer>();

    if (siteIds == null || siteIds.isEmpty()) {
      return countsBySite;
    }

    for (Id siteId : siteIds) {
      countsBySite.put(siteId, 0);
    }

    List<AggregateResult> results = [
      SELECT Site__c siteId, COUNT(Id) deviationCount
      FROM Protocol_Deviation__c
      WHERE Site__c IN :siteIds AND Status__c != :CLOSED_STATUS
      WITH USER_MODE
      GROUP BY Site__c
    ];

    for (AggregateResult result : results) {
      countsBySite.put(
        (Id) result.get('siteId'),
        (Integer) result.get('deviationCount')
      );
    }

    return countsBySite;
  }
}
