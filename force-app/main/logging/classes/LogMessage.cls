/**
 * Clase wrapper que encapsula los datos de un mensaje de log y las configuraciones del sistema.
 * Proporciona métodos de conversión para diferentes formatos de persistencia.
 */
public with sharing class LogMessage {
    public String className { get; set; }
    public String level { get; set; }
    public String objectName { get; set; }
    public String objectIds { get; set; }
    public String message { get; set; }
    public String stackTrace { get; set; }
    public String jsonData { get; set; }
    public String userId { get; set; }

    public LogMessage(String className, String level, String objectName, String objectIds,
                     String message, String stackTrace, String jsonData, String userId) {
        this.className = className;
        this.level = level;
        this.objectName = objectName;
        this.objectIds = objectIds;
        this.message = message;
        this.stackTrace = stackTrace;
        this.jsonData = jsonData;
        this.userId = userId;
    }

    public LogMessage(LogEvent__e logEvent) {
        this.className = logEvent.ClassName__c;
        this.level = logEvent.Level__c;
        this.objectName = logEvent.ObjectName__c;
        this.objectIds = logEvent.ObjectIDs__c;
        this.message = logEvent.Message__c;
        this.stackTrace = logEvent.StackTrace__c;
        this.jsonData = logEvent.JSON__c;
        this.userId = logEvent.CreatedById;
    }

    public LogEvent__e toPlatformEvent() {
        return new LogEvent__e(
            ClassName__c = this.className,
            Level__c = this.level,
            ObjectName__c = this.objectName,
            ObjectIDs__c = this.objectIds,
            Message__c = this.message,
            StackTrace__c = this.stackTrace,
            JSON__c = this.jsonData
        );
    }

    public Log__c toLogObject() {
        return new Log__c(
            ClassName__c = this.className,
            Level__c = this.level,
            ObjectName__c = this.objectName,
            ObjectIDs__c = this.objectIds,
            Message__c = this.message,
            StackTrace__c = this.stackTrace,
            JSON__c = this.jsonData,
            User__c = this.userId
        );
    }

    public String toJSON() {
        Map<String, Object> logData = new Map<String, Object>{
            'className' => this.className,
            'level' => this.level,
            'objectName' => this.objectName,
            'objectIds' => this.objectIds,
            'message' => this.message,
            'stackTrace' => this.stackTrace,
            'jsonData' => this.jsonData,
            'userId' => this.userId,
            'timestamp' => System.now()
        };
        
        return JSON.serialize(logData);
    }

    public override String toString() {
        return String.format('[{0}] {1} - {2}: {3}', 
                           new List<String>{ 
                               this.level ?? 'INFO',
                               this.className ?? 'Unknown',
                               this.objectName ?? '',
                               this.message ?? ''
                           });
    }
}
