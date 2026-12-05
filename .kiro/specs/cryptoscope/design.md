# CRYPTOSCOPE — Diseño

Estado: borrador revisado en T0 (ver `docs/reviews/T0-resolucion.md`). Alcance detallado: MVP 1. MVP 2-4 solo como puntos de extensión.

## 1. Contexto del sistema

```mermaid
flowchart LR
    U[Usuario / Auditor] -->|REST + token| C[CRYPTOSCOPE]
    C -->|lectura solo| FS[(Proyecto Java en disco<br/>contenido NO confiable)]
    C --> DB[(PostgreSQL)]
    C -.MVP 3, opcional.-> AI[Proveedor IA<br/>Ollama / otros]
    C -->|genera| R[Informes JSON / HTML]
```

Límites de confianza: el contenido de `FS` y cualquier salida de `AI` son no confiables. El usuario está autenticado por token. Una página web abierta en el navegador local también es un actor no confiable (§9.1, DNS rebinding).

## 2. Arquitectura hexagonal y módulos Maven

```mermaid
flowchart TB
    subgraph app[cryptoscope-app · Spring Boot, composición, ejecutor]
    end
    subgraph api[cryptoscope-api · REST, OpenAPI, seguridad web]
    end
    subgraph application[cryptoscope-application · casos de uso y puertos]
    end
    subgraph domain[cryptoscope-domain · Java puro]
    end
    subgraph adapters[Adaptadores de salida]
      A1[adapter-projectsource<br/>FS seguro]
      A2[adapter-analysis<br/>JavaParser, pom.xml, properties/YAML, catálogos]
      A3[adapter-persistence<br/>spring-jdbc + Flyway]
      A4[adapter-reporting<br/>JSON + HTML]
    end
    app --> api
    app --> adapters
    api --> application
    adapters --> application
    application --> domain
    adapters --> domain
    api --> domain
```

Reglas de dependencia (forzadas por Maven y ArchUnit):
- `domain` → solo JDK.
- `application` → `domain`. Sin dependencias hacia adaptadores, tampoco en ámbito de test.
- `adapter-*` → `application`, `domain`, su librería. Nunca entre adaptadores.
- Spring Boot y el contexto de Spring se confinan a `api` y `app`. Única excepción: `adapter-persistence` usa `spring-jdbc` (`JdbcClient`, `TransactionTemplate`) sin contexto ni anotaciones de Spring (ADR-0002, ADR-0006).
- `api` → `application`, `domain`, Spring Web/Security, springdoc.
- `app` es el único módulo que conoce todos; contiene el `@SpringBootApplication`, los `@Configuration` que cablean puertos con adaptadores y el `ExecutorService`.
- `application` no usa anotaciones de Spring. La atomicidad se garantiza en el adaptador de persistencia mediante `RunResultStore.saveResult` (ADR-0012).

Abstracciones evitadas deliberadamente: no hay puerto para «reloj», «ids» ni «eventos»; `Clock` de JDK se inyecta directamente.

Puertos de MVP 1 (los crea T20 con sus tipos de entrada y salida):

| Puerto (application) | Adaptador | Notas |
|---|---|---|
| `ProjectSource` | adapter-projectsource | `ProjectLocation validate(String requestedPath)` (FR-002) y `SourceStream open(ProjectLocation, Limits)`: `AutoCloseable`, emite `SourceFile` de uno en uno y `Warning`; revalida la raíz en cada apertura (FR-004). Único acceso al FS. Conoce `allowed-roots` |
| `ArtifactAnalyzer` | adapter-analysis | Una interfaz con tres implementaciones (Java, `pom.xml`, configuración): `boolean supports(SourceFile)`, `AnalysisOutput analyze(SourceFile, AnalysisContext)` con `AnalysisOutput(List<Finding>, List<DependencyRef>, List<Warning>)`. Reciben contenido en memoria, no rutas. `app` inyecta la lista |
| `RuleCatalog` | adapter-analysis | Lectura del catálogo de reglas y versión del ruleset; lo usan las consultas (FR-042) y el informe |
| `ProjectRepository` | adapter-persistence | |
| `AnalysisRunRepository` | adapter-persistence | `create` (traduce la violación del índice único a `ActiveRunExists`), `markRunning`, `markFailed(cause)`, `failAllActive(INTERRUPTED)`, lectura |
| `RunResultStore` | adapter-persistence | `saveResult(RunId, findings, dependencies, coverage, warnings, finalStatus)` atómico, inserción por lotes |
| `FindingQuery` | adapter-persistence | Solo lectura paginada y filtrada de Findings, inventario y DependencyRefs |
| `ReportRenderer` | adapter-reporting | Uno por formato; devuelve `RenderedReport(bytes, mediaType, contentHash)` |
| `AnalysisDispatcher` | app | `submit(RunId)`; implementado con el `ExecutorService` acotado; lanza `QueueFull` si la cola está llena |

`DetectionRuleMatcher` (§4) es una interfaz interna de `adapter-analysis`, no un puerto.

Puertos de MVP 2+ (no se crean ahora): `RiskPolicyCatalog`, `AiProvider`, `RunComparator`.

Los analizadores reciben `SourceFile(relativePath, bytes, contentHash)` y no acceden al disco: así el FS seguro es un solo punto auditable.

## 3. Modelo de dominio

```mermaid
classDiagram
    class Project { ProjectId id; String name; ProjectLocation location; Instant createdAt }
    class AnalysisRun { RunId id; ProjectId projectId; RunStatus status; FailureCause failureCause; SemVer toolVersion; SemVer rulesetVersion; Limits limits; Sha256 sourceHash; Coverage coverage; List~Warning~ warnings; Instant startedAt; Instant finishedAt }
    class Warning { WarningType type; RelativePath file; String code; Integer line; Integer column }
    class Finding { FindingId id; RunId runId; RuleRef rule; Category category; String element; List~Attribute~ attributes; Location location; Evidence evidence; Confidence confidence; Classification classification; String explanation }
    class Attribute { String name; String value; ResolutionState state }
    class Location { RelativePath file; int startLine; int startColumn; int endLine; int endColumn }
    class Evidence { RedactedExcerpt excerpt; boolean redacted }
    class DependencyRef { DependencyId id; RuleRef rule; Coordinates coords; VersionState version; String scope; Location declaredAt; boolean cryptoRelevant; String catalogSource }
    class RuleRef { RuleId id; SemVer version }
    Project "1" --> "*" AnalysisRun
    AnalysisRun "1" --> "*" Warning
    Finding --> Location
    Finding --> Evidence
    Finding "1" --> "*" Attribute
    Finding --> RuleRef
    DependencyRef --> RuleRef
```

`Finding` y `DependencyRef` referencian el Run por `runId` (sin navegación desde `AnalysisRun`).

Modelo de reglas: en `domain` solo `RuleId` (formato `CS-DET-<ÁREA>-<NNN>` validado), `SemVer` y `RuleRef`. `DetectionRule` (descripción, limitaciones, referencias) y `Ruleset` son modelo de lectura del catálogo en `application` (T11).

Tipos de valor: `SemVer` (versión de herramienta y de ruleset) y `Sha256` (hash de contenido, de fuente y de informe). No hay un tipo distinto por cada uso.

Invariantes:
- `Finding` es inmutable y no tiene campo de riesgo. En MVP 2 se añade `Assessment(findingIds, riskRuleRef, state, rationale)`; los `Finding` no cambian.
- `FindingId = SHA-256(enc(ruleId, relativePath, startLine, startColumn, element, atributos canónicos, ordinal))` con la codificación de ADR-0013. No incluye `runId` ni `ruleVersion`, para que sea estable entre Runs y entre versiones de regla (FR-014, MVP 4). `ordinal` es el orden de aparición en el fichero entre Findings con los mismos campos restantes (0 casi siempre). Los atributos canónicos incluyen el literal y el nombre normalizado.
- `DependencyId = SHA-256(enc(relativePath, groupId, artifactId, scope, startLine, startColumn, ordinal))`, con `ordinal` definido como en `FindingId` (orden de aparición en el fichero entre declaraciones con los demás campos iguales). Dos declaraciones iguales en la misma línea, por ejemplo en perfiles distintos, tienen ids distintos (FR-030, clave `(run_id, id)` del §7).
- `Confidence` y `Classification` son ortogonales. Ejemplo: `Cipher.getInstance(algVar)` con receptor resuelto: `HIGH` + `INSUFFICIENT_INFO`.
- `Evidence` solo acepta `RedactedExcerpt`, cuyo único creador es `Redactor` (mismo paquete `domain.evidence`, constructor no público). El compilador impide construir evidencia con texto sin redactar. Máximo 200 caracteres, una línea lógica (§9.3).
- `AnalysisRun` es un agregado ligero (estado, causa, cobertura, advertencias). Una vez en estado final es inmutable, igual que sus resultados.
- Estados de Run: `PENDING → RUNNING → COMPLETED | COMPLETED_WITH_WARNINGS | FAILED`; también `PENDING → FAILED` (`QUEUE_FULL`, `INTERRUPTED`). `failureCause` es obligatorio si `status = FAILED` y está prohibido en otro caso. Causas: `INTERRUPTED`, `QUEUE_FULL`, `SOURCE_UNREADABLE`, `INTERNAL_ERROR`.
- `WarningType`: `PARSE_ERROR`, `LIMIT_EXCEEDED`, `SYMLINK_SKIPPED`, `SECURITY_SKIP`, `UNSUPPORTED_FILE`. Cualquier advertencia lleva el Run a `COMPLETED_WITH_WARNINGS`. Las advertencias no contienen texto de excepciones ni contenido de ficheros (FR-015).
- `sourceHash` se calcula en `domain` (`SourceHash.of(List<(RelativePath, Sha256)>)`) a partir de los ficheros analizados.

Categorías (`Category`): `SYMMETRIC_ENCRYPTION`, `ASYMMETRIC_ENCRYPTION`, `UNCLASSIFIED_CIPHER`, `HASH`, `MAC`, `SIGNATURE`, `KEY_GENERATION`, `KEY_AGREEMENT`, `KEY_DERIVATION`, `KEY_FACTORY`, `RANDOM`, `TLS_CONTEXT`, `TLS_CONFIG`, `KEYSTORE`, `TRUSTSTORE`, `PROVIDER`, `LIBRARY_IMPORT`, `KEY_SIZE_INIT`. Las dependencias no son Findings: se modelan como `DependencyRef`.

## 4. Análisis Java: estrategia

Decisión (ADR-0004): AST con JavaParser, **sin** `JavaSymbolSolver` con classpath del proyecto en MVP 1.

- Se resuelve el receptor por: imports explícitos > nombre cualificado > imports comodín (`java.security.*`, `javax.crypto.*`) > desconocido. Esto determina la confianza (FR-026).
- Propagación de constantes (FR-023): literales; concatenación de literales; `static final` `String` o entero del mismo fichero con inicializador de esos tipos. No se siguen campos de otras clases ni llamadas a métodos.
- Asociación de `initialize/init` con su `getInstance` (FR-022): misma variable local o campo, en el mismo método, sin reasignación intermedia. Varios candidatos o ninguno: Finding `KEY_SIZE_INIT` independiente con `LOW`.
- Cada regla es una clase Java pequeña que implementa `DetectionRuleMatcher` (interna al adaptador) y se registra junto a metadatos YAML (id, versión, descripción, limitaciones, referencias, posiciones de argumentos conservables, §9.3). El YAML no contiene lógica.
- Nivel de lenguaje: se configura `ParserConfiguration.LanguageLevel` al máximo soportado por la versión de JavaParser fijada. Proyectos con features más nuevas que el parser generan `PARSE_ERROR` con advertencia, no fallo. El nivel máximo se verifica en T10.
- Cada fichero se parsea en un hilo con tiempo máximo y pila acotada; `StackOverflowError`/`OutOfMemoryError` local se capturan y degradan a advertencia.

Limitaciones declaradas en el informe: reflexión, wrappers propios, constantes en otras clases, asociación entre métodos, ficheros generados en build, anotaciones, Kotlin/Scala/Groovy, argumentos de JVM en `pom.xml`, scripts y Dockerfile.

## 5. Flujo principal: análisis

```mermaid
sequenceDiagram
    participant U as Usuario
    participant API as api
    participant SA as StartAnalysis
    participant D as AnalysisDispatcher (app)
    participant EA as ExecuteAnalysis
    participant PS as ProjectSource
    participant AN as ArtifactAnalyzers
    participant DB as Persistence
    U->>API: POST /projects/{id}/analyses
    API->>SA: start(projectId)
    SA->>DB: create Run PENDING (índice único: 409 si hay otro activo)
    SA->>D: submit(runId)
    alt cola llena
        SA->>DB: markFailed(QUEUE_FULL)
        API-->>U: 503 Retry-After
    else encolado
        API-->>U: 202 {analysisId}
    end
    D->>EA: execute(runId) en hilo del ejecutor
    EA->>DB: markRunning
    EA->>PS: open(projectLocation, limits) (revalida raíz)
    loop cada SourceFile del stream
        EA->>AN: analyze(SourceFile)
        AN-->>EA: Findings / DependencyRefs / Warnings
    end
    EA->>EA: ordenar canónico, calcular sourceHash (domain)
    EA->>DB: saveResult(...) atómico, COMPLETED(_WITH_WARNINGS)
    U->>API: GET /analyses/{id}/report?format=html
    API-->>U: informe + X-Content-Hash
```

`ExecuteAnalysis` es síncrono; los hilos solo existen en `app`. Ejecutor acotado (pool = 1 por defecto, cola pequeña configurable). Al arrancar, `failAllActive(INTERRUPTED)` marca los Runs `PENDING` y `RUNNING` (FR-012). Sin broker de mensajes (YAGNI). Decisiones en ADR-0012.

## 6. Contratos de API (MVP 1)

Prefijo `/api/v1`. Autenticación: cabecera `Authorization: Bearer <token>`. Errores: `application/problem+json`.

| Método y ruta | Entrada | Respuesta |
|---|---|---|
| `POST /projects` | `{name, path}` | 201 `Project` · 422 `invalid-project-path` |
| `GET /projects`, `GET /projects/{id}` | | 200 / 404 |
| `POST /projects/{id}/analyses` | | 202 `{analysisId}` · 404 · 409 · 503 |
| `GET /projects/{id}/analyses` | `page,size` | lista de Runs |
| `GET /analyses/{id}` | | `AnalysisRun` con estado, causa, cobertura, advertencias |
| `GET /analyses/{id}/findings` | `category, confidence, classification, file, page, size` | página de `Finding` |
| `GET /analyses/{id}/findings/{fid}` | | `Finding` completo (el id es único dentro del Run) |
| `GET /analyses/{id}/inventory` | | agrupación por categoría y algoritmo normalizado |
| `GET /analyses/{id}/dependencies` | `cryptoRelevant` | lista de `DependencyRef` |
| `GET /analyses/{id}/report` | `format=json|html` | informe, cabecera `X-Content-Hash`, `Content-Disposition: attachment` |
| `GET /rules`, `GET /rules/{id}` | | catálogo de reglas |

Ejemplo de `Finding` (JSON):

```json
{
  "id": "f_9c1e…",
  "ruleId": "CS-DET-JCA-001", "ruleVersion": "1.0.0",
  "category": "SYMMETRIC_ENCRYPTION",
  "element": "javax.crypto.Cipher.getInstance",
  "attributes": [
    {"name": "algorithm", "value": "AES", "state": "RESOLVED"},
    {"name": "algorithmNormalized", "value": "AES", "state": "RESOLVED"},
    {"name": "mode", "value": "NOT_SPECIFIED", "state": "RESOLVED"},
    {"name": "padding", "value": "NOT_SPECIFIED", "state": "RESOLVED"}
  ],
  "location": {"file": "src/main/java/com/acme/Crypto.java", "startLine": 42, "startColumn": 23, "endLine": 42, "endColumn": 47},
  "evidence": {"excerpt": "Cipher.getInstance(\"AES\")", "redacted": false},
  "confidence": "HIGH",
  "classification": "USAGE",
  "explanation": "Invocación de Cipher.getInstance con transformación «AES» sin modo ni relleno explícitos; el comportamiento depende del proveedor."
}
```

La explicación describe hechos; no emite juicio de riesgo.

## 7. Persistencia

- PostgreSQL con Flyway. Acceso por `spring-jdbc` (`JdbcClient`, `TransactionTemplate`), sin JPA ni contexto de Spring en el adaptador: el dominio es inmutable y no se quiere mapeo objeto-relacional que filtre anotaciones al dominio (ADR-0006).
- Tablas: `project`, `analysis_run` (incluye `failure_cause`), `analysis_warning`, `finding`, `finding_attribute`, `dependency_ref`.
- `analysis_run`: índice único parcial `(project_id) WHERE status IN ('PENDING','RUNNING')` que garantiza FR-013.
- `finding`: clave primaria `(run_id, id)`; columnas escalares indexadas (`run_id`, `category`, `confidence`, `classification`, `file`); atributos en tabla hija para filtrado fiable. `dependency_ref`: clave `(run_id, id)`.
- Informes: se regeneran bajo demanda desde el modelo; no se almacenan. El `contentHash` se calcula al renderizar (ADR-0010).
- Sin almacenar ficheros fuente. Solo extractos de evidencia redactados.
- Retención: borrado en cascada por `run_id`; no hay borrado automático en MVP 1.

## 8. Reglas de MVP 1 (catálogo inicial)

| Id | Detecta | Categorías emitidas | FR |
|---|---|---|---|
| CS-DET-JCA-001 | `Cipher.getInstance` | `SYMMETRIC_ENCRYPTION`, `ASYMMETRIC_ENCRYPTION`, `UNCLASSIFIED_CIPHER` | 020, 029 |
| CS-DET-JCA-002 | `MessageDigest.getInstance` | `HASH` | 021, 029 |
| CS-DET-JCA-003 | `Signature.getInstance` | `SIGNATURE` | 021, 029 |
| CS-DET-JCA-004 | `KeyPairGenerator`/`KeyGenerator.getInstance` | `KEY_GENERATION` | 021 |
| CS-DET-JCA-005 | `KeyAgreement.getInstance` | `KEY_AGREEMENT` | 021 |
| CS-DET-JCA-006 | `Mac.getInstance` | `MAC` | 021 |
| CS-DET-JCA-007 | `SecureRandom` (constructores, `getInstance*`), `new java.util.Random` (`PRESENCE`, sin veredicto) | `RANDOM` | 021 |
| CS-DET-JCA-008 | `initialize`/`init` con tamaño o `AlgorithmParameterSpec`; specs con tamaño, curva, tag o iteraciones | atributos del Finding asociado o `KEY_SIZE_INIT` | 022 |
| CS-DET-JCA-009 | `SecretKeyFactory`, `KeyFactory` | `KEY_DERIVATION`, `KEY_FACTORY` | 021 |
| CS-DET-TLS-001 | `SSLContext.getInstance/getDefault`, `SSLSocketFactory.getDefault`, `SSLParameters.setProtocols/setCipherSuites`, `setEnabledProtocols/CipherSuites`, `setEndpointIdentificationAlgorithm` | `TLS_CONTEXT`, `TLS_CONFIG` | 021 |
| CS-DET-TLS-002 | `TrustManagerFactory`, `KeyManagerFactory`, `KeyStore` | `TRUSTSTORE`, `KEYSTORE` | 021, 036 |
| CS-DET-TLS-003 | `System.setProperty`/`Security.setProperty` de claves del catálogo | `TLS_CONFIG`, `PROVIDER` | 037 |
| CS-DET-TLS-004 | Implementaciones de `X509TrustManager`/`HostnameVerifier`, `HttpsURLConnection.setDefault*` | `TLS_CONFIG` (`PRESENCE`) | 038 |
| CS-DET-PRV-001 | `Security.addProvider/insertProviderAt`, `new BouncyCastleProvider()` | `PROVIDER` | 024 |
| CS-DET-IMP-001 | Imports de paquetes criptográficos | `LIBRARY_IMPORT` | 025 |
| CS-DET-MVN-001 | Dependencias y plugins de `pom.xml` | `DependencyRef` (no Finding) | 030-033 |
| CS-DET-CFG-001 | Claves de configuración del catálogo | `TLS_CONFIG`, `PROVIDER` | 034, 035 |
| CS-DET-CFG-002 | Referencias a keystores y certificados | `KEYSTORE`, `TRUSTSTORE` | 036 |

El ruleset arranca en `1.0.0`. Cambios de comportamiento de una regla suben su versión; cambios en el catálogo suben la del ruleset.

Catálogos de datos (YAML en `resources`, sin juicio de seguridad):
- `algorithms.yaml`: por entrada, nombre canónico, alias y OID, familia, categoría por clase JCA (`Cipher`, `Mac`, `SecretKeyFactory`, …), tipo (`CIPHER`, `AEAD`, `WRAP`, `PBE`), si admite modo, tipos de `KeyStore`, protocolos TLS con `isVersion`, curvas, `cryptographicallyStrong` para generadores aleatorios. Un test falla si un nombre carece de categoría. Los nombres se toman de la documentación de nombres estándar del JDK y de los proveedores, citando la fuente.
- `crypto-dependencies.yaml`: coordenadas → descripción + URL de fuente.
- `config-keys.yaml`: patrones de clave con `valuePolicy` (`RECORD`/`REDACT`), términos de denegación (FR-035), extensiones y claves de referencia a keystores (FR-036).

## 9. Modelo de seguridad

### 9.1 Límites de confianza y amenazas

| Amenaza | Vector | Control |
|---|---|---|
| Path traversal | `path` de API, rutas en ficheros | FR-002: validación léxica antes de tocar el disco (`..`, NUL, controles, UNC, `\\?\`, `\\.\`, nombres reservados, punto o espacio final, ADS); después `toRealPath()` de la raíz del proyecto y comparación con la raíz permitida. Respuesta única 422 que no revela si la ruta existe |
| Fuga NTLM / acceso de red por rutas | Rutas UNC o `file://` en la API o en configuración | Rechazo léxico de UNC antes de cualquier acceso; las referencias a keystores son solo cadenas (FR-036); `allowed-roots` no admite UNC (FR-005) |
| Enlaces simbólicos/junctions | Repositorio con enlace a `C:\Users\…` o `/proc/self/environ` | La raíz del proyecto se resuelve una vez; dentro del proyecto no se sigue ningún enlace (`NOFOLLOW_LINKS`), se omite con advertencia. Las junctions no son `isSymbolicLink`: T7 verifica empíricamente el método de detección (atributos de NIO y comparación de `toRealPath` con la ruta léxica) con una junction real |
| TOCTOU | Sustitución de un directorio por un enlace entre validación y lectura | Revalidación de la raíz en cada Run; por fichero, apertura sin seguir enlaces, `isRegularFile(NOFOLLOW_LINKS)` y comprobación de la ruta real tras abrir (FR-004). Riesgo residual aceptado: NIO no ofrece `openat`; mitigado con `:ro` |
| Enlaces duros | Fichero del proyecto enlazado a otro fuera | No detectable de forma portable. Riesgo residual aceptado; mitigado porque los enlaces duros no cruzan sistemas de ficheros y el volumen es `:ro` y dedicado |
| Ficheros especiales | FIFO, dispositivos, `aux.java` | Solo ficheros regulares; nombres reservados rechazados en el recorrido (FR-004) |
| Bomba de ficheros | Ficheros enormes, millones de ficheros, directorios profundos | Límites de FR-016 sobre bytes realmente leídos (lectura acotada a máx + 1), incluido total de bytes y número de hallazgos y advertencias |
| Parser DoS | Expresiones anidadas, ficheros patológicos | Hilo con pila acotada, timeout, captura de `StackOverflowError` |
| XXE/entity expansion | `pom.xml` hostil | Se rechaza cualquier `DOCTYPE` (FR-033). Si el lector es JAXP: `disallow-doctype-decl=true`, `ACCESS_EXTERNAL_DTD` y `ACCESS_EXTERNAL_SCHEMA` vacíos. Si es el lector de `maven-model`, que no usa JAXP, T18 verifica su comportamiento con fixtures y añade un rechazo previo de `DOCTYPE` |
| Interpolación hostil | Propiedades cíclicas o exponenciales en `pom.xml` | 10 niveles máximo, detección de ciclos, sin `env.*`/`settings.*`/`project.*` (FR-031) |
| YAML hostil | Alias recursivos, tags arbitrarios, anidamiento | SnakeYAML solo en modo `compose` (árbol de nodos, sin construir objetos), `LoaderOptions` con `maxAliasesForCollections` bajo, `allowRecursiveKeys=false`, límite de anidamiento y `codePointLimit`; límite de tamaño antes de parsear |
| Archivos binarios/JAR/ZIP | JARs en el repo | No se abren archivos comprimidos en MVP 1 |
| Ejecución de código | Scripts, `pom` con plugins | Nunca se invoca `mvn`, `gradle`, `java` ni procesos; sin reflexión sobre clases del objetivo (NFR-008) |
| Fuga de secretos | Evidencias, atributos, advertencias, logs, API | Política de redacción §9.3; advertencias sin mensajes de excepción (FR-015); test de canarios |
| Volcado de memoria | Core dump o heap dump con secretos en el heap | Riesgo residual aceptado (los `String` no se pueden borrar); `ulimit core=0` en Docker y sin `HeapDumpOnOutOfMemoryError` |
| XSS en informe HTML | Nombres de fichero, claves y extractos con `<script>`, `javascript:`, controles bidi | Autoescape (`th:text`; prohibidos `th:utext` y `[(...)]`), sin JS, sin atributos `style` ni `on*`, sin URLs derivadas del proyecto en `href`/`src`, un único bloque `<style>`. CSP `default-src 'none'; style-src 'sha256-<hash del bloque>'; base-uri 'none'; form-action 'none'` en `meta` y además `frame-ancestors 'none'` en la cabecera HTTP |
| Log injection | Rutas con `\n`, controles bidi | Saneado de NFR-009 en toda salida; la ruta cruda se conserva internamente para `FindingId` |
| Acceso no autorizado a la API | Proceso local o red | Loopback por defecto, token Bearer de NFR-015, comparación `MessageDigest.isEqual` sobre SHA-256, token nunca en URL ni en logs |
| DNS rebinding / CSRF / CORS | Página web en el navegador local | El token en cabecera es el control principal (una página ajena no puede añadirlo sin preflight ni lo conoce). Defensa en profundidad: validación de `Host`, sin CORS, sin cookies (NFR-017) |
| Exposición de actuator | `/actuator/env`, `/actuator/beans` | Solo `health` expuesto, `show-details=never` |
| SSRF | n/a MVP 1 | La aplicación no hace peticiones salientes |
| Cadena de suministro propia | Dependencias vulnerables | Versiones fijadas, `dependency-check`, `maven-enforcer` (convergencia, sin SNAPSHOT, sin rangos, `requirePluginVersions`) |

### 9.2 Principios

- Solo lectura sobre el proyecto objetivo. En Docker el volumen se monta `:ro`.
- Cuenta de BD con privilegios mínimos (sin DDL en runtime; Flyway usa credencial de migración distinta).
- Secretos de la propia aplicación (token, credenciales BD) desde variables de entorno o ficheros de secretos (`*_FILE`); nunca en el repositorio ni en logs.

### 9.3 Política de redacción

1. Configuración: contrato único de FR-034 y FR-035 (claves normalizadas, valores redactados por defecto, lista blanca `RECORD`, denegación por términos que prevalece, multilínea siempre redactado, placeholders sin valor por defecto).
2. Extractos de código: se reconstruyen desde el AST de la llamada. Cada regla declara en sus metadatos qué posiciones de argumento se conservan (por ejemplo JCA-001: argumento 0 y argumento de proveedor). El resto se emite como `"<redacted>"` sin leer su valor. En posiciones conservables solo se admiten literales de cadena o enteros; cualquier otra expresión (arrays, `getBytes`, `toCharArray`, llamadas, text blocks) se sustituye por `<expr>`.
3. Validación de literales conservados (también para valores de atributo `algorithm`, `type`, `provider`, `protocol`, `curve`): deben cumplir `^[A-Za-z0-9._+\-/]{1,64}$`. Si el valor no está en `algorithms.yaml`, se conserva solo si además no contiene 24 o más caracteres hexadecimales o base64 consecutivos. En otro caso: `<redacted>` con estado `UNRESOLVED`.
4. Llamadas «sumidero de secretos», cuyos argumentos de contraseña, sal, IV, semilla o clave nunca se leen: `PBEKeySpec`, `SecretKeySpec`, `IvParameterSpec`, `GCMParameterSpec` (IV), `SecureRandom(byte[])`, `setSeed`, `KeyStore.load`, `KeyStore.getInstance(File, char[])`, `System/Security.setProperty` con clave sensible. Lista en el catálogo.
5. No se persisten ni muestran contenidos de keystores o certificados; solo la referencia de FR-036.
6. Advertencias: sin mensajes de excepción ni contexto de parser (FR-015).
7. Test obligatorio: fixtures con «canarios» (cadenas únicas) en contraseñas y claves de configuración, YAML multilínea y placeholders, `byte[]`, hex de 32 y 64 caracteres, text blocks, constantes, posición de algoritmo, nombre de fichero con controles y origen de errores de sintaxis; ningún canario puede aparecer en BD, informes, API ni logs (procedimiento en §11).

## 10. Informe

- JSON: `{schemaVersion, run: {…volátil…}, content: {coverage, rules, findings[], dependencies[], inventory[]}}`. `contentHash = SHA-256(canonical(content))` con la codificación canónica de ADR-0010. Orden de findings: ruta, línea, columna, ruleId, elemento, id. Orden de dependencias: ruta, línea, coordenadas. Marcas de tiempo solo en `run`.
- El `contentHash` es único por Run (no por formato): el HTML lo muestra en el pie y la API lo devuelve en `X-Content-Hash`. Identifica contenido; no prueba autoría ni ausencia de manipulación.
- HTML: plantilla Thymeleaf en modo standalone (sin Spring), un solo fichero, un único bloque `<style>`, sin JS ni atributos `style`. Secciones: resumen, cobertura y límites, inventario, detalle de hallazgos, dependencias, reglas aplicadas.
- No contiene riesgo ni puntuaciones (FR-047).

## 11. Estrategia de pruebas

| Nivel | Qué | Herramientas |
|---|---|---|
| Unitarias | Dominio, normalización de algoritmos, resolución de constantes, redacción | JUnit 5, AssertJ |
| Reglas (golden) | Cada regla con fixtures `positive/`, `negative/`, `edge/` y `expected.json` (ver «Gobierno de goldens») | JUnit 5 parametrizado |
| Calidad de hallazgos | Corpus etiquetado independiente (NFR-006); precisión/recall por regla; falla si baja de la línea base | Informe en `target/quality` |
| Arquitectura | Reglas de capas, de dependencias y de APIs prohibidas (NFR-008) | ArchUnit, `maven-enforcer` |
| Cobertura | NFR-005 | JaCoCo `check` |
| Integración | Persistencia con PostgreSQL real; adaptadores reales extremo a extremo | Testcontainers, Flyway; módulo `app` |
| API | Contratos, errores, paginación, auth, cabeceras | Spring Boot Test + MockMvc; `RANDOM_PORT` para binding; validación contra OpenAPI generado |
| Seguridad | Path traversal, symlinks, junctions, UNC, ficheros especiales, ficheros gigantes, XXE, YAML bomb, XSS en informe, canarios, token, `Host` | Fixtures maliciosos generados en test (no versionados si son grandes) |
| Regresión | Hash de informe estable sobre proyecto de referencia, también moviendo el proyecto, invirtiendo el orden de enumeración y cambiando locale (`tr_TR`), zona horaria y codificación | Golden hash |
| Rendimiento | NFR-007 | `@Tag("perf")`, perfil Maven `perf` documentado, fuera del build rápido |
| Versiones Java | Fixtures con sintaxis de Java 8, 11, 17, 21 (records, sealed, switch patterns), BOM, CRLF, ficheros vacíos | Golden (T10) |

Política de dobles: los analizadores se prueban con ficheros reales. Los casos de uso de `application` se prueban con dobles en memoria escritos a mano (`InMemoryProjectSource`, repositorios en memoria) que superan el mismo test de contrato que los adaptadores reales; Mockito solo para provocar fallos en límites. Las pruebas con adaptadores reales viven en `app`.

Gobierno de goldens:
- `expected.json` es una lista ordenada de `{ruleId, file, startLine, startColumn, endLine, endColumn, element, category, attributes[], confidence, classification}` más un campo `why` escrito a mano por caso. No incluye `id` ni `explanation`, que tienen tests propios (estabilidad del id en T4).
- Comparación por igualdad exacta de la lista, sin subconjuntos. En `negative/` el `expected.json` es `[]` y su ausencia hace fallar la prueba.
- El `expected.json` se escribe a mano antes de implementar la regla. Solo se regenera con `-Dgolden.update=true`, que hace fallar CI si está activa; los cambios de goldens van en commit propio con justificación en la PR. T14 fija el procedimiento.

Procedimiento de canarios (T30): análisis completo vía API con nivel raíz `TRACE`, capturando todos los appenders; se buscan los canarios de §9.3.7 y el token en el volcado SQL de la BD, respuestas de la API, JSON, HTML y logs; 0 apariciones.

Entorno: Testcontainers y Docker son obligatorios en CI; en CI una prueba que no encuentra Docker falla, en local solo se omite con una propiedad explícita. Las pruebas específicas de Windows (`CON`, ADS, junctions) usan `@EnabledOnOs(WINDOWS)` y tienen equivalente POSIX (FIFO, enlaces duros) con `@EnabledOnOs(LINUX)`; CI ejecuta ambos sistemas.

## 12. Puntos de extensión

- MVP 2: `Assessment` y `RiskRule` en `domain`; `PqcReadiness` como paquete nuevo; puertos nuevos; UI.
- MVP 3: puerto `AiProvider`; el agente solo lee Findings vía casos de uso de consulta; sin herramientas de ejecución.
- MVP 4: `RunComparator` usa `FindingId` estable; tablas de usuarios y auditoría; endpoint de CI.

## 13. Despliegue (MVP 1)

`docker-compose.yml`: servicios `app` y `db` (PostgreSQL fijada por digest). Dos redes: una `internal: true` con `app` y `db`, otra para publicar `app` solo en `127.0.0.1:<puerto>`; el puerto de BD no se publica. La app escucha en `0.0.0.0` dentro del contenedor (perfil `docker`). Endurecimiento de NFR-014: UID numérico no root, `read_only: true` con `tmpfs` en `/tmp`, `cap_drop: [ALL]`, `security_opt: no-new-privileges:true`, límites de memoria, CPU y PIDs, `ulimit core=0`, sin `privileged` ni socket de Docker, volumen de proyectos `:ro`, secretos por fichero.
