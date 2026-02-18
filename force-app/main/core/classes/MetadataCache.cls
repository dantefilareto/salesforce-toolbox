/**
 * Cache optimizado de metadatos de objetos y campos para mejorar performance
 * en validaciones de seguridad. Reemplaza múltiples llamadas a describe.
 */
public with sharing class MetadataCache {
    private static final Map<Schema.SObjectType, MetadataCache> CACHE = new Map<Schema.SObjectType, MetadataCache>();
    
    private final Map<String, Schema.SObjectField> fieldTokens = new Map<String, Schema.SObjectField>();
    private final Map<String, Schema.DescribeFieldResult> fieldDescribes = new Map<String, Schema.DescribeFieldResult>();
    private final Map<String, Schema.SObjectType> childObjects = new Map<String, Schema.SObjectType>();
    private final Map<SecurityConstants.SecurityOperation, Set<String>> restrictedFields = new Map<SecurityConstants.SecurityOperation, Set<String>>();
    private Map<String, Schema.RecordTypeInfo> recordTypes;

    private final String currentNamespace;
    
    public Schema.SObjectType objectToken { get; private set; }
    public Schema.DescribeSObjectResult objectDescribe { get; private set; }
    public String objectName { get; private set; }

    private MetadataCache(Schema.SObjectType objectType) {
        this.objectToken = objectType;
        this.objectDescribe = objectType?.getDescribe();
        this.objectName = String.valueOf(this.objectToken);
        this.currentNamespace = getCurrentNamespace();
    }

    public static MetadataCache getDescribe(String objectName) {
        if (String.isBlank(objectName)) {
            return null;
        }

        Schema.SObjectType objectType = getObjectTypeFromName(objectName);
        return getDescribe(objectType);
    }

    public static MetadataCache getDescribe(Schema.SObjectType objectType) {
        if (objectType == null) {
            return null;
        }

        if (!SecurityConstants.isCacheEnabled()) {
            return new MetadataCache(objectType);
        }

        if (!CACHE.containsKey(objectType)) {
            CACHE.put(objectType, new MetadataCache(objectType));
        }
        
        return CACHE.get(objectType);
    }

    public Schema.SObjectField getFieldToken(String fieldName) {
        if (String.isBlank(fieldName)) {
            return null;
        }

        Schema.SObjectField token = this.fieldTokens.get(fieldName);
        
        if (token == null) {
            token = findFieldToken(fieldName);
            if (token != null) {
                this.fieldTokens.put(fieldName, token);
            }
        }

        return token;
    }

    public Schema.DescribeFieldResult getFieldDescribe(String fieldName) {
        if (String.isBlank(fieldName)) {
            return null;
        }

        if (!this.fieldDescribes.containsKey(fieldName)) {
            Schema.SObjectField token = getFieldToken(fieldName);
            if (token != null) {
                this.fieldDescribes.put(fieldName, token.getDescribe());
            }
        }
        
        return this.fieldDescribes.get(fieldName);
    }

    public Schema.SObjectType getChildSObject(String relationshipName) {
        if (String.isBlank(relationshipName)) {
            return null;
        }

        if (!this.childObjects.containsKey(relationshipName)) {
            populateChildObjects();
        }

        Schema.SObjectType childType = this.childObjects.get(relationshipName);
        
        // Intentar con namespace si no se encuentra
        if (childType == null && String.isNotBlank(this.currentNamespace)) {
            childType = this.childObjects.get(this.currentNamespace + '__' + relationshipName);
        }

        return childType;
    }

    public Set<String> getRestrictedFields(SecurityConstants.SecurityOperation operation) {
        if (operation == null) {
            return new Set<String>();
        }

        if (!this.restrictedFields.containsKey(operation)) {
            populateRestrictedFields();
        }
        
        return this.restrictedFields.get(operation) ?? new Set<String>();
    }

    public Id getRecordTypeId(String recordTypeName) {
        if (String.isBlank(recordTypeName)) {
            throw new MetadataCacheException('Nombre de tipo de registro no puede estar vacío');
        }

        if (this.recordTypes == null) {
            this.recordTypes = this.objectDescribe?.getRecordTypeInfosByName();
        }

        Schema.RecordTypeInfo recordTypeInfo = this.recordTypes?.get(recordTypeName);
        if (recordTypeInfo != null) {
            return recordTypeInfo.getRecordTypeId();
        }

        throw new RecordTypeNotFoundException('Tipo de registro "' + recordTypeName + '" no encontrado para objeto "' + this.objectName + '"');
    }

    public List<SelectOption> getPicklistOptions(String fieldName) {
        List<SelectOption> options = new List<SelectOption>();
        
        Schema.DescribeFieldResult fieldResult = getFieldDescribe(fieldName);
        if (fieldResult?.getType() == Schema.DisplayType.PICKLIST || 
            fieldResult?.getType() == Schema.DisplayType.MULTIPICKLIST) {
            
            for (Schema.PicklistEntry entry : fieldResult.getPicklistValues()) {
                if (entry.isActive()) {
                    options.add(new SelectOption(entry.getValue(), entry.getLabel()));
                }
            }
        }

        return options;
    }

    public Schema.SObjectType getParentSObject(String fieldName) {
        Schema.DescribeFieldResult fieldResult = getFieldDescribe(fieldName);
        
        if (fieldResult == null) {
            return null;
        }

        List<Schema.SObjectType> references = fieldResult.getReferenceTo();
        return references?.isEmpty() == false ? references[0] : null;
    }

    public Schema.DescribeFieldResult getFieldDescribeWithHierarchy(String fieldExpression) {
        if (String.isBlank(fieldExpression)) {
            return null;
        }

        // Si contiene funciones agregadas, no intentar procesarlo
        if (fieldExpression.contains('(')) {
            return null;
        }

        if (!fieldExpression.contains('.')) {
            return getFieldDescribe(fieldExpression);
        }

        String relationshipField = fieldExpression.substringBefore('.');
        String remainingExpression = fieldExpression.substringAfter('.');
        
        Schema.SObjectType parentType = getParentSObject(relationshipField);
        if (parentType == null) {
            return null;
        }

        MetadataCache parentCache = getDescribe(parentType);
        return parentCache?.getFieldDescribeWithHierarchy(remainingExpression);
    }

    // Private Helper Methods
    private static Schema.SObjectType getObjectTypeFromName(String objectName) {
        try {
            Type candidateType = Type.forName(objectName);
            if (candidateType != null && SObject.class.isAssignableFrom(candidateType)) {
                return ((SObject) candidateType.newInstance()).getSObjectType();
            }
        } catch (Exception e) {
            // Si falla, retornar null
        }
        
        return null;
    }

    private Schema.SObjectField findFieldToken(String fieldName) {
        Map<String, Schema.SObjectField> fieldMap = this.objectDescribe?.fields?.getMap();
        if (fieldMap == null) {
            return null;
        }

        Schema.SObjectField token = fieldMap.get(fieldName);
        
        // Intentar con namespace si no se encuentra
        if (token == null && String.isNotBlank(this.currentNamespace)) {
            token = fieldMap.get(this.currentNamespace + '__' + fieldName);
        }

        // Intentar conversión de relación (__r a __c)
        if (token == null && fieldName.endsWith('__r')) {
            String foreignKeyName = fieldName.replace('__r', '__c');
            token = fieldMap.get(foreignKeyName);
            
            if (token == null && String.isNotBlank(this.currentNamespace)) {
                token = fieldMap.get(this.currentNamespace + '__' + foreignKeyName);
            }
        }

        // Intentar agregar 'Id' para campos de relación estándar
        if (token == null && !fieldName.endsWith('Id')) {
            token = fieldMap.get(fieldName + 'Id');
        }

        return token;
    }

    private void populateChildObjects() {
        List<Schema.ChildRelationship> childRelationships = this.objectDescribe?.getChildRelationships();
        if (childRelationships == null) {
            return;
        }

        for (Schema.ChildRelationship relationship : childRelationships) {
            String relationshipName = relationship.getRelationshipName();
            if (String.isNotBlank(relationshipName)) {
                this.childObjects.put(relationshipName, relationship.getChildSObject());
            }
        }
    }

    private void populateRestrictedFields() {
        Set<String> readRestricted = new Set<String>();
        Set<String> createRestricted = new Set<String>();
        Set<String> modifyRestricted = new Set<String>();

        Map<String, Schema.SObjectField> fieldMap = this.objectDescribe?.fields?.getMap();
        if (fieldMap == null) {
            return;
        }

        for (Schema.SObjectField field : fieldMap.values()) {
            Schema.DescribeFieldResult fieldResult = field.getDescribe();
            
            if (fieldResult.isPermissionable()) {
                String fieldName = fieldResult.getName();
                
                if (!fieldResult.isAccessible()) {
                    readRestricted.add(fieldName);
                }
                
                if (!fieldResult.isCreateable() &&!fieldResult.isCalculated()) {
                    createRestricted.add(fieldName);
                }
                
                if (!fieldResult.isUpdateable() && !fieldResult.isCalculated()) {
                    modifyRestricted.add(fieldName);
                }
            }
        }

        this.restrictedFields.put(SecurityConstants.SecurityOperation.READ, readRestricted);
        this.restrictedFields.put(SecurityConstants.SecurityOperation.CREATE, createRestricted);
        this.restrictedFields.put(SecurityConstants.SecurityOperation.MODIFY, modifyRestricted);
    }

    private static String getCurrentNamespace() {
        String className = MetadataCache.class.getName();
        return className.contains('.') ? className.substringBefore('.') : '';
    }

    // Exception Classes
    public class MetadataCacheException extends Exception {}
    public class RecordTypeNotFoundException extends Exception {}
}
