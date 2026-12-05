# ADR-0002: Java 21 y versión de Spring Boot

Estado: Propuesta, pendiente de confirmación del usuario (Q1). Bloquea T1.

## Contexto
El JDK por defecto de la máquina es 25; JDK 21 está disponible. Último Spring Boot 3.x en Maven Central: 3.5.16. Existe Spring Boot 4.x (4.2.0). La fecha de fin de soporte OSS de la línea 3.5 no está verificada con fuente primaria; debe comprobarse en spring.io antes de T1 y citarse aquí con enlace.

## Decisión
Compilar con `release=21` usando toolchain JDK 21. Partir de Spring Boot 3.5.16, según lo solicitado por el usuario. Spring Boot y el contexto de Spring se confinan a `api` y `app`. Excepción: `adapter-persistence` depende de `spring-jdbc` (`JdbcClient`, `TransactionTemplate`), sin contexto ni anotaciones de Spring (ver ADR-0006). Una migración a 4.x afecta a `api`, `app` y, en menor medida, a `adapter-persistence`.

## Alternativas
- Spring Boot 4.x: soporte vigente, pero cambia Spring Framework 7 y Jackson; más fricción con springdoc y otras librerías.
- JDK 25 como base: no solicitado; Java 21 es LTS y la base pedida.
- JDBC puro en `adapter-persistence` para no depender de Spring fuera de `api`/`app`: más código de transacción manual. Alternativa válida si el usuario la prefiere (decisión abierta de T0, ARQ-02).

## Consecuencias
Si 3.5 está fuera de soporte, habrá que migrar o aceptar el riesgo. La arquitectura lo hace barato. No se actualizan versiones sin motivo.
