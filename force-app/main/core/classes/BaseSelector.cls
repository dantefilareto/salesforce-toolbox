/**
 * Clase base abstracta que implementa el patrón Selector para centralizar consultas SOQL
 * por objeto con validación automática de seguridad CRUD/FLS y reglas de compartición.
 * 
 * Proporciona métodos estándar para operaciones de consulta comunes y permite
 * extensibilidad a través de implementaciones específicas por objeto.
 */
public abstract with sharing class BaseSelector {
    private final Schema.SObjectType objectType;
    private final Boolean enforceCRUD;
    private final Boolean enforceFLS;
    private final Boolean enforceSharing;

    protected BaseSelector(Schema.SObjectType objectType, Boolean enforceCRUD,
        Boolean enforceFLS, Boolean enforceSharing) {
        this.objectType = objectType;
        this.enforceCRUD = enforceCRUD;
        this.enforceFLS = enforceFLS;
        this.enforceSharing = enforceSharing;
    }

    protected BaseSelector(Schema.SObjectType objectType) {
        this(objectType, true, true, true);
    }

    public abstract Set<String> getDefaultFields();

    public Schema.SObjectType getSObjectType() {
        return this.objectType;
    }

    public String getSObjectName() {
        return this.objectType?.getDescribe()?.getName();
    }

    public Boolean isEnforcingCRUD() {
        return this.enforceCRUD;
    }

    public Boolean isEnforcingFLS() {
        return this.enforceFLS;
    }

    public Boolean isEnforcingSharing() {
        return this.enforceSharing;
    }

    public String getDefaultQuery() {
        return buildQuery(getDefaultFields());
    }

    public String buildQuery(Set<String> queryFields) {
        if (queryFields?.isEmpty() != false) {
            throw new SelectorException('Los campos de consulta no pueden estar vacíos');
        }

        Set<String> fieldsToQuery = new Set<String>(queryFields);
        fieldsToQuery.add('Id'); // Siempre incluir Id

        List<String> fieldList = new List<String>(fieldsToQuery);
        return String.format('SELECT {0} FROM {1}',
            new List<String>{
                String.join(fieldList, ', '), getSObjectName()
            });
    }

    public virtual List<SObject> getAllRecords() {
        try {
            String query = getDefaultQuery() + ' LIMIT 2000';
            return DataManager.read(query, new Map<String, Object>(),
                this.enforceCRUD, this.enforceFLS, this.enforceSharing);
        } catch (Exception e) {
            handleQueryException('getAllRecords', e);
            throw e;
        }
    }

    public virtual SObject getRecordById(Id recordId) {
        return getRecordById(recordId, new Set<String>(), true);
    }

    public virtual SObject getRecordById(Id recordId, Set<String> additionalFields) {
        return getRecordById(recordId, additionalFields, false);
    }

    public virtual SObject getRecordById(Id recordId, Set<String> queryFields, Boolean includeDefaults) {
        if (recordId == null) {
            return null;
        }

        if (recordId.getSobjectType() != this.objectType) {
            throw new SelectorException('El ID proporcionado no corresponde al tipo de objeto ' + getSObjectName());
        }

        try {
            Set<String> fieldsToQuery = buildFieldSet(queryFields, includeDefaults);
            String query = buildQuery(fieldsToQuery) + ' WHERE Id = :recordId LIMIT 1';

            List<SObject> results = DataManager.read(query,
                new Map<String, Object>{
                    'recordId' => recordId
                },
                this.enforceCRUD, this.enforceFLS, this.enforceSharing);

            return results?.isEmpty() == false ? results[0] : null;
        } catch (Exception e) {
            handleQueryException('getRecordById', e);
            throw e;
        }
    }

    public virtual List<SObject> getRecordsByIds(Set<Id> recordIds) {
        return getRecordsByIds(recordIds, new Set<String>(), true);
    }

    public virtual List<SObject> getRecordsByIds(Set<Id> recordIds, Set<String> additionalFields) {
        return getRecordsByIds(recordIds, additionalFields, false);
    }

    public virtual List<SObject> getRecordsByIds(Set<Id> recordIds, Set<String> queryFields, Boolean includeDefaults) {
        if (recordIds?.isEmpty() != false) {
            return new List<SObject>();
        }

        try {
            Set<String> fieldsToQuery = buildFieldSet(queryFields, includeDefaults);
            String query = buildQuery(fieldsToQuery) + ' WHERE Id IN :recordIds';

            return DataManager.read(query,
                new Map<String, Object>{
                    'recordIds' => recordIds
                },
                this.enforceCRUD, this.enforceFLS, this.enforceSharing);
        } catch (Exception e) {
            handleQueryException('getRecordsByIds', e);
            throw e;
        }
    }

    public virtual List<SObject> findRecordsByName(String searchTerm) {
        if (String.isBlank(searchTerm)) {
            return new List<SObject>();
        }

        try {
            return performSOSLSearch(searchTerm, 'NAME');
        } catch (Exception e) {
            handleQueryException('findRecordsByName', e);
            throw e;
        }
    }

    public virtual List<SObject> findRecordsByEmail(String email) {
        if (String.isBlank(email)) {
            return new List<SObject>();
        }

        try {
            return performSOSLSearch(email, 'EMAIL');
        } catch (Exception e) {
            handleQueryException('findRecordsByEmail', e);
            throw e;
        }
    }

    public virtual List<SObject> findRecordsByAll(String searchTerm) {
        if (String.isBlank(searchTerm)) {
            return new List<SObject>();
        }

        try {
            return performSOSLSearch(searchTerm, 'ALL');
        } catch (Exception e) {
            handleQueryException('findRecordsByAll', e);
            throw e;
        }
    }

    protected List<SObject> executeQuery(String query, Map<String, Object> parameters) {
        try {
            return DataManager.read(query, parameters ?? new Map<String, Object>(),
                this.enforceCRUD, this.enforceFLS, this.enforceSharing);
        } catch (Exception e) {
            handleQueryException('executeQuery', e);
            throw e;
        }
    }

    protected Integer executeCountQuery(String query, Map<String, Object> parameters) {
        try {
            return DataManager.countQuery(query, parameters ?? new Map<String, Object>(),
                this.enforceCRUD, this.enforceFLS, this.enforceSharing);
        } catch (Exception e) {
            handleQueryException('executeCountQuery', e);
            throw e;
        }
    }

    // Métodos privados de utilidad
    private Set<String> buildFieldSet(Set<String> queryFields, Boolean includeDefaults) {
        Set<String> fieldsToQuery = new Set<String>();

        if (includeDefaults) {
            fieldsToQuery.addAll(getDefaultFields());
        }

        if (queryFields?.isEmpty() == false) {
            fieldsToQuery.addAll(queryFields);
        }

        return fieldsToQuery;
    }

    private List<SObject> performSOSLSearch(String searchTerm, String searchScope) {
        Set<String> defaultFields = getDefaultFields();
        defaultFields.add('Id');
        List<String> fieldList = new List<String>(defaultFields);

        String soslQuery = String.format('FIND :searchTerm IN {0} FIELDS RETURNING {1} ({2})',
            new List<String>{
                searchScope,
                getSObjectName(),
                String.join(fieldList, ', ')
            });

        List<List<SObject>> searchResults = DataManager.search(soslQuery,
            new Map<String, Object>{
                'searchTerm' => searchTerm
            },
            this.enforceCRUD, this.enforceFLS, this.enforceSharing);

        return searchResults?.isEmpty() == false ? searchResults[0] : new List<SObject>();
    }

    private void handleQueryException(String methodName, Exception e) {
        String errorMessage = String.format('Error en {0}.{1}: {2}',
            new List<String>{
                getSObjectName() + 'Selector', methodName, e.getMessage()
            });

        if (SecurityConstants.SECURITY_LOGGING_ENABLED) {
            Logger.getInstance().log(getSObjectName() + 'Selector', Logger.Level.ERROR, errorMessage, JSON.serializePretty(e));
        }
    }

    /**
     * Excepción específica para errores del selector.
     */
    public class SelectorException extends Exception {
    }
}
