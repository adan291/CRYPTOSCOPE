# ADR-0011: IA opcional y no autoritativa (para MVP 3)

Estado: Propuesta (sin implementación en MVP 1)
## Decisión
El núcleo (discovery, riesgo, PQC) no depende de IA. El puerto `AiProvider` se crea en MVP 3. La IA solo lee Findings vía casos de uso de consulta, no escribe en ellos ni modifica Assessments, no ejecuta comandos, y no recibe código fuente sin autorización explícita por proyecto. Su salida se marca como no verificada y debe citar IDs de Findings; las citas inexistentes se descartan.