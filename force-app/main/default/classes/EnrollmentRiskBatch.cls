public without sharing class EnrollmentRiskBatch implements Database.Batchable<SObject>, Database.Stateful {
  public static final Integer SCOPE_SIZE = 200;

  private final Date asOfDate;
  private final Decimal injectedThreshold;
  private final Integer injectedMinimumDays;

  // Processed counts attempted Site writes. Invalid configuration skips the scope.
  private Integer processed = 0;
  private Integer updated = 0;
  private Integer failed = 0;
  private Integer newlyAtRisk = 0;
  private Integer eligibleEvents = 0;
  private Integer enqueued = 0;
  private Integer enqueueFailed = 0;
  private Integer skippedScopes = 0;
  private Integer maxScopeQueries = 0;
  private Integer maxScopeDml = 0;
  private Integer maxScopeDmlRows = 0;
  private Integer maxScopeEventRows = 0;
  private Integer maxScopeCpuMs = 0;
  private Integer maxScopeHeapBytes = 0;

  public EnrollmentRiskBatch() {
    this(Date.today());
  }

  public EnrollmentRiskBatch(Date asOfDate) {
    if (asOfDate == null) {
      throw new IllegalArgumentException('An as-of date is required.');
    }
    this.asOfDate = asOfDate;
  }

  public EnrollmentRiskBatch(
    Date asOfDate,
    Decimal thresholdPercent,
    Integer minimumDaysActive
  ) {
    this(asOfDate);
    if (!isValidConfig(thresholdPercent, minimumDaysActive)) {
      throw new IllegalArgumentException('Invalid risk configuration.');
    }
    injectedThreshold = thresholdPercent;
    injectedMinimumDays = minimumDaysActive;
  }

  public Database.QueryLocator start(Database.BatchableContext context) {
    return Database.getQueryLocator(
      [
        SELECT
          Id,
          Name,
          Site_Code__c,
          Trial__c,
          Trial__r.Enrollment_End_Date__c,
          Activation_Date__c,
          Enrollment_Target__c,
          Enrolled_Count__c,
          Risk_Status__c,
          Expected_Enrolled__c
        FROM Site__c
        WHERE Status__c = 'Activated'
        WITH SYSTEM_MODE
      ]
    );
  }

  public void execute(Database.BatchableContext context, List<Site__c> scope) {
    Id jobId = context.getJobId();
    ErrorLogger logger = new ErrorLogger();
    Decimal threshold = injectedThreshold;
    Decimal minimumDays = injectedMinimumDays;
    if (threshold == null) {
      Risk_Config__mdt config = Risk_Config__mdt.getInstance('Default');
      threshold = config?.Behind_Pace_Threshold_Pct__c;
      minimumDays = config?.Min_Days_Active__c;
    }
    if (!isValidConfig(threshold, minimumDays)) {
      skippedScopes++;
      logger.add(
        'EnrollmentRiskBatch.execute',
        ErrorLogger.ERROR,
        'Scope skipped because Default risk configuration is missing or invalid.',
        null,
        jobId
      );
      flushLogs(logger, jobId);
      return;
    }
    if (scope.isEmpty()) {
      return;
    }

    List<SiteRiskService.PreparedUpdate> prepared = SiteRiskService.prepareUpdates(
      scope,
      threshold,
      minimumDays.intValue(),
      asOfDate,
      System.now()
    );
    List<Site__c> updates = new List<Site__c>();
    for (SiteRiskService.PreparedUpdate item : prepared) {
      updates.add(item.siteUpdate);
    }

    List<Database.SaveResult> results = Database.update(
      updates,
      false,
      AccessLevel.SYSTEM_MODE
    );
    List<Site_Risk_Alert__e> alerts = new List<Site_Risk_Alert__e>();
    List<Id> alertSiteIds = new List<Id>();
    for (Integer index = 0; index < results.size(); index++) {
      Database.SaveResult result = results[index];
      SiteRiskService.PreparedUpdate item = prepared[index];
      processed++;
      if (!result.isSuccess()) {
        failed++;
        logFailure(logger, result, item.siteUpdate.Id, jobId, false);
        continue;
      }
      updated++;
      if (
        item.siteUpdate.Risk_Status__c == RiskEvaluator.AT_RISK &&
        item.previousStatus != RiskEvaluator.AT_RISK
      ) {
        newlyAtRisk++;
      }
      if (item.alert != null) {
        alerts.add(item.alert);
        alertSiteIds.add(item.siteUpdate.Id);
      }
    }

    eligibleEvents += alerts.size();
    if (!alerts.isEmpty()) {
      // SaveResult reports enqueue acceptance. Publication occurs after commit.
      List<Database.SaveResult> publishResults = EventBus.publish(alerts);
      for (Integer index = 0; index < publishResults.size(); index++) {
        Database.SaveResult result = publishResults[index];
        if (result.isSuccess()) {
          enqueued++;
        } else {
          enqueueFailed++;
          logFailure(logger, result, alertSiteIds[index], jobId, true);
        }
      }
    }
    flushLogs(logger, jobId);
    maxScopeQueries = Math.max(maxScopeQueries, Limits.getQueries());
    maxScopeDml = Math.max(maxScopeDml, Limits.getDmlStatements());
    maxScopeDmlRows = Math.max(maxScopeDmlRows, Limits.getDmlRows());
    maxScopeEventRows = Math.max(maxScopeEventRows, alerts.size());
    maxScopeCpuMs = Math.max(maxScopeCpuMs, Limits.getCpuTime());
    maxScopeHeapBytes = Math.max(maxScopeHeapBytes, Limits.getHeapSize());
    System.debug(
      LoggingLevel.INFO,
      'EnrollmentRiskBatch.execute job=' +
        jobId +
        ' scope=' +
        scope.size() +
        ' eventRows=' +
        alerts.size() +
        ' SOQL=' +
        Limits.getQueries() +
        ' DML=' +
        Limits.getDmlStatements() +
        ' DMLRows=' +
        Limits.getDmlRows() +
        ' CPUms=' +
        Limits.getCpuTime() +
        ' heapBytes=' +
        Limits.getHeapSize()
    );
  }

  public void finish(Database.BatchableContext context) {
    Id jobId = context.getJobId();
    ErrorLogger logger = new ErrorLogger();
    logger.add(
      'EnrollmentRiskBatch.finish',
      ErrorLogger.INFO,
      'processed=' +
        processed +
        ' updated=' +
        updated +
        ' failed=' +
        failed +
        ' newlyAtRisk=' +
        newlyAtRisk +
        ' eligibleEvents=' +
        eligibleEvents +
        ' enqueued=' +
        enqueued +
        ' enqueueFailed=' +
        enqueueFailed +
        ' skippedScopes=' +
        skippedScopes +
        ' maxScopeSOQL=' +
        maxScopeQueries +
        ' maxScopeDML=' +
        maxScopeDml +
        ' maxScopeDMLRows=' +
        maxScopeDmlRows +
        ' maxScopeEventRows=' +
        maxScopeEventRows +
        ' maxScopeCPUms=' +
        maxScopeCpuMs +
        ' maxScopeHeapBytes=' +
        maxScopeHeapBytes,
      null,
      jobId
    );
    flushLogs(logger, jobId);
  }

  private static Boolean isValidConfig(Decimal threshold, Decimal minimumDays) {
    return threshold != null &&
      threshold >= 0 &&
      threshold <= 100 &&
      minimumDays != null &&
      minimumDays >= 0 &&
      minimumDays <= 2147483647 &&
      minimumDays == minimumDays.setScale(0);
  }

  private static void logFailure(
    ErrorLogger logger,
    Database.SaveResult result,
    Id siteId,
    Id jobId,
    Boolean enqueue
  ) {
    List<String> codes = new List<String>();
    Boolean lockOnly = !enqueue;
    for (Database.Error error : result.getErrors()) {
      codes.add(String.valueOf(error.getStatusCode()));
      lockOnly =
        lockOnly && error.getStatusCode() == StatusCode.UNABLE_TO_LOCK_ROW;
    }
    logger.add(
      'EnrollmentRiskBatch.execute',
      lockOnly ? ErrorLogger.WARNING : ErrorLogger.ERROR,
      (enqueue ? 'Risk alert enqueue failed: ' : 'Site risk update failed: ') +
      String.join(codes, ', '),
      siteId,
      jobId
    );
  }

  private static void flushLogs(ErrorLogger logger, Id jobId) {
    for (ErrorLogger.InsertOutcome outcome : logger.flush()) {
      if (!outcome.success) {
        System.debug(
          LoggingLevel.ERROR,
          'EnrollmentRiskBatch log insert failed. job=' +
            jobId +
            ' index=' +
            outcome.entryIndex +
            ' statusCodes=' +
            outcome.errorCodes
        );
      }
    }
  }
}
