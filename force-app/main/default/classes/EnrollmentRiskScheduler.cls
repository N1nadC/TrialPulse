public with sharing class EnrollmentRiskScheduler implements Schedulable {
  public static final String JOB_NAME = 'TrialPulse Enrollment Risk Daily';
  public static final String DAILY_CRON = '0 0 2 * * ?';

  public void execute(SchedulableContext context) {
    Database.executeBatch(
      new EnrollmentRiskBatch(),
      EnrollmentRiskBatch.SCOPE_SIZE
    );
  }

  // Salesforce interprets the CRON expression in the scheduling user's time zone.
  // A duplicate active job name is rejected by System.schedule.
  public static Id scheduleDaily() {
    return System.schedule(JOB_NAME, DAILY_CRON, new EnrollmentRiskScheduler());
  }
}
