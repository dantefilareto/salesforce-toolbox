/**
 * Implementación de LogWriter que persiste logs directamente en el objeto Log__c.
 * Proporciona escritura síncrona de logs sin usar Platform Events.
 */
public with sharing class LogToObjectWriter implements LogWriter {

    public void write(List<LogMessage> messages) {
        if (messages?.isEmpty() != false) {
            return;
        }

        try {
            List<Log__c> logsToInsert = convertToLogObjects(messages);
            
            if (!logsToInsert.isEmpty()) {
                // Insertar sin validaciones CRUD/FLS ya que los usuarios no deberían crear logs manualmente
                insert logsToInsert;
            }
        } catch (Exception e) {
            // Fallback a System.debug si falla la inserción
            System.debug(LoggingLevel.ERROR, 'Error insertando logs: ' + e.getMessage());
            
            for (LogMessage message : messages) {
                System.debug(LoggingLevel.ERROR, message.toString());
            }
        }
    }

    private static List<Log__c> convertToLogObjects(List<LogMessage> messages) {
        List<Log__c> logObjects = new List<Log__c>();
        
        for (LogMessage message : messages) {
            try {
                Log__c logObject = message.toLogObject();
                if (logObject != null) {
                    logObjects.add(logObject);
                }
            } catch (Exception e) {
                System.debug(LoggingLevel.WARN, 'Error convirtiendo mensaje a Log__c: ' + e.getMessage());
            }
        }
        
        return logObjects;
    }
}
