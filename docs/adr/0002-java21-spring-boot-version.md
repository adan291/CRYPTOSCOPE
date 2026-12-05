# ADR-0002: Java 21 y versión de Spring Boot

Estado: Propuesta, pendiente de confirmación del usuario (Q1)
## Contexto
El JDK por defecto de la máquina es 25; JDK 21 está disponible. Último Spring Boot 3.x en Maven Central: 3.5.16. Existe Spring Boot 4.x (4.2.0). Mi recuerdo es que la línea 3.5 pierde soporte OSS a mediados de 2026; no está verificado con fuente primaria y la fecha actual es 2026-12-05.
## Decisión
Compilar con `release=21` usando toolchain JDK 21. Partir de Spring Boot 3.5.16 como pediste, confinando Spring a `api` y `app` para que migrar a 4.x afecte solo a esos módulos. Antes de T1, confirmar el estado de soporte en spring.io.
## Alternativas
- Spring Boot 4.x: soporte vigente, pero cambia Spring Framework 7 y Jackson; más fricción con springdoc y otras librerías.
- JDK 25 como base: no solicitado; Java 21 es LTS y la base pedida.
## Consecuencias
Si 3.5 está fuera de soporte, habrá que migrar o aceptar el riesgo. La arquitectura lo hace barato. No se actualizan versiones sin motivo.