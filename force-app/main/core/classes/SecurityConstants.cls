/**
 * Constantes y configuraciones globales del framework de seguridad.
 * Centraliza la configuración de validaciones CRUD/FLS.
 */
public with sharing class SecurityConstants {
    /**
     * Habilita/deshabilita todas las validaciones de seguridad del framework.
     * Puede ser configurado via Custom Settings para control declarativo.
     */
    public static Boolean ENABLED = true;

    /**
     * Nivel de logging por defecto para operaciones de seguridad.
     */
    public static System.LoggingLevel LOGGING_LEVEL = LoggingLevel.DEBUG;

    /**
     * Operaciones de seguridad soportadas por el framework.
     */
    public enum SecurityOperation {
        READ,
        CREATE,
        MODIFY,
        REMOVE,
        UNREMOVE
    }

    /**
     * Campos del sistema que no requieren validación FLS.
     */
    public static final Set<String> SYSTEM_FIELDS = new Set<String>{
        'Id',
        'CreatedById', 
        'CreatedDate',
        'LastModifiedById',
        'LastModifiedDate',
        'SystemModStamp',
        'CurrencyIsoCode'
    };

    /**
     * Configuración para diferentes métodos de validación FLS.
     * 1 = JSON serialization method
     * 2 = Restricted fields method  
     * 3 = Hybrid method (default - mejor performance)
     */
    public static Integer FLS_VALIDATION_METHOD = 3;

    /**
     * Máximo número de parámetros soportados en consultas dinámicas.
     */
    public static final Integer MAX_QUERY_PARAMETERS = 10;

    /**
     * Configuración de timeout para operaciones de cache.
     */
    public static final Integer CACHE_TIMEOUT_MINUTES = 60;

    /**
     * Habilita/deshabilita el cache de metadatos.
     */
    public static Boolean METADATA_CACHE_ENABLED = true;

    /**
     * Habilita/deshabilita logging de operaciones de seguridad.
     */
    public static Boolean SECURITY_LOGGING_ENABLED = true;

    private SecurityConstants() {
        // Prevent instantiation
    }

    /**
     * Inicializa configuraciones desde Custom Settings si están disponibles.
     */
    static {
        initializeFromSettings();
    }

    /**
     * Carga configuraciones desde Custom Settings.
     * Permite control declarativo de las configuraciones de seguridad.
     */
    private static void initializeFromSettings() {
        try {
            // Aquí se podría cargar desde Custom Settings
            // SecuritySettings__c settings = SecuritySettings__c.getOrgDefaults();
            // if (settings != null) {
            //     ENABLED = settings.CRUDFLS_Enabled__c ?? ENABLED;
            //     METADATA_CACHE_ENABLED = settings.Cache_Enabled__c ?? METADATA_CACHE_ENABLED;
            // }
        } catch (Exception e) {
            // Si falla la carga de settings, usar valores por defecto
            // Logger podría no estar disponible aún durante inicialización estática
        }
    }

    public static Boolean isSecurityEnabled() {
        return ENABLED;
    }

    public static Boolean isCacheEnabled() {
        return METADATA_CACHE_ENABLED;
    }

    public static Integer getFLSValidationMethod() {
        return FLS_VALIDATION_METHOD;
    }
}
