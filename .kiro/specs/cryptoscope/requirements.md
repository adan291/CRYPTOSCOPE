# CRYPTOSCOPE — Requisitos

Estado: borrador para revisión. Formato: `CUANDO <condición> EL SISTEMA DEBERÁ <comportamiento verificable>`.
Cada requisito indica el MVP y el método de verificación (U unitaria, I integración, A arquitectura, API, S seguridad, G golden/regresión).

Solo MVP 1 está especificado a nivel implementable. MVP 2-4 figuran como requisitos de alto nivel y **no deben implementarse** hasta tener especificación detallada.

## 0. Glosario

- **Finding**: hecho observado en el proyecto (uso de API, dependencia, propiedad de configuración). No contiene veredicto de riesgo.
- **Assessment**: juicio de riesgo derivado de uno o más Findings por una regla de riesgo (MVP 2).
- **Regla de detección**: regla versionada que produce Findings.
- **Confianza**: fiabilidad de la detección (`HIGH`, `MEDIUM`, `LOW`), no gravedad.
- **Clasificación**: `PRESENCE` (la tecnología está presente), `USAGE` (uso con parámetros resueltos), `INSUFFICIENT_INFO` (uso detectado, parámetros no resolubles).
- **Run**: ejecución de un análisis sobre un proyecto.

## 1. Requisitos funcionales — MVP 1

### Proyectos
- **FR-001** (API) CUANDO se envía `POST /api/v1/projects` con nombre y ruta válidos dentro de una raíz permitida, EL SISTEMA DEBERÁ crear el proyecto y devolver 201 con su identificador.
- **FR-002** (S) CUANDO la ruta no existe, no es directorio, queda fuera de las raíces permitidas, contiene `..` tras normalizar, o su ruta real (tras resolver enlaces) sale de la raíz, EL SISTEMA DEBERÁ rechazar la petición con 400/422 y no persistir nada.
- **FR-003** (API) CUANDO se consulta un proyecto inexistente, EL SISTEMA DEBERÁ devolver 404 en formato `application/problem+json`.

### Análisis
- **FR-010** (API/I) CUANDO se envía `POST /api/v1/projects/{id}/analyses`, EL SISTEMA DEBERÁ crear un Run en estado `PENDING`, devolver 202 y ejecutarlo de forma asíncrona.
- **FR-011** (I) EL SISTEMA DEBERÁ exponer el estado del Run (`PENDING`, `RUNNING`, `COMPLETED`, `COMPLETED_WITH_WARNINGS`, `FAILED`) en `GET /api/v1/analyses/{id}`.
- **FR-012** (I) CUANDO la aplicación arranca y existen Runs en `RUNNING`, EL SISTEMA DEBERÁ marcarlos `FAILED` con causa `INTERRUPTED`.
- **FR-013** (I) MIENTRAS un Run está en `PENDING` o `RUNNING` para un proyecto, EL SISTEMA DEBERÁ rechazar con 409 un nuevo análisis del mismo proyecto.
- **FR-014** (G) CUANDO se analiza dos veces un proyecto sin cambios con el mismo ruleset y versión de herramienta, EL SISTEMA DEBERÁ producir el mismo `contentHash` de informe y los mismos identificadores de Finding.
- **FR-015** (U) CUANDO un fichero no puede parsearse, EL SISTEMA DEBERÁ registrar una advertencia (`PARSE_ERROR`, ruta, causa sin contenido del fichero), continuar con el resto y marcar el Run `COMPLETED_WITH_WARNINGS`.
- **FR-016** (U) CUANDO se supera algún límite (tamaño de fichero, número de ficheros, profundidad, tiempo por fichero, tiempo total), EL SISTEMA DEBERÁ omitir el elemento, registrar una advertencia `LIMIT_EXCEEDED` identificando el límite, y reflejarlo en el informe como cobertura incompleta.
- **FR-017** (U) EL SISTEMA DEBERÁ registrar en cada Run: versión de herramienta, versión de ruleset, límites aplicados, hash de la fuente (SHA-256 sobre pares ordenados ruta relativa + hash de contenido de los ficheros analizados), contadores de ficheros analizados/omitidos por motivo.

### Descubrimiento Java (código fuente)
- **FR-020** (G) CUANDO el código invoca `Cipher.getInstance(<transformación>)`, EL SISTEMA DEBERÁ generar un Finding categoría `SYMMETRIC_ENCRYPTION`/`ASYMMETRIC_ENCRYPTION` (según algoritmo conocido; `UNCLASSIFIED_CIPHER` si no) con atributos `algorithm`, `mode`, `padding` y el proveedor si se indica. Si la transformación carece de modo (`"AES"`), el atributo `mode` DEBERÁ ser `NOT_SPECIFIED`, sin calificarlo como inseguro.
- **FR-021** (G) EL SISTEMA DEBERÁ detectar `MessageDigest.getInstance`, `Mac.getInstance`, `Signature.getInstance`, `KeyPairGenerator.getInstance`, `KeyGenerator.getInstance`, `KeyAgreement.getInstance`, `SecretKeyFactory.getInstance`, `KeyFactory.getInstance`, `SecureRandom` (constructor y `getInstance`/`getInstanceStrong`), `SSLContext.getInstance`, `KeyStore.getInstance`, `TrustManagerFactory.getInstance`, `KeyManagerFactory.getInstance`, con atributos `algorithm`/`type` y proveedor cuando existan.
- **FR-022** (G) CUANDO se invoca `KeyPairGenerator.initialize(int)` o `KeyGenerator.init(int)` sobre una variable cuyo `getInstance` se detectó en el mismo método, EL SISTEMA DEBERÁ asociar `keySize` al Finding correspondiente con confianza `MEDIUM`; si no puede asociarse, DEBERÁ emitir un Finding independiente `KEY_SIZE_INIT` con confianza `LOW`.
- **FR-023** (G) CUANDO el argumento de algoritmo es un literal, o una constante `static final String` del mismo fichero con inicializador literal, EL SISTEMA DEBERÁ resolverlo y clasificar `USAGE`. EN OTRO CASO DEBERÁ clasificar `INSUFFICIENT_INFO` con `algorithm=UNRESOLVED`.
- **FR-024** (G) EL SISTEMA DEBERÁ detectar el uso de `java.security.Security.addProvider`/`insertProviderAt` y la instanciación de proveedores conocidos (por ejemplo `BouncyCastleProvider`) como Finding categoría `PROVIDER`.
- **FR-025** (G) EL SISTEMA DEBERÁ detectar `import` de paquetes criptográficos conocidos (`javax.crypto`, `java.security`, `javax.net.ssl`, `org.bouncycastle`, `com.nimbusds.jose`, `io.jsonwebtoken`, `com.google.crypto.tink`, `org.springframework.security.crypto`) como Finding de clasificación `PRESENCE` y confianza `LOW`, separado de los usos.
- **FR-026** (G) EL SISTEMA DEBERÁ asignar confianza `HIGH` solo cuando el tipo del receptor se determina por `import` explícito o nombre cualificado completo y por declaración de tipo visible; `MEDIUM` cuando el tipo se infiere por import comodín o nombre simple sin conflicto; `LOW` en los demás casos.
- **FR-027** (G) NO DEBERÁ generar Finding de uso cuando la coincidencia aparece solo en comentarios, literales sin relación con una llamada reconocida, o cuando el receptor es una clase propia homónima (por ejemplo `com.acme.Cipher`) resuelta por import explícito a otro paquete.
- **FR-028** (U) CADA Finding DEBERÁ incluir: id estable, ruta relativa, línea inicial y final (cuando exista), elemento detectado, categoría, atributos con estado (`RESOLVED`/`UNRESOLVED`), extracto de evidencia redactado, confianza, clasificación, explicación técnica, `ruleId` y `ruleVersion`.

### Descubrimiento de dependencias y configuración
- **FR-030** (G) CUANDO existe un `pom.xml`, EL SISTEMA DEBERÁ extraer dependencias y plugins declarados (groupId, artifactId, versión, ámbito, línea) sin ejecutar Maven ni acceder a la red.
- **FR-031** (G) EL SISTEMA DEBERÁ resolver versiones únicamente mediante propiedades del propio `pom.xml` y su `dependencyManagement`; si la versión procede de un `parent` o BOM externo, DEBERÁ marcarla `UNRESOLVED_EXTERNAL`.
- **FR-032** (G) EL SISTEMA DEBERÁ marcar como relevantes para criptografía las dependencias presentes en el catálogo versionado (ejemplos: `org.bouncycastle:bcprov-*`, `org.bouncycastle:bcpkix-*`, `org.springframework.security:spring-security-crypto`, `com.nimbusds:nimbus-jose-jwt`, `io.jsonwebtoken:jjwt-*`, `com.google.crypto.tink:tink`) con la fuente de cada entrada del catálogo.
- **FR-033** (S) EL SISTEMA DEBERÁ parsear XML con DTD y entidades externas deshabilitados.
- **FR-034** (G) CUANDO existen `*.properties` o `*.yml/*.yaml` de configuración, EL SISTEMA DEBERÁ detectar claves de la lista blanca del catálogo (`server.ssl.*`, `spring.ssl.bundle.*`, `javax.net.ssl.*` en sentido de propiedad de sistema, `jdk.tls.*`, `security.provider.*`) y registrar la clave y, solo si la clave está en la lista de valores no sensibles (`protocol`, `enabled-protocols`, `ciphers`, `key-store-type`, `trust-store-type`, `client-auth`, `enabled`, `algorithm`), su valor.
- **FR-035** (S) CUANDO la clave contiene `password`, `secret`, `token`, `private-key`, `key-password` o equivalente del catálogo, EL SISTEMA DEBERÁ registrar la existencia de la clave con el valor `<redacted>` y NO DEBERÁ conservar el valor en memoria persistente, base de datos, informes ni logs.
- **FR-036** (G) CUANDO se detecta una ruta a keystore/truststore (`*.jks`, `*.p12`, `*.pfx`, `*.pem`, `*.crt`, `*.cer`), EL SISTEMA DEBERÁ registrar la referencia (ruta, tipo) sin abrir ni leer el contenido del fichero referenciado.
- **FR-037** (G) EL SISTEMA DEBERÁ detectar propiedades TLS establecidas por `System.setProperty("javax.net.ssl.*"|"jdk.tls.*", ...)` en código.

### Inventario, reglas e informes
- **FR-040** (API) EL SISTEMA DEBERÁ ofrecer `GET /api/v1/analyses/{id}/inventory` con los Findings agrupados por categoría y algoritmo, indicando número de ocurrencias y ficheros distintos.
- **FR-041** (API) EL SISTEMA DEBERÁ ofrecer listado paginado y filtrable de Findings (categoría, confianza, clasificación, ruta) y detalle por id con evidencia.
- **FR-042** (API) EL SISTEMA DEBERÁ ofrecer `GET /api/v1/rules` y `GET /api/v1/rules/{id}` con identificador, versión, descripción, categoría, limitaciones conocidas y referencias.
- **FR-043** (U) CADA regla DEBERÁ tener identificador con formato `CS-DET-<ÁREA>-<NNN>`, versión semántica, descripción, limitaciones y al menos un fixture positivo y uno negativo; el build DEBERÁ fallar si falta alguno.
- **FR-044** (G) EL SISTEMA DEBERÁ generar un informe JSON con esquema versionado y orden canónico, y un informe HTML autocontenido a partir del mismo modelo.
- **FR-045** (S) EL informe HTML DEBERÁ escapar todo contenido derivado del proyecto analizado, no ejecutar scripts, no cargar recursos externos y declarar una `Content-Security-Policy` restrictiva cuando se sirve por HTTP.
- **FR-046** (G) EL informe DEBERÁ listar cobertura: ficheros analizados y omitidos con motivo, reglas aplicadas y versión, y limitaciones declaradas (sin dependencias transitivas, sin Gradle, sin bytecode).
- **FR-047** (G) EL informe NO DEBERÁ contener campos de riesgo, severidad ni puntuación en MVP 1.

## 2. Requisitos no funcionales

| ID | Requisito | Verif. |
|---|---|---|
| NFR-001 | Java 21 como `release` de compilación; el build falla si `maven.compiler.release` != 21 o si el JDK de build es < 21. | A |
| NFR-002 | El módulo `domain` no depende de Spring, JDBC, Jackson, JavaParser ni de ninguna librería salvo JDK. | A (ArchUnit + dependencias Maven) |
| NFR-003 | El módulo `application` solo depende de `domain`. | A |
| NFR-004 | Los adaptadores no dependen entre sí; solo de `application`/`domain`. | A |
| NFR-005 | Cobertura de líneas ≥ 80 % en `domain` y `application`; ≥ 70 % en adaptadores de análisis. La cobertura no sustituye a las pruebas de calidad de hallazgos. | I |
| NFR-006 | Corpus de calidad: para el conjunto etiquetado, precisión ≥ 95 % y recall ≥ 90 % por regla de MVP 1; los umbrales se confirman tras T20 y se versionan. | G |
| NFR-007 | Análisis de un repositorio de 5 000 ficheros `.java` (~50 MB) en ≤ 120 s con 2 vCPU y 1 GB de heap. Objetivo inicial, a validar en T20. | Rendimiento |
| NFR-008 | El análisis nunca ejecuta código del proyecto, ni lanza procesos externos, ni abre conexiones de red salientes. | S (test con `SecurityManager`-like guard / sandbox de red en CI) |
| NFR-009 | Los logs no contienen valores de propiedades sensibles, literales de código del proyecto ni extractos de evidencia. Las rutas se sanean (sin caracteres de control). | S |
| NFR-010 | Todas las dependencias tienen versión fijada; el build ejecuta comprobación de vulnerabilidades conocidas (OWASP Dependency-Check o equivalente) y falla por severidad alta/crítica. | I |
| NFR-011 | API descrita con OpenAPI 3 generado y verificada por tests de contrato. | API |
| NFR-012 | Errores en `application/problem+json` (RFC 9457) sin trazas ni rutas internas. | API |
| NFR-013 | Esquema de BD gestionado con migraciones Flyway; ningún cambio de esquema manual. | I |
| NFR-014 | Arranque con `docker compose up` (app + PostgreSQL) con usuario no root, FS de solo lectura salvo temporal, montaje del proyecto analizado como solo lectura. | I |
| NFR-015 | La aplicación escucha por defecto en `127.0.0.1` y exige token en todas las rutas salvo `/actuator/health`. Sin token configurado, no arranca. | S/API |
| NFR-016 | Ningún componente del núcleo de análisis depende de IA, red ni servicios externos. | A |

## 3. Requisitos de alto nivel — MVP 2 a 4 (no implementables aún)

| ID | Resumen | MVP |
|---|---|---|
| HL-201 | Motor de riesgo con reglas `CS-RSK-*` versionadas; produce `Assessment` con estado `CONFIRMED`, `SUSPECTED` (revisión manual) o `INSUFFICIENT_INFO`, siempre enlazado a Findings. Sin puntuaciones inventadas. | 2 |
| HL-202 | Catálogo de políticas seleccionables y versionadas (fuente primaria citada por regla). | 2 |
| HL-203 | Evaluación de preparación PQC separada por: KEM/intercambio de claves, firmas, cifrado simétrico, hash, transporte, PKI. Referencias FIPS 203/204/205. Resultado: evaluación, no certificación. Compatibilidad de librerías/proveedores solo con fuente citada; si no, `UNKNOWN`. | 2 |
| HL-204 | Soporte Gradle (heurístico, confianza limitada) y clonado Git aislado. | 2 |
| HL-205 | UI web profesional sobre los contratos REST existentes. | 2 |
| HL-301 | Puerto `AiProvider` con adaptadores (incluido Ollama); funcionamiento íntegro sin IA; la IA no modifica hallazgos ni riesgo; toda recomendación referencia evidencias; no se envía código a servicios externos sin autorización explícita; sin ejecución de comandos por el agente. | 3 |
| HL-302 | Planificador de migraciones con los campos requeridos y distinción propuesta/ejecutado. | 3 |
| HL-401 | Comparación entre Runs, monitorización, integración CI/CD, multiusuario, permisos y auditoría. | 4 |

## 4. Trazabilidad

La matriz requisito → tarea → prueba se mantiene en `tasks.md` (columna «Req»). T22 verifica que ningún FR/NFR de MVP 1 quede sin tarea ni prueba.
