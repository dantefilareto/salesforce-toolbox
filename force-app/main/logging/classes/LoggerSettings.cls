/**
 * Configuraciones del sistema de logging cargadas desde Custom Metadata Types.
 * Proporciona control declarativo sobre el comportamiento del logger.
 */
public with sharing class LoggerSettings {
    public Boolean enableLogging { get; private set; }
    public Boolean enablePruning { get; private set; }
    public String classOrder { get; private set; }
    public Integer maxLogs { get; private set; }
    public Boolean bypassPlatformEvents { get; private set; }
    public Boolean logToSystemDebug { get; private set; }
    public LoggerSettings(Boolean forceBypassPlatformEvents) {
        if (Test.isRunningTest()) {
            loadTestDefaults(forceBypassPlatformEvents);
        } else {
            loadFromMetadata();
        }
    }
    public Boolean isLoggingEnabled() {
        return this.enableLogging;
    }

    public Boolean isPruningEnabled() {
        return this.enablePruning;
    }
    public Boolean shouldLogToSystemDebug() {
        return this.logToSystemDebug;
    }

    public Boolean shouldBypassPlatformEvents() {
        return this.bypassPlatformEvents;
    }

    public Integer getMaxNumberOfLogs() {
        return this.maxLogs ?? 1000;
    }
    public List<String> getWriterClassNames() {
        if (String.isBlank(this.classOrder)) {
            return new List<String>{ 'LogToObjectWriter' };
        }
        
        List<String> classNames = this.classOrder.split(',');
        List<String> trimmedNames = new List<String>();
        
        for (String className : classNames) {
            String trimmed = className?.trim();
            if (String.isNotBlank(trimmed)) {
                trimmedNames.add(trimmed);
            }
        }
        
        return trimmedNames;
    }

    private void loadTestDefaults(Boolean forceBypassPlatformEvents) {
        this.enableLogging = true;
        this.enablePruning = true;
        this.classOrder = 'LogToObjectWriter';
        this.maxLogs = 10;
        this.bypassPlatformEvents = forceBypassPlatformEvents;
        this.logToSystemDebug = false;
    }

    private void loadFromMetadata() {
        try {
            Log_Settings__mdt settings = getLatestLogSettings();
            
            if (settings != null) {
                this.enableLogging = settings.Enable_Logging__c ?? false;
                this.enablePruning = settings.Enable_Pruning__c ?? false;
                this.classOrder = settings.Interfaced_Class_Order__c;
                this.maxLogs = Integer.valueOf(settings.Max_Number_Of_Logs__c ?? 1000);
                this.bypassPlatformEvents = settings.Bypass_Platform_Events__c ?? false;
                this.logToSystemDebug = settings.Log_to_System_Debug__c ?? false;
            } else {
                loadDefaultValues();
            }
        } catch (Exception e) {
            // Si falla la carga de metadata, usar valores por defecto
            loadDefaultValues();
            System.debug(LoggingLevel.WARN, 'Error cargando configuración de logging, usando valores por defecto: ' + e.getMessage());
        }
    }

    private static Log_Settings__mdt getLatestLogSettings() {
        List<Log_Settings__mdt> settings = [
            SELECT Enable_Logging__c, Enable_Pruning__c, Interfaced_Class_Order__c,
                   Max_Number_Of_Logs__c, Bypass_Platform_Events__c, Log_to_System_Debug__c
            FROM Log_Settings__mdt
            WITH SECURITY_ENFORCED
            ORDER BY Created_Date__c DESC
            LIMIT 1
        ];
        
        return settings?.isEmpty() == false ? settings[0] : null;
    }

    private void loadDefaultValues() {
        this.enableLogging = false;
        this.enablePruning = false;
        this.classOrder = 'LogToObjectWriter';
        this.maxLogs = 1000;
        this.bypassPlatformEvents = false;
        this.logToSystemDebug = false;
    }
}
