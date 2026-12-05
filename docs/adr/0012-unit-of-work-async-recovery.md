# ADR-0012: Unidad de trabajo, ejecución asíncrona y recuperación

Estado: Propuesta (nueva en T0, objeciones ARQ-01, ARQ-03, ARQ-04)

## Contexto
`application` no usa Spring, así que no puede declarar transacciones. Un análisis puede producir muchos Findings y debe escribirse completo o no escribirse. La ejecución es asíncrona con un ejecutor en memoria, que se pierde al reiniciar. Sin control en BD, dos peticiones simultáneas pueden crear dos Runs activos.

## Decisión
- `AnalysisRun` es un agregado ligero (estado, causa, cobertura, advertencias). Findings y DependencyRefs se referencian por `runId` y se escriben como resultado inmutable.
- Puertos: `AnalysisRunRepository` (create, `markRunning`, `markFailed`, `failAllActive`, lectura), `RunResultStore.saveResult(...)` atómico con inserción por lotes, y `FindingQuery` de solo lectura. La transacción vive en `adapter-persistence`.
- Exclusión: índice único parcial `analysis_run(project_id) WHERE status IN ('PENDING','RUNNING')`; la violación se traduce a 409.
- `AnalysisDispatcher.submit(RunId)` es un puerto de `application` implementado en `app` con un `ExecutorService` acotado (pool 1, cola pequeña). Cola llena: Run `FAILED(QUEUE_FULL)` y 503 con `Retry-After`. `ExecuteAnalysis` es síncrono.
- Al arrancar, los Runs `PENDING` y `RUNNING` pasan a `FAILED(INTERRUPTED)`.
- Agotar el tiempo total produce `COMPLETED_WITH_WARNINGS` con resultados parciales, nunca `FAILED`.

## Alternativas
- Cola persistente o broker: reanudaría Runs tras un reinicio, pero añade infraestructura sin necesidad en MVP 1.
- Comprobar en `application` antes de insertar: tiene carrera. Rechazada.

## Consecuencias
Un reinicio pierde los análisis en curso, que el usuario relanza. La atomicidad se prueba en T21.
