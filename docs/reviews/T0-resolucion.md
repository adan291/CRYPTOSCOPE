# T0 — Resolución de objeciones

Informes de origen: `T0-arquitectura.md` (ARQ, 16), `T0-seguridad-criptografia.md` (SEC, 18), `T0-calidad-testing.md` (QA, 18). Total: 52 objeciones.

Resultado: 36 aceptadas, 16 aceptadas en parte (la parte no aceptada se rechaza o se aplaza con la justificación indicada), 0 rechazadas por completo, 0 aplazadas por completo.

Documentos modificados: `.kiro/specs/cryptoscope/requirements.md` (req), `design.md` (dis), `tasks.md` (tar), ADR-0001, 0002, 0005, 0006, 0008, 0009, 0010 y los nuevos ADR-0012 y ADR-0013.

## Decisiones que requieren confirmación del usuario

Se han aplicado con un valor por defecto. Cambiarlas antes de T1 es barato.

| Tema | Valor aplicado | Alternativa | Objeción |
|---|---|---|---|
| Spring en `adapter-persistence` | `spring-jdbc` sin contexto (excepción documentada en ADR-0002/0006) | JDBC puro, sin Spring fuera de `api`/`app` | ARQ-02 |
| Versión de Spring Boot y token (Q1, Q2) | Siguen pendientes; T1 bloqueada hasta cerrarlas | — | ARQ-16 |
| Quién etiqueta el corpus de calidad | Alguien distinto de quien implementa la regla, antes de ejecutar la herramienta | El propio usuario, o un agente revisor separado con guía de etiquetado | QA-03 |
| `new java.util.Random` en el inventario | Detectado por defecto como `PRESENCE`, filtrable por categoría | Solo bajo opción explícita | SEC-04 |
| Alcance añadido: FR-038 y regla TLS-004 (TrustManager/HostnameVerifier propios) | Incluido en MVP 1 (T17) | Aplazar a MVP 2 | SEC-05 |
| Escucha fuera de loopback | Permitida solo con `allow-non-loopback=true`, sin exigir TLS | Exigir TLS además del flag | SEC-16 |

## Tabla de resolución

| Id | Decisión | Justificación | Documento y sección modificados |
|---|---|---|---|
| ARQ-01 | Aceptada | La raíz de agregado era nominal y la atomicidad no tenía dueño. Se separan `AnalysisRunRepository`, `RunResultStore` (atómico) y `FindingQuery`. | dis §2 (puertos), §3, §7; ADR-0012; tar T20, T21 |
| ARQ-02 | Aceptada (pendiente de confirmación) | Contradicción real entre ADR-0002 y ADR-0006. Se elige `spring-jdbc` sin contexto como excepción explícita; JDBC puro queda como alternativa. | dis §2, §7; ADR-0002, ADR-0006; tar T2 |
| ARQ-03 | Aceptada | Runs `PENDING` huérfanos bloqueaban el proyecto para siempre y el 409 tenía carrera. Se añaden recuperación de `PENDING`, índice único parcial, `AnalysisDispatcher` y FR-018 (cola llena, 503). | req FR-012, FR-013, FR-018; dis §2, §5, §7; ADR-0012; tar T20, T22 |
| ARQ-04 | Aceptada | Faltaban causa de fallo y tipos de advertencia. Se añaden `FailureCause`, `WarningType` y la regla de que el tiempo total agotado da `COMPLETED_WITH_WARNINGS`. | req FR-011, FR-016; dis §3; tar T6 |
| ARQ-05 | Aceptada | `startColumn` no existía en el modelo, había colisiones en la misma línea y `ruleVersion` rompía la estabilidad. Nueva fórmula con columnas y `ordinal`, sin `ruleVersion`; clave `(run_id, id)`. | req FR-028; dis §3, §6, §7, §10; ADR-0013; tar T3, T4 |
| ARQ-06 | Aceptada | Dos modelos para lo mismo. Las dependencias son solo `DependencyRef` (con `RuleRef` e id determinista); se elimina `DEPENDENCY` de `Category`. | req glosario, FR-030; dis §3, §8; ADR-0013; tar T3, T18 |
| ARQ-07 | Aceptada | Puerto único `ArtifactAnalyzer` con firma; módulo renombrado a `adapter-analysis`; `DetectionRuleMatcher` declarado interno. | dis §2, §4; ADR-0001; req NFR-005; tar T1 |
| ARQ-08 | Aceptada | `ProjectSource` tiene `validate` y `open` en streaming con revalidación; `sourceHash` pasa a `domain`. | req FR-004; dis §2, §3, §5; tar T6, T7, T8 |
| ARQ-09 | Aceptada en parte | `Redactor` y `LogSanitizer` en `domain`, y `Evidence` solo acepta `RedactedExcerpt`. No se añade regla ArchUnit: el constructor no público ya lo impide en compilación. | dis §3; tar T3, T9 |
| ARQ-10 | Aceptada | `Report` y `report_artifact` contradecían un `contentHash` único. Se eliminan; el renderer devuelve el hash y la API lo expone en `X-Content-Hash`. | dis §2, §3, §6, §7, §10; ADR-0010; tar T26 |
| ARQ-11 | Aceptada en parte | Se añade la tabla regla → categorías → FR, se separa `Mac` (JCA-006) de `SecretKeyFactory/KeyFactory` (JCA-009) y se incorporan `SSLParameters` y `new Random` a FR-021. Se mantiene `KEY_DERIVATION` en lugar de eliminarla: la emite JCA-009 según el catálogo (SEC-02). | req glosario, FR-021; dis §3, §8; tar T15 |
| ARQ-12 | Aceptada | Un `ProjectSource` real en tests de `application` violaba NFR-003. Dobles en memoria con tests de contrato; integración real en `app`. | req NFR-003; dis §11; tar T2, T20, T21, T22 |
| ARQ-13 | Aceptada | Los metadatos de reglas se añaden en cada tarea de regla; T11 prueba la validación con un catálogo sintético. | tar T11; ADR-0008 |
| ARQ-14 | Aceptada | Referencia T22 corregida a T34; grafo de dependencias explícito; T20 define los puertos; FR-002 en T23. | req §4; tar T20, T23, dependencias |
| ARQ-15 | Aceptada | Tipos colapsados en `SemVer` y `Sha256`; `Report` eliminado; `DetectionRule`/`Ruleset` pasan a `application` y el dominio solo tiene `RuleId`, `SemVer`, `RuleRef`. | dis §3; tar T5, T11 |
| ARQ-16 | Aceptada en parte | Nuevos ADR-0012 y ADR-0013; ADR-0002 reescrito sin primera persona y con la verificación de soporte como condición de T1. Rechazado crear una tarea T0b: renumerar o añadir tareas fuera de secuencia complica la trazabilidad; basta la condición en la cabecera de tasks.md. Aplazado a MVP 2 renombrar el estado `INSUFFICIENT_INFO` de `Assessment`: no hay código de `Assessment` en MVP 1. | ADR-0002, ADR-0012, ADR-0013; tar cabecera |
| SEC-01 | Aceptada en parte | Gramática de transformaciones definida (1 o 3 componentes, `NOT_APPLICABLE`, tipos `CIPHER`/`AEAD`/`WRAP`/`PBE`, atributos `prf` y `cipher` en PBE) y fixtures en T14. Aplazado el atributo `purpose` por `WRAP_MODE`: exige asociar `init` con `getInstance`, ya limitado a FR-022. | req FR-020; dis §8 (catálogo); tar T14 |
| SEC-02 | Aceptada | Nuevo FR-029 de normalización con alias y OID; firmas con `digest`/`keyAlgorithm`; `keyKind` en generadores; categoría de `SecretKeyFactory` según catálogo. Los ids usan los atributos canónicos, que incluyen literal y nombre normalizado. | req FR-021, FR-029, FR-040; dis §3, §8; tar T11, T15 |
| SEC-03 | Aceptada en parte | Sobrecargas y specs (`RSAKeyGenParameterSpec`, `ECGenParameterSpec`, `GCMParameterSpec`, `PBEKeySpec`) con extracción solo de valores numéricos o curva; constantes enteras. Se mantiene la asociación en el mismo método en lugar de toda la clase: la asociación entre métodos sin flujo de datos produce falsos positivos; queda como limitación declarada y HL-206. | req FR-022, FR-023, FR-046, HL-206; dis §4, §8; tar T16 |
| SEC-04 | Aceptada en parte | Resolución de proveedor, sobrecargas de `SecureRandom`, `NOT_SPECIFIED` sin algoritmo, `new Random` con `cryptographicallyStrong` del catálogo, `position` en `insertProviderAt`. Aplazados `Math.random`, `ThreadLocalRandom` y `SplittableRandom`: añaden ruido sin relación con criptografía. | req FR-020 a FR-024 (reglas comunes); dis §8 |
| SEC-05 | Aceptada | `SSLContext.getDefault`, `SSLSocketFactory.getDefault`, métodos de `SSLParameters`/`SSLSocket`/`SSLEngine`, `protocolIsVersion`, tipos de `KeyStore` y nuevo FR-038 (TLS-004) de presencia. | req FR-021, FR-038; dis §8; tar T17 |
| SEC-06 | Aceptada en parte | `Security.setProperty`, ficheros `java.security`/`*.security`, comparación por clave completa normalizada y limitación de argumentos de JVM en FR-046. No se cubre `System.getProperties().setProperty`: patrón raro, queda fuera. | req FR-034, FR-037, FR-046; dis §4, §8 |
| SEC-07 | Aceptada en parte | Contrato único: normalización, redacción por defecto, lista `RECORD`, términos de denegación que prevalecen. Se decide explícitamente no registrar claves fuera de los patrones (sin requisito de «secreto incrustado»), para no ampliar el alcance de MVP 1 a la detección de secretos. | req FR-034, FR-035; dis §8, §9.3; tar T19 |
| SEC-08 | Aceptada | Posiciones conservables por regla, `<expr>` para expresiones no literales, patrón estricto y umbral de 24 caracteres hex/base64, lista de llamadas sumidero de secretos, canarios ampliados. | dis §4, §9.3; ADR-0008; tar T9 |
| SEC-09 | Aceptada en parte | `valueKind`, multilínea siempre redactado, placeholders sin valor por defecto, un Finding por aparición de clave duplicada o documento. No se modela el perfil de Spring activo: la línea basta para localizarlo en MVP 1. | req FR-034, FR-035; tar T19 |
| SEC-10 | Aceptada | «Memoria persistente» sustituido por un contrato verificable; advertencias sin `getMessage()`; volcado de memoria como riesgo residual con `ulimit core=0`. | req FR-015, FR-035, NFR-009; dis §3, §9.1, §9.3; tar T10, T30 |
| SEC-11 | Aceptada en parte | Referencias tratadas solo como cadena, sin APIs de FS; esquema registrado; detección por clave; extensiones ampliadas en el catálogo; prueba con UNC y `file://`. Aplazado a MVP 2 (HL-206) el inventario de ficheros de clave presentes en el árbol. | req FR-036, HL-206; dis §9.1; tar T19 |
| SEC-12 | Aceptada | Validación léxica previa (UNC, dispositivo, reservados, ADS), unificación con ADR-0005, FR-004 de revalidación por Run y por fichero, FR-005 de raíces permitidas, filas de TOCTOU y enlaces duros como riesgo residual, detección de junctions verificada en T7. | req FR-002, FR-004, FR-005; dis §9.1; ADR-0005; tar T7 |
| SEC-13 | Aceptada | Límites sobre bytes leídos, bytes totales, hallazgos por fichero y advertencias por Run; rechazo de `DOCTYPE`; interpolación acotada; SnakeYAML en modo `compose`. | req FR-016, FR-031, FR-033; dis §9.1; tar T8, T18, T19, T20 |
| SEC-14 | Aceptada | Sin atributos `style`, bloque `<style>` único, CSP con `base-uri`, `form-action` y `frame-ancestors`, `meta` CSP en el fichero, cabeceras comunes, saneado de controles bidi. | req FR-045, NFR-009, NFR-017; dis §9.1, §10; tar T27 |
| SEC-15 | Aceptada en parte | Longitud en caracteres más lista de valores débiles, `_FILE`, `isEqual` sobre SHA-256, token solo en cabecera, `Authorization` fuera de logs, actuator limitado. Aplazados a MVP 4 la rotación sin reinicio y la limitación de intentos: con loopback y un solo usuario el beneficio es bajo; documentado en ADR-0009. | req NFR-015, HL-401; dis §9.1; ADR-0009; tar T24 |
| SEC-16 | Aceptada en parte | Binding de Docker resuelto (0.0.0.0 en contenedor, publicación en 127.0.0.1), dos redes, validación de `Host`, sin CORS, endurecimiento completo de compose. Exigir TLS para escuchar fuera de loopback se aplaza a MVP 4; en MVP 1 basta el flag explícito (pendiente de confirmación). | req NFR-014, NFR-015, NFR-017; dis §9.1, §13; ADR-0009; tar T24, T33 |
| SEC-17 | Aceptada | `SecurityManager` retirado. Verificación estática (ArchUnit) y dinámica (procesos hijos, servidor local con 0 conexiones); la conexión a PostgreSQL queda como única salida. Se une con QA-05. | req NFR-008; tar T2, T30 |
| SEC-18 | Aceptada | Codificación con prefijo de longitud, rutas con `/` en NFC, orden por bytes UTF-8, JCS para `contentHash`, aclaración de que el hash no prueba integridad, ficheros omitidos fuera del hash y listados. | req FR-017; dis §3, §10; ADR-0010, ADR-0013 |
| QA-01 | Aceptada | Referencias corregidas: NFR-006 ya no cita T20, NFR-007 tampoco, §4 apunta a T34, design §4 a T10, T29 cita NFR-006. `TraceabilityTest` comprueba que las referencias existen. | req NFR-006, NFR-007, §4; dis §4; tar T1, T29 |
| QA-02 | Aceptada | NFR-005 con JaCoCo `check` por módulo, método A y configuración en T1. | req NFR-005; tar T1 |
| QA-03 | Aceptada en parte | Definiciones de unidad, TP/FP/FN, `OUT_OF_SCOPE`, mínimo de 20 positivos, corpus separado de goldens, etiquetado previo y por otra persona, línea base que hace fallar el build. No se adopta el límite de Wilson ni el doble etiquetado del 20 %: con el tamaño de corpus previsto añaden coste sin cambiar la decisión; se puede revisar en T29. Quién etiqueta queda pendiente del usuario. | req NFR-006; dis §11; tar T29 |
| QA-04 | Aceptada | Gobierno de goldens: esquema de `expected.json`, igualdad exacta, `[]` en negativos, escritura a mano previa, `-Dgolden.update` bloqueado en CI. | dis §11; tar T14 |
| QA-05 | Aceptada | Igual que SEC-17. | req NFR-008; tar T2, T30 |
| QA-06 | Aceptada | Procedimiento de canarios con todos los appenders en `TRACE` y canarios por vector; definición de saneado en NFR-009. | req NFR-009; dis §9.3, §11; tar T30 |
| QA-07 | Aceptada | NFR-007 reproducible (semilla, CPU, heap, mediana de 3, alcance de la medida), método P en la leyenda y T31 con umbral que falla. | req cabecera, NFR-007; dis §11; tar T31 |
| QA-08 | Aceptada en parte | `@Requirement` y `TraceabilityTest` en `test-support` desde T1 (requisitos con tarea y referencias válidas); T34 añade la exigencia de test no deshabilitado por requisito y la lista mínima de excepciones. No se exige el test por requisito desde T1: el build quedaría en rojo hasta el final del MVP. | req §4; ADR-0001; tar T1, T34 |
| QA-09 | Aceptada | Términos ambiguos sustituidos (catálogos, conflicto, literales, CSP, CVSS ≥ 7.0). En FR-002 se elige un único 422 con tipo `invalid-project-path` en lugar de 400/403: distinguir la causa permitiría sondear la existencia de rutas del servidor. | req FR-002, FR-020, FR-025 a FR-027, FR-032, FR-035, FR-045, NFR-010; dis §6 |
| QA-10 | Aceptada en parte | Métodos de verificación corregidos (FR-014 I/G, FR-015 I, FR-017 I, FR-043 U/A, NFR-013 con criterio) y FR-021 en tabla. No se parten los requisitos en subidentificadores: las verificaciones de cada tarea ya enumeran un caso por límite, API o campo, y multiplicar IDs complica la trazabilidad sin ganar verificabilidad. | req FR-014 a FR-017, FR-021, FR-043, NFR-013 |
| QA-11 | Aceptada | Concatenación añadida a FR-023; columnas en `Location` y FR-028; APIs de TLS-001 y `new Random` en FR-021; MVN-001 y CFG-001/002 citadas en T18/T19; FR-016 en T8 y T26; FR-002 en T20 y T23. | req FR-021, FR-023, FR-028; dis §3, §8; tar T8, T18, T19, T20, T23, T26 |
| QA-12 | Aceptada | Línea «Entorno» en T1, T7, T21, T22, T32, T33; Docker obligatorio en CI; tests por sistema operativo; `RANDOM_PORT` para binding; paso previo del usuario en T29. | dis §11; tar T1, T7, T21, T22, T24, T29, T32, T33 |
| QA-13 | Aceptada en parte | Validación de fixtures con catálogo sintético en T11, mini corpus informativo en T14, dobles con tests de contrato, dependencias de T30 y T34 explícitas. Rechazado el punto sobre T2: una violación temporal introducida en el test basta para demostrar que la regla funciona sin código previo en `domain`. | tar T11, T14, T20, T21, dependencias |
| QA-14 | Aceptada | Casos negativos añadidos a T10, T12, T13, T16, T18, T19, T22 y T23 (carrera de POST, asociación, constantes, ciclos de propiedades, YAML hostil, claves en relaxed binding, error 500, Java 8-21, BOM, CRLF). | tar T10, T12, T13, T16, T18, T19, T22, T23 |
| QA-15 | Aceptada | FR-014 independiente de ruta absoluta, orden, locale, zona horaria y codificación; T28 con esos casos y el de CRLF/LF. | req FR-014; dis §11; tar T28 |
| QA-16 | Aceptada | Longitud mínima del token en NFR-015 y pruebas de 31 caracteres, actuator, `/v3/api-docs`, logs y `isEqual` en T24. | req NFR-015; tar T24 |
| QA-17 | Aceptada | Conjunto de payloads y comprobaciones del HTML en T27; esquema sin propiedades adicionales, lista de campos prohibidos y de términos de juicio en T26. | req FR-045, FR-047; tar T26, T27 |
| QA-18 | Aceptada | `requirePluginVersions` y prohibición de rangos en T1; T32 separa la prueba de configuración (artefacto vulnerable fijo) del escaneo programado; supresiones con caducidad. | req NFR-010; dis §9.1; tar T1, T32 |

## Revisión de la PR #3 (Codex)

| Id | Decisión | Justificación | Documento y sección modificados |
|---|---|---|---|
| PR3-01 | Aceptada | `DependencyId = SHA-256(enc(relativePath, groupId, artifactId, scope, startLine))` daba el mismo id a dos declaraciones iguales en la misma línea (por ejemplo, en perfiles distintos de un `pom.xml` compacto). Eso descartaría una declaración (FR-030) o rompería la clave `(run_id, id)` (dis §7, T21). Se añaden `startColumn` y `ordinal`, definido como en `FindingId`, y una prueba de colisión en la misma línea. | dis §3; ADR-0013; tar T4, T21 |

## Notas

- Los revisores marcaron como «verificar» algunos detalles del JDK y de librerías (detección pública de junctions en NIO, comportamiento de `maven-model` ante `DOCTYPE`, nombres exactos de sobrecargas de `SecureRandom` y de opciones de SnakeYAML). No se han dado por ciertos: el diseño los convierte en verificaciones empíricas de T7, T16, T18 y T19.
- La revisión se hizo con tres subagentes independientes; cada uno escribió solo su informe. La resolución y los cambios en los documentos son de esta tarea.
