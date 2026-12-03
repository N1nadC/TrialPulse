public with sharing class SiteSelector {
  public static final Integer DEFAULT_PAGE_SIZE = 25;
  public static final Integer MAX_PAGE_SIZE = 50;
  public static final Integer MAX_OFFSET = 2000;

  // Retrieves one page of activated sites visible to the user.
  public static List<Site__c> selectPage(
    Id trialId,
    String riskStatus,
    String searchTerm,
    Integer pageSize,
    Integer pageNumber
  ) {
    Integer size = pageSize == null ? DEFAULT_PAGE_SIZE : pageSize;
    Integer page = pageNumber == null ? 1 : pageNumber;

    if (size < 1 || size > MAX_PAGE_SIZE) {
      throw new IllegalArgumentException('Page size must be between 1 and 50.');
    }

    if (page < 1 || page > (MAX_OFFSET / size) + 1) {
      throw new IllegalArgumentException(
        'Page number exceeds the supported pagination range.'
      );
    }

    Integer offsetRows = (page - 1) * size;
    Map<String, Object> binds = new Map<String, Object>();

    String conditions = buildFilters(trialId, riskStatus, searchTerm, binds);

    binds.put('pageSize', size);
    binds.put('offsetRows', offsetRows);

    String query =
      'SELECT Id, Name, Site_Code__c, Trial__c, ' +
      'Status__c, Enrollment_Target__c, Enrolled_Count__c, ' +
      'Enrollment_Pct__c, Risk_Status__c, Expected_Enrolled__c, ' +
      'Risk_Evaluated_On__c ' +
      'FROM Site__c' +
      conditions +
      ' ORDER BY Name ASC, Id ASC' +
      ' LIMIT :pageSize OFFSET :offsetRows';

    return (List<Site__c>) Database.queryWithBinds(
      query,
      binds,
      AccessLevel.USER_MODE
    );
  }

  // Counts visible sites matching the dashboard filters.
  public static Integer countMatching(
    Id trialId,
    String riskStatus,
    String searchTerm
  ) {
    Map<String, Object> binds = new Map<String, Object>();

    String conditions = buildFilters(trialId, riskStatus, searchTerm, binds);

    return Database.countQueryWithBinds(
      'SELECT COUNT() FROM Site__c' + conditions,
      binds,
      AccessLevel.USER_MODE
    );
  }

  // Shares filter conditions between page and count queries.
  private static String buildFilters(
    Id trialId,
    String riskStatus,
    String searchTerm,
    Map<String, Object> binds
  ) {
    String conditions = ' WHERE Status__c = :activeStatus';

    binds.put('activeStatus', 'Activated');

    if (trialId != null) {
      conditions += ' AND Trial__c = :trialId';
      binds.put('trialId', trialId);
    }

    if (String.isNotBlank(riskStatus)) {
      conditions += ' AND Risk_Status__c = :riskStatus';
      binds.put('riskStatus', riskStatus.trim());
    }

    if (String.isNotBlank(searchTerm)) {
      conditions += ' AND (Name LIKE :searchTerm OR Site_Code__c LIKE :searchTerm)';

      binds.put('searchTerm', '%' + searchTerm.trim() + '%');
    }

    return conditions;
  }
}
