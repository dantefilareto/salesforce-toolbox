/**
 * Gestor centralizado para operaciones DML y SOQL con validación automática de seguridad.
 * Proporciona métodos seguros para todas las operaciones de base de datos.
 */
public with sharing class DataManager {
    private static final Set<String> SYSTEM_FIELDS = new Set<String>{
        'Id', 'CreatedById', 'CreatedDate', 'LastModifiedById',
        'LastModifiedDate', 'SystemModStamp', 'CurrencyIsoCode'
    };

    private static DataExecutor secureExecutor = new SecureDataExecutor();
    private static DataExecutor bypassExecutor = new BypassDataExecutor();

    @TestVisible
    private DataManager() {
    }

    // CREATE Operations
    public static List<Database.SaveResult> create(List<SObject> records) {
        return create(records, true, true, true);
    }

    public static List<Database.SaveResult> create(SObject record) {
        return create(new List<SObject>{
            record
        });
    }

    public static List<Database.SaveResult> create(List<SObject> records, Boolean enforceCRUD,
        Boolean enforceFLS, Boolean enforceSharing) {
        return create(records, getDefaultDMLOptions(), enforceCRUD, enforceFLS, enforceSharing, new Set<String>());
    }

    public static List<Database.SaveResult> create(List<SObject> records, Database.DMLOptions options,
        Boolean enforceCRUD, Boolean enforceFLS, Boolean enforceSharing,
        Set<String> fieldExceptions) {
        try {
            validateSecurity(records, SecurityConstants.SecurityOperation.CREATE, enforceCRUD, enforceFLS, fieldExceptions);
            return getExecutor(enforceSharing).doCreate(records, options);
        } catch (Exception e) {
            Logger.getInstance().log('DataManager', Logger.Level.ERROR, 'Error en operación CREATE', JSON.serializePretty(e));
            throw e;
        }
    }

    // READ Operations
    public static List<SObject> read(String soqlQuery) {
        return read(soqlQuery, new Map<String, Object>(), true, true, true);
    }

    public static List<SObject> read(String soqlQuery, Map<String, Object> parameters) {
        return read(soqlQuery, parameters, true, true, true);
    }

    public static List<SObject> read(String soqlQuery, Map<String, Object> parameters,
        Boolean enforceCRUD, Boolean enforceFLS, Boolean enforceSharing) {
        try {
            QueryParser parser = QueryParser.parse(soqlQuery);
            parser.validateSecurity(enforceCRUD, enforceFLS);
            return getExecutor(enforceSharing).doRead(soqlQuery, parameters);
        } catch (Exception e) {
            Logger.getInstance().log('DataManager', Logger.Level.ERROR, 'Error en operación READ', JSON.serializePretty(e));
            throw e;
        }
    }

    // UPDATE Operations
    public static List<Database.SaveResult> modify(List<SObject> records) {
        return modify(records, true, true, true);
    }

    public static List<Database.SaveResult> modify(SObject record) {
        return modify(new List<SObject>{
            record
        });
    }

    public static List<Database.SaveResult> modify(List<SObject> records, Boolean enforceCRUD,
        Boolean enforceFLS, Boolean enforceSharing) {
        return modify(records, getDefaultDMLOptions(), enforceCRUD, enforceFLS, enforceSharing, new Set<String>());
    }

    public static List<Database.SaveResult> modify(List<SObject> records, Database.DMLOptions options,
        Boolean enforceCRUD, Boolean enforceFLS, Boolean enforceSharing,
        Set<String> fieldExceptions) {
        try {
            validateSecurity(records, SecurityConstants.SecurityOperation.MODIFY, enforceCRUD, enforceFLS, fieldExceptions);
            return getExecutor(enforceSharing).doModify(records, options);
        } catch (Exception e) {
            Logger.getInstance().log('DataManager', Logger.Level.ERROR, 'Error en operación MODIFY', JSON.serializePretty(e));
            throw e;
        }
    }

    // DELETE Operations
    public static List<Database.DeleteResult> remove(List<SObject> records) {
        return remove(records, true, true, true);
    }

    public static List<Database.DeleteResult> remove(SObject record) {
        return remove(new List<SObject>{
            record
        });
    }

    public static List<Database.DeleteResult> remove(List<SObject> records, Boolean enforceCRUD,
        Boolean enforceSharing, Boolean allOrNone) {
        try {
            validateCRUDOnRecords(records, SecurityConstants.SecurityOperation.REMOVE, enforceCRUD);
            return getExecutor(enforceSharing).doRemove(records, allOrNone);
        } catch (Exception e) {
            Logger.getInstance().log('DataManager', Logger.Level.ERROR, 'Error en operación REMOVE', JSON.serializePretty(e));
            throw e;
        }
    }

    // UPSERT Operations
    public static List<Database.UpsertResult> doUpsert(List<SObject> records) {
        return doUpsert(records, null, true, true, true, new Set<String>());
    }

    public static List<Database.UpsertResult> doUpsert(List<SObject> records, Schema.SObjectField externalIdField) {
        return doUpsert(records, externalIdField, true, true, true, new Set<String>());
    }

    public static List<Database.UpsertResult> doUpsert(List<SObject> records, Schema.SObjectField externalIdField,
        Boolean enforceCRUD, Boolean enforceFLS, Boolean enforceSharing,
        Set<String> fieldExceptions) {
        try {
            return performUpsert(records, externalIdField, enforceCRUD, enforceFLS, enforceSharing, fieldExceptions);
        } catch (Exception e) {
            Logger.getInstance().log('DataManager', Logger.Level.ERROR, 'Error en operación UPSERT', JSON.serializePretty(e));
            throw e;
        }
    }

    // COUNT Operations
    public static Integer countQuery(String soqlQuery) {
        return countQuery(soqlQuery, new Map<String, Object>(), true, true, true);
    }

    public static Integer countQuery(String soqlQuery, Map<String, Object> parameters,
        Boolean enforceCRUD, Boolean enforceFLS, Boolean enforceSharing) {
        try {
            QueryParser parser = QueryParser.parse(soqlQuery);
            parser.validateSecurity(enforceCRUD, enforceFLS);
            return getExecutor(enforceSharing).doCountQuery(soqlQuery, parameters);
        } catch (Exception e) {
            Logger.getInstance().log('DataManager', Logger.Level.ERROR, 'Error en COUNT query', JSON.serializePretty(e));
            throw e;
        }
    }

    // SEARCH Operations
    public static List<List<SObject>> search(String soslQuery) {
        return search(soslQuery, new Map<String, Object>(), true, true, true);
    }

    public static List<List<SObject>> search(String soslQuery, Map<String, Object> parameters,
        Boolean enforceCRUD, Boolean enforceFLS, Boolean enforceSharing) {
        try {
            List<SearchParser> parsers = SearchParser.parse(soslQuery);
            for (SearchParser parser : parsers) {
                parser.validateSecurity(enforceCRUD, enforceFLS);
            }
            return getExecutor(enforceSharing).doSearch(soslQuery, parameters);
        } catch (Exception e) {
            Logger.getInstance().log('DataManager', Logger.Level.ERROR, 'Error en operación SEARCH', JSON.serializePretty(e));
            throw e;
        }
    }

    // Private Helper Methods
    private static void validateSecurity(List<SObject> records, SecurityConstants.SecurityOperation operation,
        Boolean enforceCRUD, Boolean enforceFLS, Set<String> fieldExceptions) {
        if (!SecurityConstants.ENABLED || (!enforceCRUD && !enforceFLS)) {
            return;
        }

        Schema.SObjectType objectType = records?.getSObjectType();

        if (objectType != null) {
            validateRecordList(objectType, records, operation, enforceCRUD, enforceFLS, fieldExceptions);
        } else if (records?.size() > 0) {
            validateMixedRecords(records, operation, enforceCRUD, enforceFLS, fieldExceptions);
        }
    }

    private static void validateRecordList(Schema.SObjectType objectType, List<SObject> records,
        SecurityConstants.SecurityOperation operation, Boolean enforceCRUD,
        Boolean enforceFLS, Set<String> fieldExceptions) {
        MetadataCache cache = MetadataCache.getDescribe(objectType);

        if (enforceCRUD) {
            SecurityUtil.checkCRUD(operation, cache);
        }

        if (enforceFLS && operation != SecurityConstants.SecurityOperation.REMOVE) {
            validateFieldLevelSecurity(cache, records, operation, fieldExceptions);
        }
    }

    private static void validateMixedRecords(List<SObject> records, SecurityConstants.SecurityOperation operation,
        Boolean enforceCRUD, Boolean enforceFLS, Set<String> fieldExceptions) {
        Map<Schema.SObjectType, List<SObject>> recordsByType = groupRecordsByType(records);

        for (Schema.SObjectType objectType : recordsByType.keySet()) {
            validateRecordList(objectType, recordsByType.get(objectType), operation, enforceCRUD, enforceFLS, fieldExceptions);
        }
    }

    private static Map<Schema.SObjectType, List<SObject>> groupRecordsByType(List<SObject> records) {
        Map<Schema.SObjectType, List<SObject>> recordsByType = new Map<Schema.SObjectType, List<SObject>>();

        for (SObject record : records) {
            Schema.SObjectType objectType = record.getSObjectType();
            if (!recordsByType.containsKey(objectType)) {
                recordsByType.put(objectType, new List<SObject>());
            }
            recordsByType.get(objectType).add(record);
        }

        return recordsByType;
    }

    private static void validateFieldLevelSecurity(MetadataCache cache, List<SObject> records,
        SecurityConstants.SecurityOperation operation, Set<String> fieldExceptions) {
        Set<String> restrictedFields = cache.getRestrictedFields(operation);

        if (restrictedFields?.isEmpty() != false) {
            return;
        }

        for (SObject record : records) {
            Set<String> recordFields = getFieldsInRecord(record);
            Set<String> violatingFields = restrictedFields.clone();
            violatingFields.retainAll(recordFields);
            violatingFields.removeAll(fieldExceptions);

            if (!violatingFields.isEmpty()) {
                throw new SecurityUtil.FLSException(operation, cache.objectName, String.join(new List<String>(violatingFields), ', '));
            }
        }
    }

    private static void validateCRUDOnRecords(List<SObject> records, SecurityConstants.SecurityOperation operation, Boolean enforceCRUD) {
        if (!enforceCRUD || !SecurityConstants.ENABLED) {
            return;
        }

        Set<Schema.SObjectType> objectTypes = new Set<Schema.SObjectType>();
        for (SObject record : records) {
            objectTypes.add(record.getSObjectType());
        }

        for (Schema.SObjectType objectType : objectTypes) {
            MetadataCache cache = MetadataCache.getDescribe(objectType);
            SecurityUtil.checkCRUD(operation, cache);
        }
    }

    private static Set<String> getFieldsInRecord(SObject record) {
        Map<String, Object> recordMap = (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(record));
        Set<String> fields = recordMap.keySet();
        fields.remove('attributes');
        return fields;
    }

    private static List<Database.UpsertResult> performUpsert(List<SObject> records, Schema.SObjectField externalIdField,
        Boolean enforceCRUD, Boolean enforceFLS, Boolean enforceSharing,
        Set<String> fieldExceptions) {
        if (externalIdField != null && String.valueOf(externalIdField) != 'Id') {
            validateExternalIdField(externalIdField, records);
            populateExistingRecordIds(records, externalIdField);
        }

        return splitAndProcessUpsert(records, enforceCRUD, enforceFLS, enforceSharing, fieldExceptions);
    }

    private static void validateExternalIdField(Schema.SObjectField externalIdField, List<SObject> records) {
        DescribeFieldResult fieldResult = externalIdField.getDescribe();
        if (!fieldResult.isExternalId() && !fieldResult.isIdLookup()) {
            throw new DmlException('Campo ' + String.valueOf(externalIdField) + ' no es un ID externo válido');
        }
    }

    private static void populateExistingRecordIds(List<SObject> records, Schema.SObjectField externalIdField) {
        Map<String, SObject> recordsByExternalId = new Map<String, SObject>();

        for (SObject record : records) {
            String externalIdValue = (String) record.get(externalIdField);
            if (recordsByExternalId.containsKey(externalIdValue)) {
                throw new DmlException('Registro duplicado para valor de ID externo: ' + externalIdValue);
            }
            recordsByExternalId.put(externalIdValue, record);
        }

        String fieldName = String.valueOf(externalIdField);
        String objectName = String.valueOf(records[0].getSObjectType().getDescribe().getName());
        String query = 'SELECT Id, ' + fieldName + ' FROM ' + objectName + ' WHERE ' + fieldName + ' IN :externalIds WITH SECURITY_ENFORCED';

        Set<String> externalIds = recordsByExternalId.keySet();
        List<SObject> existingRecords = Database.query(query);

        for (SObject existingRecord : existingRecords) {
            String externalIdValue = (String) existingRecord.get(externalIdField);
            SObject recordToUpdate = recordsByExternalId.get(externalIdValue);
            recordToUpdate.put('Id', existingRecord.Id);
        }
    }

    private static List<Database.UpsertResult> splitAndProcessUpsert(List<SObject> records, Boolean enforceCRUD,
        Boolean enforceFLS, Boolean enforceSharing,
        Set<String> fieldExceptions) {
        List<SObject> recordsToCreate = new List<SObject>();
        List<SObject> recordsToUpdate = new List<SObject>();
        Map<Integer, Integer> createIndexMap = new Map<Integer, Integer>();
        Map<Integer, Integer> updateIndexMap = new Map<Integer, Integer>();

        for (Integer i = 0; i < records.size(); i++) {
            SObject record = records[i];
            if (record.get('Id') == null) {
                createIndexMap.put(recordsToCreate.size(), i);
                recordsToCreate.add(record);
            } else {
                updateIndexMap.put(recordsToUpdate.size(), i);
                recordsToUpdate.add(record);
            }
        }

        List<Database.UpsertResult> results = new List<Database.UpsertResult>(records.size());

        if (!recordsToCreate.isEmpty()) {
            List<Database.SaveResult> createResults = create(recordsToCreate, getDefaultDMLOptions(),
                enforceCRUD, enforceFLS, enforceSharing, fieldExceptions);
            mapCreateResults(createResults, results, createIndexMap);
        }

        if (!recordsToUpdate.isEmpty()) {
            List<Database.SaveResult> updateResults = modify(recordsToUpdate, getDefaultDMLOptions(),
                enforceCRUD, enforceFLS, enforceSharing, fieldExceptions);
            mapUpdateResults(updateResults, results, updateIndexMap);
        }

        return results;
    }

    private static void mapCreateResults(List<Database.SaveResult> createResults, List<Database.UpsertResult> upsertResults,
        Map<Integer, Integer> indexMap) {
        for (Integer i = 0; i < createResults.size(); i++) {
            Integer originalIndex = indexMap.get(i);
            upsertResults.set(originalIndex, convertToUpsertResult(createResults[i], true));
        }
    }

    private static void mapUpdateResults(List<Database.SaveResult> updateResults, List<Database.UpsertResult> upsertResults,
        Map<Integer, Integer> indexMap) {
        for (Integer i = 0; i < updateResults.size(); i++) {
            Integer originalIndex = indexMap.get(i);
            upsertResults.set(originalIndex, convertToUpsertResult(updateResults[i], false));
        }
    }

    private static Map<String, Object> addFieldToMap(Object obj, String fieldName, Object fieldValue) {
        Map<String, Object> resultMap = (Map<String, Object>) JSON.deserialize(
            JSON.serialize(obj),
            Map<String, Object>.class
        );
        resultMap.put(fieldName, fieldValue);
        return resultMap;
    }

    private static Database.UpsertResult convertToUpsertResult(Database.SaveResult saveResult, Boolean isCreated) {
        Map<String, Object> resultMap = addFieldToMap(saveResult, 'created', isCreated);
        return (Database.UpsertResult) JSON.deserialize(JSON.serialize(resultMap), Database.UpsertResult.class);
    }

    private static Database.DMLOptions getDefaultDMLOptions() {
        Database.DMLOptions options = new Database.DMLOptions();
        options.optAllOrNone = true;
        return options;
    }

    private static DataExecutor getExecutor(Boolean enforceSharing) {
        return enforceSharing ? secureExecutor : bypassExecutor;
    }

    @TestVisible
    private static void injectExecutors(DataExecutor secure, DataExecutor bypass) {
        secureExecutor = secure;
        bypassExecutor = bypass;
    }

    // Inner Classes for Data Execution
    public abstract class DataExecutor {
        public abstract List<Database.SaveResult> doCreate(List<SObject> records, Database.DMLOptions options);
        public abstract List<Database.SaveResult> doModify(List<SObject> records, Database.DMLOptions options);
        public abstract List<Database.DeleteResult> doRemove(List<SObject> records, Boolean allOrNone);
        public abstract List<SObject> doRead(String query, Map<String, Object> parameters);
        public abstract Integer doCountQuery(String query, Map<String, Object> parameters);
        public abstract List<List<SObject>> doSearch(String sosl, Map<String, Object> parameters);
    }

    public with sharing class SecureDataExecutor extends DataExecutor {
        private ParameterBinder binder = new ParameterBinder();

        public override List<Database.SaveResult> doCreate(List<SObject> records, Database.DMLOptions options) {
            return Database.insert(records, options);
        }

        public override List<Database.SaveResult> doModify(List<SObject> records, Database.DMLOptions options) {
            return Database.update(records, options);
        }

        public override List<Database.DeleteResult> doRemove(List<SObject> records, Boolean allOrNone) {
            return Database.delete(records, allOrNone);
        }

        public override List<SObject> doRead(String query, Map<String, Object> parameters) {
            return Database.query(binder.bindParameters(query, parameters));
        }

        public override Integer doCountQuery(String query, Map<String, Object> parameters) {
            return Database.countQuery(binder.bindParameters(query, parameters));
        }

        public override List<List<SObject>> doSearch(String sosl, Map<String, Object> parameters) {
            return Search.query(binder.bindSOSLParameters(sosl, parameters));
        }
    }

    public without sharing class BypassDataExecutor extends DataExecutor {
        private ParameterBinder binder = new ParameterBinder();

        public override List<Database.SaveResult> doCreate(List<SObject> records, Database.DMLOptions options) {
            return Database.insert(records, options);
        }

        public override List<Database.SaveResult> doModify(List<SObject> records, Database.DMLOptions options) {
            return Database.update(records, options);
        }

        public override List<Database.DeleteResult> doRemove(List<SObject> records, Boolean allOrNone) {
            return Database.delete(records, allOrNone);
        }

        public override List<SObject> doRead(String query, Map<String, Object> parameters) {
            return Database.query(binder.bindParameters(query, parameters));
        }

        public override Integer doCountQuery(String query, Map<String, Object> parameters) {
            return Database.countQuery(binder.bindParameters(query, parameters));
        }

        public override List<List<SObject>> doSearch(String sosl, Map<String, Object> parameters) {
            return Search.query(binder.bindSOSLParameters(sosl, parameters));
        }
    }
}