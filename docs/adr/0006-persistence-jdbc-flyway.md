# ADR-0006: Persistencia con Spring JDBC y Flyway, sin JPA

Estado: Propuesta
## Contexto
Dominio inmutable, consultas filtradas y paginadas sobre hallazgos, necesidad de que el dominio no tenga anotaciones de persistencia.
## Decisión
PostgreSQL, Flyway, `JdbcClient`. Atributos de Finding en tabla hija. Testcontainers para pruebas.
## Alternativas
- JPA/Hibernate: mapeo e identidad de entidades innecesarios; riesgo de filtrar anotaciones.
- JSONB para todo el Finding: filtrado menos fiable y esquema implícito.
## Consecuencias
SQL escrito a mano y mantenido. Más control y trazabilidad.