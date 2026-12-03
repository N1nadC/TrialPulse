public with sharing class ParticipantFormController {
  private static final Set<String> INITIAL_STATUSES = new Set<String>{
    'Screening',
    'Enrolled'
  };
  private static final Set<String> SAFE_VALIDATION_MESSAGES = new Set<String>{
    'Record the consent date',
    'Enrollment cannot be before screening',
    'Participants can only be added at an Activated site'
  };
  private static final String SAVE_ERROR = 'Unable to create the participant. Check the form and your access.';
  private static final String SITE_ERROR = 'Select a valid Site you can access.';

  @AuraEnabled
  public static ParticipantCreationOutcome createParticipant(
    ParticipantCreationRequest request
  ) {
    ParticipantCreationOutcome outcome = new ParticipantCreationOutcome();
    if (request == null) {
      outcome.messages.add('Provide the participant form values.');
      return outcome;
    }

    Id siteId = parseSiteId(request.siteId);
    if (siteId == null) {
      outcome.fieldMessages.put('Site__c', SITE_ERROR);
    }
    if (!INITIAL_STATUSES.contains(request.status)) {
      outcome.fieldMessages.put('Status__c', 'Select Screening or Enrolled.');
    }
    if (request.screeningDate == null) {
      outcome.fieldMessages.put('Screening_Date__c', 'Enter a screening date.');
    }
    if (String.isNotBlank(request.screenFailReason)) {
      outcome.fieldMessages.put(
        'Screen_Fail_Reason__c',
        'Leave the screen-fail reason blank when creating a participant.'
      );
    }
    if (!outcome.fieldMessages.isEmpty()) {
      return outcome;
    }

    // The legacy required key is opaque. Salesforce assigns the Name separately.
    Participant__c participant = new Participant__c(
      Participant_ID__c = EncodingUtil.convertToHex(Crypto.generateAesKey(128)),
      Site__c = siteId,
      Status__c = request.status,
      Screening_Date__c = request.screeningDate
    );
    if (request.consentDate != null) {
      participant.Consent_Date__c = request.consentDate;
    }
    if (String.isNotBlank(request.ageBand)) {
      participant.Age_Band__c = request.ageBand;
    }

    Database.SaveResult result;
    try {
      result = Database.insert(participant, false, AccessLevel.USER_MODE);
    } catch (DmlException error) {
      outcome.messages.add(SAVE_ERROR);
      return outcome;
    }
    if (result.isSuccess()) {
      outcome.success = true;
      outcome.participantId = result.getId();
      return outcome;
    }

    for (Database.Error error : result.getErrors()) {
      String message = safeMessage(error, siteId);
      if (error.getFields().isEmpty()) {
        if (!outcome.messages.contains(message)) {
          outcome.messages.add(message);
        }
      }
      for (String field : error.getFields()) {
        String previousMessage = outcome.fieldMessages.get(field);
        if (previousMessage == null) {
          outcome.fieldMessages.put(field, message);
        } else if (previousMessage != message) {
          outcome.fieldMessages.put(field, previousMessage + ' ' + message);
        }
      }
    }
    return outcome;
  }

  private static Id parseSiteId(String value) {
    if (String.isBlank(value)) {
      return null;
    }
    try {
      Id candidate = Id.valueOf(value);
      return candidate.getSObjectType() == Site__c.SObjectType
        ? candidate
        : null;
    } catch (Exception error) {
      return null;
    }
  }

  private static String safeMessage(Database.Error error, Id siteId) {
    switch on error.getStatusCode() {
      when FIELD_CUSTOM_VALIDATION_EXCEPTION {
        String message = error.getMessage();
        if (
          SAFE_VALIDATION_MESSAGES.contains(message) ||
          (message.startsWith('Enrollment cap of ') &&
          isVisibleCapMessage(message, siteId))
        ) {
          return message;
        }
      }
      when INVALID_CROSS_REFERENCE_KEY,
        INSUFFICIENT_ACCESS_ON_CROSS_REFERENCE_ENTITY {
        return SITE_ERROR;
      }
      when INVALID_OR_NULL_FOR_RESTRICTED_PICKLIST {
        return 'Select a valid value.';
      }
      when REQUIRED_FIELD_MISSING {
        return 'Complete the required field.';
      }
    }
    return SAVE_ERROR;
  }

  // Confirm the cap details in user mode before returning the trigger message.
  private static Boolean isVisibleCapMessage(String message, Id siteId) {
    try {
      List<Site__c> sites = [
        SELECT Trial__r.Protocol_Number__c, Trial__r.Target_Enrollment__c
        FROM Site__c
        WHERE Id = :siteId
        WITH USER_MODE
      ];
      if (sites.isEmpty() || sites[0].Trial__r?.Target_Enrollment__c == null) {
        return false;
      }
      Trial__c trial = sites[0].Trial__r;
      return message ==
        String.format(
          EnrollmentCapService.CAP_ERROR_MESSAGE,
          new List<String>{
            String.valueOf(trial.Target_Enrollment__c.intValue()),
            trial.Protocol_Number__c
          }
        );
    } catch (QueryException error) {
      return false;
    }
  }
}
