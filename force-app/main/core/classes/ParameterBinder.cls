/**
 * Utilidad para vincular parámetros dinámicos en consultas SOQL y SOSL.
 * Reemplaza nombres de parámetros por referencias posicionales (p0, p1, etc.)
 * manteniendo los valores accesibles a través de propiedades getter.
 */
public with sharing class ParameterBinder {
    private Map<String, Object> parameters;
    private Map<String, String> parameterMappings;

    public Object p0 { get {return parameters?.get(parameterMappings?.get('p0'));} }
    public Object p1 { get {return parameters?.get(parameterMappings?.get('p1'));} }
    public Object p2 { get {return parameters?.get(parameterMappings?.get('p2'));} }
    public Object p3 { get {return parameters?.get(parameterMappings?.get('p3'));} }
    public Object p4 { get {return parameters?.get(parameterMappings?.get('p4'));} }
    public Object p5 { get {return parameters?.get(parameterMappings?.get('p5'));} }
    public Object p6 { get {return parameters?.get(parameterMappings?.get('p6'));} }
    public Object p7 { get {return parameters?.get(parameterMappings?.get('p7'));} }
    public Object p8 { get {return parameters?.get(parameterMappings?.get('p8'));} }
    public Object p9 { get {return parameters?.get(parameterMappings?.get('p9'));} }

    public String bindParameters(String query, Map<String, Object> params) {
        return bindInternal(query, params, Pattern.compile('(?i)(?:<|>|<=|>=|=|IN|LIKE|LIMIT)\\s{0,1}:\\s{0,1}(\\w+)\\s{0,1}'));
    }

    public String bindSOSLParameters(String sosl, Map<String, Object> params) {
        return bindInternal(sosl, params, Pattern.compile('(?i):\\s{0,1}(\\w+)\\s{0,1}'));
    }

    private String bindInternal(String query, Map<String, Object> params, Pattern pattern) {
        this.parameters = params ?? new Map<String, Object>();
        this.parameterMappings = new Map<String, String>();

        Set<String> processedParams = new Set<String>();
        String result = query;
        Integer paramIndex = 0;

        Matcher matcher = pattern.matcher(query);

        while (matcher.find() && paramIndex < 10) {
            String paramName = matcher.group(1);

            if (!processedParams.contains(paramName)) {
                String newParam = 'p' + paramIndex;
                this.parameterMappings.put(newParam, paramName);
                processedParams.add(paramName);
                result = result.replaceAll(paramName, newParam);
                paramIndex++;
            }
        }

        return result;
    }
}