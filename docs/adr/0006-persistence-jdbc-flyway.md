# ADR-0006: Persistencia con Spring JDBC y Flyway, sin JPA

Estado: Propuesta (revisada en T0)

## Contexto
Dominio inmutable, consultas filtradas y paginadas sobre hallazgos, necesidad de que el dominio no tenga anotaciones de persistencia.

## Decisión
PostgreSQL, Flyway, `JdbcClient` y `TransactionTemplate` de `spring-jdbc`, usados sin contexto ni anotaciones de Spring dentro de `adapter-persistence` (es la única excepción a «Spring solo en `api` y `app`», ADR-0002). Atributos de Finding en tabla hija. La escritura del resultado de un Run es atómica en `RunResultStore.saveResult` (ADR-0012). Testcontainers para pruebas.

## Alternativas
- JPA/Hibernate: mapeo e identidad de entidades innecesarios; riesgo de filtrar anotaciones.
- JSONB para todo el Finding: filtrado menos fiable y esquema implícito.
- JDBC puro sin `spring-jdbc`: evita la dependencia de Spring en el adaptador a cambio de gestionar transacciones y mapeo a mano.

## Consecuencias
SQL escrito a mano y mantenido. Más control y trazabilidad. `adapter-persistence` se ve afectado por una migración de Spring Framework 6 a 7.
