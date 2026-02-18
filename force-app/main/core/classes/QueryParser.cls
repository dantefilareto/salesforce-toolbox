/**
 * Parser y validador de consultas SOQL con validación automática de CRUD/FLS.
 * Soporta subconsultas, relaciones padre y funciones agregadas.
 */
public with sharing class QueryParser {
    private static final Pattern PARENT_PATTERN = Pattern.compile(
        '(?i)SELECT (.+?)((?:, \\(SELECT (?:.+?)\\)){0,3}?) FROM (\\w+)'
    );
    private static final Pattern SUBSELECT_PATTERN = Pattern.compile(
        '(?i)\\((SELECT .*? FROM (?:\\w+))\\)'
    );

    public final List<QueryField> fields { get; private set; }
    public final List<QueryFrom> froms { get; private set; }
    public final List<QueryParser> subSelects { get; private set; }
    public String soqlQuery { get; private set; }

    private QueryParser() {
        this.fields = new List<QueryField>();
        this.froms = new List<QueryFrom>();
        this.subSelects = new List<QueryParser>();
    }

    public static QueryParser parse(String soqlQuery) {
        if (String.isBlank(soqlQuery)) {
            throw new QueryException('La consulta SOQL no puede estar vacía');
        }

        try {
            return parseInternal(soqlQuery, null);
        } catch (Exception e) {
            Logger.getInstance().log('QueryParser', Logger.Level.ERROR, 'Error parseando SOQL', JSON.serializePretty(e));
            throw new QueryException('Error parseando consulta SOQL: ' + e.getMessage());
        }
    }

    public void validateSecurity(Boolean validateCRUD, Boolean validateFLS) {
        if (!SecurityConstants.ENABLED || (!validateCRUD && !validateFLS)) {
            return;
        }

        try {
            validateCRUDPermissions(validateCRUD);
            validateFLSPermissions(validateFLS);
            validateSubQueries(validateCRUD, validateFLS);
        } catch (SecurityException e) {
            Logger.getInstance().log('QueryParser', Logger.Level.ERROR, 'Error de seguridad en consulta', JSON.serializePretty(e));
            throw e;
        }
    }

    private static QueryParser parseInternal(String soqlQuery, QueryFrom parentFrom) {
        QueryParser parser = new QueryParser();
        parser.soqlQuery = soqlQuery?.normalizeSpace();

        if (!SecurityConstants.ENABLED) {
            return parser;
        }

        Matcher parentMatcher = PARENT_PATTERN.matcher(parser.soqlQuery);
        if (!parentMatcher.find()) {
            throw new QueryException('Formato de consulta SOQL inválido');
        }

        String fields = parentMatcher.group(1);
        String subSelects = parentMatcher.group(2);
        String fromObj = parentMatcher.group(3);

        parser.parseFromClause(fromObj, parentFrom);
        parser.parseFieldsClause(fields);
        parser.parseSubSelects(subSelects, parser.froms[0]);

        return parser;
    }

    private void parseFromClause(String fromObj, QueryFrom parentFrom) {
        QueryFrom fromAux = new QueryFrom();
        fromAux.fromExpression = fromObj;

        if (parentFrom == null) {
            fromAux.objectDescribe = MetadataCache.getDescribe(fromObj);
        } else {
            Schema.SObjectType childSOT = parentFrom.objectDescribe?.getChildSObject(fromObj);
            fromAux.objectDescribe = MetadataCache.getDescribe(childSOT);
            
            if (fromAux.objectDescribe == null) {
                throw new QueryException('Relación "' + fromObj + '" no existe');
            }
        }

        this.froms.add(fromAux);
    }

    private void parseFieldsClause(String fieldsClause) {
        for (String fieldExpr : fieldsClause.split(',')) {
            String cleanField = fieldExpr?.trim()?.substringBefore(' ');
            QueryField field = parseFieldExpression(cleanField, this.froms[0].objectDescribe);
            
            if (field != null) {
                this.fields.add(field);
            }
        }
    }

    private void parseSubSelects(String subSelectsClause, QueryFrom parentFrom) {
        if (String.isBlank(subSelectsClause)) {
            return;
        }

        Matcher subMatcher = SUBSELECT_PATTERN.matcher(subSelectsClause);
        while (subMatcher.find()) {
            String subSelect = subMatcher.group(1);
            this.subSelects.add(parseInternal(subSelect, parentFrom));
        }
    }

    private QueryField parseFieldExpression(String fieldExpression, MetadataCache describe) {
        if (String.isBlank(fieldExpression)) {
            return null;
        }

        // Extraer campo de funciones
        if (fieldExpression.contains('(') && fieldExpression.contains(')')) {
            fieldExpression = fieldExpression.substringBetween('(', ')');
        }

        if (String.isBlank(fieldExpression)) {
            return null;
        }

        String fieldPart = fieldExpression.substringBefore('.');
        Schema.DescribeFieldResult fieldResult = describe?.getFieldDescribe(fieldPart);

        if (fieldResult == null) {
            throw new QueryException('Campo "' + fieldPart + '" no existe en objeto "' + describe?.objectName + '"');
        }

        QueryField nextPart = null;
        if (fieldExpression.contains('.')) {
            String remainingExpression = fieldExpression.substringAfter('.');
            MetadataCache referencedDescribe = MetadataCache.getDescribe(fieldResult.getReferenceTo()[0]);
            nextPart = parseFieldExpression(remainingExpression, referencedDescribe);
        }

        return new QueryField(fieldResult, describe?.objectToken, fieldExpression, nextPart);
    }

    private void validateCRUDPermissions(Boolean validateCRUD) {
        if (!validateCRUD) return;

        Set<Schema.SObjectType> objectTypes = new Set<Schema.SObjectType>();
        
        for (QueryFrom fromAux : this.froms) {
            fromAux.validateCRUD();
        }

        for (QueryField field : this.fields) {
            objectTypes.addAll(field.getAllObjects());
        }

        for (Schema.SObjectType objectType : objectTypes) {
            SecurityUtil.checkCRUD(SecurityConstants.SecurityOperation.READ, objectType);
        }
    }

    private void validateFLSPermissions(Boolean validateFLS) {
        if (!validateFLS) return;

        for (QueryField field : this.fields) {
            field.validateFLS();
        }
    }

    private void validateSubQueries(Boolean validateCRUD, Boolean validateFLS) {
        for (QueryParser subQuery : this.subSelects) {
            subQuery.validateSecurity(validateCRUD, validateFLS);
        }
    }

    public class QueryException extends Exception {}

    public class QueryField {
        public Schema.DescribeFieldResult fieldDescribe { get; private set; }
        public Schema.SObjectType soType { get; private set; }
        public String fieldExpression { get; private set; }
        public QueryField nextPart { get; private set; }

        public QueryField(Schema.DescribeFieldResult fieldDescribe, Schema.SObjectType soType, 
                         String fieldExpression, QueryField nextPart) {
            this.fieldDescribe = fieldDescribe;
            this.soType = soType;
            this.fieldExpression = fieldExpression;
            this.nextPart = nextPart;
        }

        public void validateFLS() {
            SecurityUtil.checkFLS(SecurityConstants.SecurityOperation.READ, 
                                this.soType.getDescribe(), this.fieldDescribe);
            this.nextPart?.validateFLS();
        }

        public Set<Schema.SObjectType> getAllObjects() {
            Set<Schema.SObjectType> objects = new Set<Schema.SObjectType>{ this.soType };
            if (this.nextPart != null) {
                objects.addAll(this.nextPart.getAllObjects());
            }
            return objects;
        }
    }

    public class QueryFrom {
        private MetadataCache objectDescribe;
        public String fromExpression { get; private set; }

        public void validateCRUD() {
            SecurityUtil.checkCRUD(SecurityConstants.SecurityOperation.READ, this.objectDescribe);
        }
    }
}
