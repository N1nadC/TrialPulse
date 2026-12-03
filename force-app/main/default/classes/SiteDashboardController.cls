public with sharing class SiteDashboardController {
  @AuraEnabled(cacheable=true)
  public static SiteDashboardPage getSiteMetrics(
    Id trialId,
    String riskStatus,
    String searchTerm,
    Integer pageSize,
    Integer pageNumber
  ) {
    Integer size = pageSize == null
      ? SiteSelector.DEFAULT_PAGE_SIZE
      : Math.max(1, Math.min(SiteSelector.MAX_PAGE_SIZE, pageSize));
    Integer maximumPage = SiteSelector.MAX_OFFSET / size + 1;
    Integer page = pageNumber == null
      ? 1
      : Math.max(1, Math.min(maximumPage, pageNumber));

    try {
      List<Site__c> sites = SiteSelector.selectPage(
        trialId,
        riskStatus,
        searchTerm,
        size,
        page
      );
      Integer total = SiteSelector.countMatching(
        trialId,
        riskStatus,
        searchTerm
      );
      Set<Id> siteIds = new Map<Id, Site__c>(sites).keySet();
      Map<Id, Integer> openCounts = DeviationSelector.countOpenBySiteIds(
        siteIds
      );

      List<SiteDashboardRow> items = new List<SiteDashboardRow>();
      for (Site__c site : sites) {
        items.add(new SiteDashboardRow(site, openCounts.get(site.Id)));
      }
      return new SiteDashboardPage(items, total, page, size, System.now());
    } catch (QueryException error) {
      throw safeError('Unable to load site metrics with your current access.');
    }
  }

  @AuraEnabled(cacheable=true)
  public static List<Map<String, String>> getTrialOptions() {
    try {
      List<Map<String, String>> options = new List<Map<String, String>>();
      for (Trial__c trial : TrialSelector.selectOptions()) {
        options.add(
          new Map<String, String>{
            'value' => String.valueOf(trial.Id),
            'label' => trial.Name
          }
        );
      }
      return options;
    } catch (QueryException error) {
      throw safeError('Unable to load trial options with your current access.');
    }
  }

  private static AuraHandledException safeError(String message) {
    AuraHandledException error = new AuraHandledException(message);
    error.setMessage(message);
    return error;
  }
}
