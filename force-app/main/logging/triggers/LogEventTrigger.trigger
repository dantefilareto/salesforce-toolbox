trigger LogEventTrigger on LogEvent__e (after insert) {
    List<Log__c> logs = new List<Log__c>();

    for (LogEvent__e event : Trigger.new) {
        logs.add(new LogMessage(event).toLogObject());
    }

    if (!logs.isEmpty()) {
        insert logs;
    }
}