/**
 * Parser y validador de consultas SOSL con validación automática de CRUD/FLS.
 * Soporta múltiples objetos en la cláusula RETURNING.
 */
public with sharing class SearchParser {
    private static final Pattern MAIN_PATTERN = Pattern.compile(
        '(?i)FIND.+?RETURNING (.+?)(?: WITH| LIMIT| UPDATE|$)'
    );
    private static final Pattern OBJECT_PATTERN = Pattern.compile(
        '(?i)(\\w+)(?: \\((.+?)(?: WHERE \\w+){0,1}\\))?(?:, )?'
    );

    private String fullQuery;
    private String queryPart;
    private SearchFrom fromObject;
    private final List<SearchField> fields;

    private SearchParser() {
        this.fields = new List<SearchField>();
    }

    public static List<SearchParser> parse(String soslQuery) {
        if (String.isBlank(soslQuery)) {
            throw new SearchException('La consulta SOSL no puede estar vacía');
        }

        try {
            return parseInternal(soslQuery);
        } catch (Exception e) {
            Logger.getInstance().log('SearchParser', Logger.Level.ERROR, 'Error parseando SOSL', JSON.serializePretty(e));
            throw new SearchException('Error parseando consulta SOSL: ' + e.getMessage());
        }
    }

    public void validateSecurity(Boolean validateCRUD, Boolean validateFLS) {
        if (!SecurityConstants.ENABLED || (!validateCRUD && !validateFLS)) {
            return;
        }

        try {
            if (validateCRUD) {
                this.fromObject?.validateCRUD();
            }

            if (validateFLS) {
                for (SearchField field : this.fields) {
                    field.validateFLS();
                }
            }
        } catch (SecurityException e) {
            Logger.getInstance().log('SearchParser', Logger.Level.ERROR, 'Error de seguridad en búsqueda', JSON.serializePretty(e));
            throw e;
        }
    }

    private static List<SearchParser> parseInternal(String soslQuery) {
        List<SearchParser> parsers = new List<SearchParser>();
        
        if (!SecurityConstants.ENABLED) {
            return parsers;
        }

        String normalizedQuery = soslQuery?.normalizeSpace();
        Matcher mainMatcher = MAIN_PATTERN.matcher(normalizedQuery);
        
        if (!mainMatcher.matches()) {
            throw new SearchException('Formato de consulta SOSL inválido');
        }

        String returningClause = mainMatcher.group(1);
        Matcher objectMatcher = OBJECT_PATTERN.matcher(returningClause);
        
        while (objectMatcher.find()) {
            SearchParser parser = new SearchParser();
            parser.fullQuery = normalizedQuery;
            parser.queryPart = objectMatcher.group(0);
            
            String objectName = objectMatcher.group(1);
            String fieldsClause = objectMatcher.group(2);
            
            parser.parseFromClause(objectName);
            parser.parseFieldsClause(fieldsClause);
            
            parsers.add(parser);
        }

        if (parsers.isEmpty()) {
            throw new SearchException('No se encontraron objetos válidos en la cláusula RETURNING');
        }

        return parsers;
    }

    private void parseFromClause(String objectName) {
        MetadataCache describe = MetadataCache.getDescribe(objectName);
        if (describe == null) {
            throw new SearchException('Objeto "' + objectName + '" no existe o no es accesible');
        }
        
        this.fromObject = new SearchFrom(describe);
    }

    private void parseFieldsClause(String fieldsClause) {
        if (String.isBlank(fieldsClause)) {
            return; // Sin campos específicos, SOSL retornará campos por defecto
        }

        String cleanFields = fieldsClause?.replaceAll('\\s', '');
        for (String fieldName : cleanFields.split(',')) {
            if (String.isNotBlank(fieldName)) {
                SearchField field = createSearchField(fieldName);
                if (field != null) {
                    this.fields.add(field);
                }
            }
        }
    }

    private SearchField createSearchField(String fieldName) {
        Schema.DescribeFieldResult fieldResult = this.fromObject?.objectDescribe?.getFieldDescribe(fieldName);
        
        if (fieldResult == null) {
            throw new SearchException('Campo "' + fieldName + '" no existe en objeto "' + this.fromObject?.objectDescribe?.objectName + '"');
        }

        return new SearchField(fieldResult, this.fromObject.objectDescribe.objectToken, fieldName);
    }

    public class SearchException extends Exception {}

    public class SearchField {
        public Schema.DescribeFieldResult fieldDescribe { get; private set; }
        public Schema.SObjectType objectType { get; private set; }
        public String fieldExpression { get; private set; }

        public SearchField(Schema.DescribeFieldResult fieldDescribe, Schema.SObjectType objectType, String fieldExpression) {
            this.fieldDescribe = fieldDescribe;
            this.objectType = objectType;
            this.fieldExpression = fieldExpression;
        }

        public void validateFLS() {
            SecurityUtil.checkFLS(SecurityConstants.SecurityOperation.READ, 
                                this.objectType?.getDescribe(), this.fieldDescribe);
        }
    }

    public class SearchFrom {
        private final MetadataCache objectDescribe;

        public SearchFrom(MetadataCache objectDescribe) {
            this.objectDescribe = objectDescribe;
        }

        public void validateCRUD() {
            SecurityUtil.checkCRUD(SecurityConstants.SecurityOperation.READ, this.objectDescribe);
        }
    }
}
