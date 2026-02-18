/**
 * Job asíncrono para limpieza automática de logs antiguos.
 * Procesa la eliminación en lotes para evitar límites de DML.
 */
public with sharing class LogPruneQueueable implements Queueable {
    private final Datetime pruneStartDate;
    private final Integer maxToDeleteInTransaction;
    
    public LogPruneQueueable(Datetime pruneDate) {
        this(pruneDate, 200);
    }
    
    public LogPruneQueueable(Datetime pruneDate, Integer batchSize) {
        this.pruneStartDate = pruneDate;
        this.maxToDeleteInTransaction = batchSize ?? 200;
    }

    public void execute(QueueableContext context) {
        try {
            List<Log__c> logsToDelete = queryLogsToDelete();
            Integer deletedCount = logsToDelete.size();
            
            if (!logsToDelete.isEmpty()) {
                delete logsToDelete;
            }

            // Si se eliminó el máximo permitido, encolar otro job para continuar
            if (deletedCount == this.maxToDeleteInTransaction) {
                enqueueNextBatch();
            }
        } catch (Exception e) {
            // Log del error usando System.debug para evitar recursión
            System.debug(LoggingLevel.ERROR, 'Error en LogPruneQueueable: ' + e.getMessage());
        }
    }

    private List<Log__c> queryLogsToDelete() {
        return [
            SELECT Id 
            FROM Log__c 
            WHERE CreatedDate <= :this.pruneStartDate
            WITH SECURITY_ENFORCED
            LIMIT :this.maxToDeleteInTransaction
        ];
    }

    private void enqueueNextBatch() {
        if (!Test.isRunningTest()) {
            LogPruneQueueable nextJob = new LogPruneQueueable(this.pruneStartDate, this.maxToDeleteInTransaction);
            System.enqueueJob(nextJob);
        }
    }
}
