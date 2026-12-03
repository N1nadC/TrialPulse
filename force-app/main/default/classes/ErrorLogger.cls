public without sharing class ErrorLogger {
  public static final String ERROR = 'Error';
  public static final String WARNING = 'Warning';
  public static final String INFO = 'Info';

  private static final Integer SOURCE_LENGTH = 120;
  private static final Integer MESSAGE_LENGTH = 5000;
  private static final Set<String> VALID_LEVELS = new Set<String>{
    ERROR,
    WARNING,
    INFO
  };

  private List<Error_Log__c> pending = new List<Error_Log__c>();

  public class InsertOutcome {
    public Integer entryIndex { get; private set; }
    public Boolean success { get; private set; }
    public Id logId { get; private set; }
    public List<StatusCode> errorCodes { get; private set; }

    private InsertOutcome(Integer entryIndex, Database.SaveResult result) {
      this.entryIndex = entryIndex;
      success = result.isSuccess();
      logId = result.getId();
      errorCodes = new List<StatusCode>();
      for (Database.Error error : result.getErrors()) {
        errorCodes.add(error.getStatusCode());
      }
    }
  }

  // Use application-authored text with sensitive values removed by the caller.
  // Blank source/message and unknown levels are rejected. Both IDs are optional.
  public void add(
    String source,
    String level,
    String message,
    Id recordId,
    Id jobId
  ) {
    if (
      String.isBlank(source) ||
      String.isBlank(message) ||
      !VALID_LEVELS.contains(level)
    ) {
      throw new IllegalArgumentException(
        'ErrorLogger requires a source, a message, and a valid level.'
      );
    }

    pending.add(
      new Error_Log__c(
        Source__c = source.left(SOURCE_LENGTH),
        Level__c = level,
        Message__c = message.left(MESSAGE_LENGTH),
        Record_Id__c = recordId == null ? null : String.valueOf(recordId),
        Job_Id__c = jobId == null ? null : String.valueOf(jobId),
        Occurred_On__c = System.now()
      )
    );
  }

  // Row-level results consume the entire buffer. Callers can explicitly re-add
  // failed entries using their zero-based indices. If insert throws before
  // returning results, the exception propagates and the buffer is retained.
  // Inserted logs participate in the caller's transaction and roll back with it.
  public List<InsertOutcome> flush() {
    List<InsertOutcome> outcomes = new List<InsertOutcome>();
    if (pending.isEmpty()) {
      return outcomes;
    }

    List<Database.SaveResult> results = Database.insert(
      pending,
      false,
      AccessLevel.SYSTEM_MODE
    );
    pending.clear();
    for (Integer index = 0; index < results.size(); index++) {
      outcomes.add(new InsertOutcome(index, results[index]));
    }
    return outcomes;
  }
}
