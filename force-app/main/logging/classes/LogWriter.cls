/**
 * Interface para implementar diferentes estrategias de escritura de logs.
 * Permite extensibilidad del sistema de logging mediante implementaciones personalizadas.
 */
public interface LogWriter {
    void write(List<LogMessage> messages);
}
