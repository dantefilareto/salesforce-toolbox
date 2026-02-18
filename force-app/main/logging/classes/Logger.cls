public with sharing class Logger {
    private static Logger instance;

    private final Boolean allowBatching;
    private final LoggerSettings settings;
    private final List<LogMessage> pendingMessages;
    private final List<LogEvent__e> pendingEvents;

    public enum Level {
        ERROR, WARN, DEBUG, INFO
    }

    private Logger(Boolean allowBatching, Boolean bypassPlatformEvents) {
        this.allowBatching = allowBatching;
        this.settings = new LoggerSettings(bypassPlatformEvents);
        this.pendingMessages = new List<LogMessage>();
        this.pendingEvents = new List<LogEvent__e>();
    }

    public static Logger getInstance() {
        if (instance == null) {
            instance = new Logger(false, false);
        }
        return instance;
    }

    public static Logger getInstance(Boolean allowBatching, Boolean bypassPlatformEvents) {
        if (instance == null) {
            instance = new Logger(allowBatching, bypassPlatformEvents);
        }
        return instance;
    }

    public void log(String className, String message) {
        log(className, Level.ERROR, message);
    }

    public void log(String className, Level level, String message) {
        logInternal(className, level, null, null, message, null, null);
    }

    public void log(String className, String message, String jsonData) {
        logInternal(className, Level.ERROR, null, null, message, null, jsonData);
    }

    public void log(String className, Level level, String message, String jsonData) {
        logInternal(className, level, null, null, message, null, jsonData);
    }

    public void log(String className, String objectName, List<Id> objectIds, String message) {
        logInternal(className, Level.ERROR, objectName, objectIds, message, null, null);
    }

    public void log(String className, String objectName, Set<Id> objectIds, String message) {
        logInternal(className, Level.ERROR, objectName,
            objectIds != null ? new List<Id>(objectIds) : null, message, null, null);
    }

    public void log(String className, Level level, String objectName, List<Id> objectIds, String message) {
        logInternal(className, level, objectName, objectIds, message, null, null);
    }

    public void log(String className, Level level, String objectName, Set<Id> objectIds, String message) {
        logInternal(className, level, objectName,
            objectIds != null ? new List<Id>(objectIds) : null, message, null, null);
    }

    public void log(String className, Exception ex) {
        log(className, ex, null);
    }

    public void log(String className, Exception ex, String jsonData) {
        logInternal(className, Level.ERROR, null, null,
            ex?.getMessage(), ex?.getStackTraceString(), jsonData);
    }

    public void log(String className, String objectName, Exception ex) {
        log(className, objectName, ex, null);
    }

    public void log(String className, String objectName, Exception ex, String jsonData) {
        logInternal(className, Level.ERROR, objectName, null,
            ex?.getMessage(), ex?.getStackTraceString(), jsonData);
    }

    public Boolean log(String className, String objectName, List<Database.SaveResult> results) {
        return processDMLResults(className, objectName, results);
    }

    public Boolean log(String className, String objectName, List<Database.UpsertResult> results) {
        return processUpsertResults(className, objectName, results);
    }

    private void logInternal(String className, Level level, String objectName, List<Id> objectIds,
        String message, String stackTrace, String jsonData) {
        if (!this.settings.isLoggingEnabled()) {
            return;
        }

        try {
            LogMessage logMessage = createLogMessage(className, level, objectName, objectIds,
                message, stackTrace, jsonData);

            if (this.settings.shouldLogToSystemDebug()) {
                System.debug(LoggingLevel.DEBUG, formatDebugMessage(logMessage));
            }

            if (this.settings.shouldBypassPlatformEvents()) {
                handleDirectLogging(logMessage);
            } else {
                handlePlatformEventLogging(logMessage);
            }
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'Error en Logger: ' + e.getMessage());
        }
    }

    public void finalize() {
        if (!this.allowBatching) {
            return;
        }

        try {
            if (!this.pendingEvents.isEmpty()) {
                EventBus.publish(this.pendingEvents);
                this.pendingEvents.clear();
            }

            if (!this.pendingMessages.isEmpty()) {
                writeMessages(this.pendingMessages);
                this.pendingMessages.clear();
            }
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'Error finalizando logs: ' + e.getMessage());
        }
    }

    public void pruneLogs() {
        if (!this.settings.isPruningEnabled()) {
            return;
        }

        try {
            Integer logCount = [SELECT COUNT() FROM Log__c WITH SECURITY_ENFORCED];
            Integer maxLogs = this.settings.getMaxNumberOfLogs();

            if (logCount <= maxLogs) {
                return;
            }

            Log__c firstLogToPrune = [
                SELECT CreatedDate
                FROM Log__c
                WITH SECURITY_ENFORCED
                ORDER BY CreatedDate DESC
                LIMIT 1
                OFFSET :maxLogs
            ];

            if (!Test.isRunningTest()) {
                System.enqueueJob(new LogPruneQueueable(firstLogToPrune.CreatedDate));
            }
        } catch (Exception e) {
            System.debug(LoggingLevel.WARN, 'Error en limpieza de logs: ' + e.getMessage());
        }
    }

    private static LogMessage createLogMessage(String className, Level level, String objectName,
        List<Id> objectIds, String message, String stackTrace, String jsonData) {
        return new LogMessage(
            className,
            level?.name(),
            objectName,
            objectIds?.isEmpty() == false ? String.join(objectIds, ',') : null,
            message,
            stackTrace,
            jsonData,
            UserInfo.getUserId()
        );
    }

    private static String formatDebugMessage(LogMessage logMessage) {
        return String.format('[{0}] {1}: {2}',
            new List<String>{
                logMessage.level, logMessage.className, logMessage.message
            });
    }

    private void handleDirectLogging(LogMessage logMessage) {
        if (this.allowBatching) {
            this.pendingMessages.add(logMessage);
        } else {
            writeMessages(new List<LogMessage>{
                logMessage
            });
        }
    }

    private void handlePlatformEventLogging(LogMessage logMessage) {
        LogEvent__e logEvent = logMessage.toPlatformEvent();

        if (this.allowBatching) {
            this.pendingEvents.add(logEvent);
        } else {
            EventBus.publish(logEvent);
        }
    }

    private Boolean processDMLResults(String className, String objectName, List<Database.SaveResult> results) {
        Boolean allSuccessful = true;

        for (Database.SaveResult result : results) {
            if (!result.isSuccess()) {
                String errorMessage = buildErrorMessage(result.getErrors());
                logInternal(className, Level.ERROR, objectName, null, errorMessage, null, null);
                allSuccessful = false;
            }
        }

        return allSuccessful;
    }

    private Boolean processUpsertResults(String className, String objectName, List<Database.UpsertResult> results) {
        Boolean allSuccessful = true;

        for (Database.UpsertResult result : results) {
            if (!result.isSuccess()) {
                String errorMessage = buildErrorMessage(result.getErrors());
                logInternal(className, Level.ERROR, objectName, null, errorMessage, null, null);
                allSuccessful = false;
            }
        }

        return allSuccessful;
    }

    private static String buildErrorMessage(List<Database.Error> errors) {
        List<String> errorMessages = new List<String>();

        for (Database.Error error : errors) {
            errorMessages.add(error.getMessage());
        }

        return String.join(errorMessages, '\n');
    }

    private void writeMessages(List<LogMessage> messages) {
        if (messages?.isEmpty() != false) {
            return;
        }

        for (String writerClassName : this.settings.getWriterClassNames()) {
            try {
                LogWriter writer = createLogWriter(writerClassName);
                writer?.write(messages);
            } catch (Exception e) {
                System.debug(LoggingLevel.ERROR, 'Error ejecutando writer ' + writerClassName + ': ' + e.getMessage());
            }
        }
    }

    private static LogWriter createLogWriter(String className) {
        try {
            Type writerType = Type.forName(className);
            return (LogWriter) writerType?.newInstance();
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'Error creando writer ' + className + ': ' + e.getMessage());
            return null;
        }
    }

    @TestVisible
    private static void resetInstance() {
        instance = null;
    }
}
