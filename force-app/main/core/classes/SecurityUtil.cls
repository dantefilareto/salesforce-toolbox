/**
 * Utilidades centralizadas para validación de permisos CRUD y FLS.
 * Proporciona métodos seguros con manejo de excepciones específicas.
 */
public with sharing class SecurityUtil {
    private static Boolean checkCRUD = true;
    private static Boolean checkFLS = true;

    private SecurityUtil() {
        // Prevent instantiation
    }

    public static void checkCRUD(SecurityConstants.SecurityOperation operation, Schema.DescribeSObjectResult objectDescribe) {
        if (!checkCRUD || !SecurityConstants.isSecurityEnabled()) {
            return;
        }

        Boolean hasPermission = evaluateCRUDPermission(operation, objectDescribe);
        if (!hasPermission) {
            throw new CRUDException(operation, objectDescribe?.getName());
        }
    }

    public static void checkCRUD(SecurityConstants.SecurityOperation operation, String objectName) {
        MetadataCache cache = MetadataCache.getDescribe(objectName);
        checkCRUD(operation, cache);
    }

    public static void checkCRUD(SecurityConstants.SecurityOperation operation, Schema.SObjectType objectType) {
        MetadataCache cache = MetadataCache.getDescribe(objectType);
        checkCRUD(operation, cache);
    }

    public static void checkCRUD(SecurityConstants.SecurityOperation operation, MetadataCache cache) {
        if (cache?.objectDescribe != null) {
            checkCRUD(operation, cache.objectDescribe);
        }
    }

    public static void checkFLS(SecurityConstants.SecurityOperation operation, Schema.DescribeSObjectResult objectDescribe, 
                               Schema.DescribeFieldResult fieldDescribe) {
        if (!checkFLS || !SecurityConstants.isSecurityEnabled()) {
            return;
        }

        if (!fieldDescribe?.isPermissionable()) {
            return; // Campos no permisionables no requieren validación
        }

        // Los campos del sistema no requieren validación FLS
        if (SecurityConstants.SYSTEM_FIELDS.contains(fieldDescribe?.getName())) {
            return;
        }

        Boolean hasPermission = evaluateFLSPermission(operation, fieldDescribe);
        if (!hasPermission) {
            throw new FLSException(operation, objectDescribe?.getName(), fieldDescribe?.getName());
        }
    }

    public static void checkFLS(SecurityConstants.SecurityOperation operation, String objectName, String fieldName) {
        MetadataCache cache = MetadataCache.getDescribe(objectName);
        checkFLS(operation, cache, fieldName);
    }

    public static void checkFLS(SecurityConstants.SecurityOperation operation, Schema.SObjectType objectType, String fieldName) {
        MetadataCache cache = MetadataCache.getDescribe(objectType);
        checkFLS(operation, cache, fieldName);
    }

    public static void checkFLS(SecurityConstants.SecurityOperation operation, MetadataCache cache, String fieldName) {
        if (cache == null || String.isBlank(fieldName)) {
            return;
        }

        Schema.DescribeFieldResult fieldDescribe = cache.getFieldDescribe(fieldName);
        checkFLS(operation, cache.objectDescribe, fieldDescribe);
    }

    @TestVisible
    private static void setCRUDValidation(Boolean enabled) {
        checkCRUD = enabled;
    }

    @TestVisible
    private static void setFLSValidation(Boolean enabled) {
        checkFLS = enabled;
    }

    // Private Helper Methods
    private static Boolean evaluateCRUDPermission(SecurityConstants.SecurityOperation operation, Schema.DescribeSObjectResult objectDescribe) {
        if (objectDescribe == null) {
            return false;
        }

        switch on operation {
            when READ {
                return objectDescribe.isAccessible();
            }
            when CREATE {
                return objectDescribe.isCreateable();
            }
            when MODIFY {
                return objectDescribe.isUpdateable();
            }
            when REMOVE {
                return objectDescribe.isDeletable();
            }
            when UNREMOVE {
                return objectDescribe.isUndeletable();
            }
            when else {
                return false;
            }
        }
    }

    private static Boolean evaluateFLSPermission(SecurityConstants.SecurityOperation operation, Schema.DescribeFieldResult fieldDescribe) {
        if (fieldDescribe == null) {
            return false;
        }

        switch on operation {
            when READ {
                return fieldDescribe.isAccessible();
            }
            when CREATE {
                return fieldDescribe.isCreateable() || fieldDescribe.isCalculated();
            }
            when MODIFY {
                return fieldDescribe.isUpdateable() || fieldDescribe.isCalculated();
            }
            when REMOVE, UNREMOVE {
                return true; // FLS no aplica para operaciones de eliminación
            }
            when else {
                return false;
            }
        }
    }

    // Exception Classes
    public virtual class SecurityException extends Exception {
        public final SecurityConstants.SecurityOperation operation;
        public final String objectName;
        public final String fieldName;

        protected SecurityException(SecurityConstants.SecurityOperation operation, String objectName, String fieldName) {
            this.operation = operation;
            this.objectName = objectName;
            this.fieldName = fieldName;
        }
    }

    /**
     * Excepción específica para violaciones de permisos CRUD.
     */
    public class CRUDException extends SecurityException {
        public CRUDException(SecurityConstants.SecurityOperation operation, String objectName) {
            super(operation, objectName, null);
            
            String operationName = operation?.name()?.toLowerCase()?.capitalize();
            String message = String.format('Permiso "{0}" no permitido para objeto "{1}" para el usuario actual.', 
                                         new List<String>{ operationName, objectName });
            this.setMessage(message);
        }
    }

    /**
     * Excepción específica para violaciones de permisos FLS.
     */
    public class FLSException extends SecurityException {
        public FLSException(SecurityConstants.SecurityOperation operation, String objectName, String fieldName) {
            super(operation, objectName, fieldName);
            
            String operationName = operation?.name()?.toLowerCase()?.capitalize();
            String message = String.format('Permiso "{0}" no permitido para campo "{1}" en objeto "{2}" para el usuario actual.', 
                                         new List<String>{ operationName, fieldName, objectName });
            this.setMessage(message);
        }
    }
}
