# CRYPTOSCOPE — Diseño

Estado: borrador para revisión. Alcance detallado: MVP 1. MVP 2-4 solo como puntos de extensión.

## 1. Contexto del sistema

```mermaid
flowchart LR
    U[Usuario / Auditor] -->|REST + token| C[CRYPTOSCOPE]
    C -->|lectura solo| FS[(Proyecto Java en disco<br/>contenido NO confiable)]
    C --> DB[(PostgreSQL)]
    C -.MVP 3, opcional.-> AI[Proveedor IA<br/>Ollama / otros]
    C -->|genera| R[Informes JSON / HTML]
```

Límites de confianza: el contenido de `FS` y cualquier salida de `AI` son no confiables. El usuario está autenticado por token.

## 2. Arquitectura hexagonal y módulos Maven

```mermaid
flowchart TB
    subgraph app[cryptoscope-app · Spring Boot, composición]
    end
    subgraph api[cryptoscope-api · REST, OpenAPI, seguridad web]
    end
    subgraph application[cryptoscope-application · casos de uso y puertos]
    end
    subgraph domain[cryptoscope-domain · Java puro]
    end
    subgraph adapters[Adaptadores de salida]
      A1[adapter-projectsource<br/>FS seguro]
      A2[adapter-analysis-java<br/>JavaParser, maven-model, YAML/properties]
      A3[adapter-persistence<br/>JDBC + Flyway]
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
- `application` → `domain`.
- `adapter-*` → `application`, `domain`, su librería. Nunca entre adaptadores.
- `api` → `application`, `domain`, Spring Web/Security, springdoc.
- `app` es el único módulo que conoce todos; contiene el `@SpringBootApplication` y los `@Configuration` que cablean puertos con adaptadores.
- `application` no usa anotaciones de Spring. Las transacciones se gestionan en el adaptador de persistencia (unidad de trabajo por caso de uso expuesta como puerto `AnalysisRunRepository.saveCompleted(...)`).

Abstracciones evitadas deliberadamente: no hay puerto para «reloj», «ids» ni «eventos» hasta que haya segunda implementación o necesidad de test; `Clock` de JDK se inyecta directamente.

Puertos de MVP 1:

| Puerto (application) | Adaptador | Notas |
|---|---|---|
| `ProjectSource` | adapter-projectsource | Enumera y lee ficheros con validaciones y límites; único acceso al FS |
| `CryptoAnalyzer` (uno por tipo de artefacto: `JavaSourceAnalyzer`, `MavenPomAnalyzer`, `ConfigAnalyzer`) | adapter-analysis-java | Reciben contenido en memoria, no rutas |
| `ProjectRepository`, `AnalysisRunRepository`, `FindingRepository` | adapter-persistence | |
| `ReportRenderer` | adapter-reporting | Un renderer por formato |
| `RuleCatalog` | adapter-analysis-java (carga YAML de recursos) | Catálogo de reglas, algoritmos y dependencias |

Puertos de MVP 2+ (no se crean ahora): `RiskPolicyCatalog`, `AiProvider`, `RunComparator`.

Los analizadores reciben `SourceFile(relativePath, bytes/text, hash)` y no acceden al disco: así el FS seguro es un solo punto auditable.

## 3. Modelo de dominio

```mermaid
classDiagram
    class Project { ProjectId id; String name; ProjectLocation location; Instant createdAt }
    class AnalysisRun { RunId id; ProjectId projectId; RunStatus status; ToolVersion toolVersion; RulesetVersion rulesetVersion; Limits limits; SourceHash sourceHash; Coverage coverage; List~Warning~ warnings; Instant startedAt; Instant finishedAt }
    class Finding { FindingId id; RunId runId; RuleRef rule; Category category; String element; Map~String,Attribute~ attributes; Location location; Evidence evidence; Confidence confidence; Classification classification; String explanation }
    class Attribute { String name; String value; ResolutionState state }
    class Location { RelativePath file; int startLine; int endLine }
    class Evidence { String excerpt; boolean redacted }
    class DependencyRef { Coordinates coords; VersionState version; String scope; Location declaredAt; boolean cryptoRelevant; String catalogSource }
    class DetectionRule { RuleId id; SemVer version; Category category; String description; List~String~ limitations; List~Reference~ references }
    class Ruleset { SemVer version; List~DetectionRule~ rules }
    class Report { RunId runId; Format format; ContentHash contentHash }
    Project "1" --> "*" AnalysisRun
    AnalysisRun "1" --> "*" Finding
    AnalysisRun "1" --> "*" DependencyRef
    Finding --> Location
    Finding --> Evidence
    Finding "1" --> "*" Attribute
    Finding --> DetectionRule : rule ref
    Ruleset "1" --> "*" DetectionRule
    AnalysisRun --> Ruleset : usa versión
```

Invariantes:
- `Finding` es inmutable y no tiene campo de riesgo. En MVP 2 se añade `Assessment(findingIds, riskRuleRef, state, rationale)`; los `Finding` no cambian.
- `FindingId = SHA-256(ruleId | ruleVersion | relativePath | startLine | startColumn | element | atributos canónicos)`. No incluye `runId`; es independiente de `runId` para permitir comparar Runs (MVP 4) y garantizar reproducibilidad (FR-014).
- `Confidence` y `Classification` son ortogonales. Ejemplo: `Cipher.getInstance(algVar)` con receptor resuelto: `HIGH` + `INSUFFICIENT_INFO`.
- `Evidence.excerpt` se limita a 200 caracteres, una línea lógica, con literales no-algoritmo sustituidos por `"<redacted>"` (ver §9.3).
- `AnalysisRun` es la raíz de agregado de sus hallazgos; una vez en estado final es inmutable.
- Estados de Run: `PENDING → RUNNING → COMPLETED | COMPLETED_WITH_WARNINGS | FAILED`.

Categorías iniciales (`Category`): `SYMMETRIC_ENCRYPTION`, `ASYMMETRIC_ENCRYPTION`, `UNCLASSIFIED_CIPHER`, `HASH`, `MAC`, `SIGNATURE`, `KEY_GENERATION`, `KEY_AGREEMENT`, `KEY_DERIVATION`, `KEY_FACTORY`, `RANDOM`, `TLS_CONTEXT`, `TLS_CONFIG`, `KEYSTORE`, `TRUSTSTORE`, `PROVIDER`, `LIBRARY_IMPORT`, `DEPENDENCY`, `KEY_SIZE_INIT`.

## 4. Análisis Java: estrategia

Decisión (ADR-0004): AST con JavaParser, **sin** `JavaSymbolSolver` con classpath del proyecto en MVP 1.

- Se resuelve el receptor por: imports explícitos > nombre cualificado > imports comodín (`java.security.*`, `javax.crypto.*`) > desconocido. Esto determina la confianza (FR-026).
- Propagación de constantes: literales; `static final String` en la misma clase/fichero; concatenación de literales. No se siguen campos de otras clases ni llamadas a métodos.
- Asociación de `initialize/init(keySize)` con su `getInstance`: misma variable local o campo en el mismo método (análisis intraprocedural simple).
- Cada regla es una clase Java pequeña que implementa `DetectionRuleMatcher` y se registra junto a metadatos YAML (id, versión, descripción, limitaciones, referencias). El YAML no contiene lógica.
- Nivel de lenguaje: se configura `ParserConfiguration.LanguageLevel` al máximo soportado por la versión de JavaParser fijada. Proyectos con features más nuevas que el parser generan `PARSE_ERROR` con advertencia, no fallo. Verificar el nivel máximo en T7.
- Cada fichero se parsea en un hilo con tiempo máximo y pila acotada; `StackOverflowError`/`OutOfMemoryError` local se capturan y degradan a advertencia.

Limitaciones declaradas en el informe: reflexión, wrappers propios, constantes en otras clases, ficheros generados en build, anotaciones, Kotlin/Scala/Groovy.

## 5. Flujo principal: análisis

```mermaid
sequenceDiagram
    participant U as Usuario
    participant API as api
    participant UC as RunAnalysis (application)
    participant PS as ProjectSource
    participant AN as Analyzers
    participant DB as Persistence
    U->>API: POST /projects/{id}/analyses
    API->>UC: start(projectId)
    UC->>DB: crea Run PENDING (409 si hay otro activo)
    API-->>U: 202 {analysisId}
    UC->>DB: Run RUNNING
    UC->>PS: enumerar(projectLocation, limits)
    PS-->>UC: SourceFile* + Warnings (límites, symlinks)
    loop cada fichero
        UC->>AN: analyze(SourceFile)
        AN-->>UC: Findings / DependencyRefs / Warnings
    end
    UC->>UC: ordenar canónico, calcular sourceHash
    UC->>DB: guarda Findings y Run COMPLETED(_WITH_WARNINGS)
    U->>API: GET /analyses/{id}/report?format=html
    API->>UC: renderReport(runId, format)
    API-->>U: informe
```

Ejecución asíncrona: `ExecutorService` acotado (pool = 1 por defecto, cola pequeña) en `app`. El caso de uso no conoce hilos. Sin broker de mensajes (YAGNI).

## 6. Contratos de API (MVP 1)

Prefijo `/api/v1`. Autenticación: cabecera `Authorization: Bearer <token>`. Errores: `application/problem+json`.

| Método y ruta | Entrada | Respuesta |
|---|---|---|
| `POST /projects` | `{name, path}` | 201 `Project` |
| `GET /projects`, `GET /projects/{id}` | | 200 / 404 |
| `POST /projects/{id}/analyses` | | 202 `{analysisId}` · 404 · 409 |
| `GET /projects/{id}/analyses` | `page,size` | lista de Runs |
| `GET /analyses/{id}` | | `AnalysisRun` con estado, cobertura, advertencias |
| `GET /analyses/{id}/findings` | `category, confidence, classification, file, page, size` | página de `Finding` |
| `GET /analyses/{id}/findings/{fid}` | | `Finding` completo |
| `GET /analyses/{id}/inventory` | | agrupación por categoría y algoritmo |
| `GET /analyses/{id}/dependencies` | `cryptoRelevant` | lista de `DependencyRef` |
| `GET /analyses/{id}/report` | `format=json|html` | informe (CSP restrictiva en HTML) |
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
    {"name": "mode", "value": "NOT_SPECIFIED", "state": "RESOLVED"}
  ],
  "location": {"file": "src/main/java/com/acme/Crypto.java", "startLine": 42, "endLine": 42},
  "evidence": {"excerpt": "Cipher.getInstance(\"AES\")", "redacted": false},
  "confidence": "HIGH",
  "classification": "USAGE",
  "explanation": "Invocación de Cipher.getInstance con transformación «AES» sin modo ni relleno explícitos; el comportamiento depende del proveedor."
}
```

La explicación describe hechos; no emite juicio de riesgo.

## 7. Persistencia

- PostgreSQL con Flyway. Acceso por Spring JDBC (`JdbcClient`), sin JPA: el dominio es inmutable y no se quiere mapeo objeto-relacional que filtre anotaciones al dominio (ADR-0006).
- Tablas: `project`, `analysis_run`, `analysis_warning`, `finding`, `finding_attribute`, `dependency_ref`, `report_artifact`.
- `finding`: columnas escalares indexadas (`run_id`, `category`, `confidence`, `classification`, `file`); atributos en tabla hija para filtrado fiable.
- Informes: se regeneran bajo demanda desde el modelo; se almacena solo `content_hash` por formato para verificar reproducibilidad.
- Sin almacenar ficheros fuente. Solo extractos de evidencia redactados.
- Retención: borrado en cascada por `run_id`; no hay borrado automático en MVP 1.

## 8. Reglas de MVP 1 (catálogo inicial)

| Id | Área | Detecta |
|---|---|---|
| CS-DET-JCA-001 | Cipher | `Cipher.getInstance` |
| CS-DET-JCA-002 | Digest | `MessageDigest.getInstance` |
| CS-DET-JCA-003 | Signature | `Signature.getInstance` |
| CS-DET-JCA-004 | KeyGen | `KeyPairGenerator/KeyGenerator.getInstance` |
| CS-DET-JCA-005 | KeyAgreement | `KeyAgreement.getInstance` |
| CS-DET-JCA-006 | KDF/Factory | `SecretKeyFactory`, `KeyFactory`, `Mac` |
| CS-DET-JCA-007 | Random | `SecureRandom`, `new Random` marcado como `PRESENCE` de PRNG no criptográfico (sin veredicto) |
| CS-DET-JCA-008 | KeySize | `initialize(int)`/`init(int)` |
| CS-DET-TLS-001 | SSLContext | `SSLContext.getInstance`, `SSLParameters.setProtocols`, `setEnabledProtocols`, `setEnabledCipherSuites` |
| CS-DET-TLS-002 | Trust/Key managers | `TrustManagerFactory`, `KeyManagerFactory`, `KeyStore` |
| CS-DET-TLS-003 | System props | `System.setProperty("javax.net.ssl.*" / "jdk.tls.*")` |
| CS-DET-PRV-001 | Providers | `Security.addProvider`, `new BouncyCastleProvider()` |
| CS-DET-IMP-001 | Imports | paquetes criptográficos |
| CS-DET-MVN-001 | Dependencias | `pom.xml` |
| CS-DET-CFG-001 | Config | `application*.properties/yml` |
| CS-DET-CFG-002 | Referencias a keystores | rutas a ficheros de claves/certificados |

El ruleset arranca en `1.0.0`. Cambios de comportamiento de una regla suben su versión; cambios en el catálogo suben la del ruleset.

Catálogos de datos (YAML en `resources`): `algorithms.yaml` (nombre normalizado → familia, categoría; sin juicio de seguridad), `crypto-dependencies.yaml` (coordenadas → descripción + URL de fuente), `config-keys.yaml` (clave → sensible sí/no).

## 9. Modelo de seguridad

### 9.1 Límites de confianza y amenazas

| Amenaza | Vector | Control |
|---|---|---|
| Path traversal | `path` de API, rutas en ficheros | Normalizar y comparar `toRealPath()` con raíz permitida; rechazar `..`; en Windows rechazar nombres reservados y ADS (`:`) |
| Enlaces simbólicos/junctions | Repositorio con enlace a `C:\Users\…` | No seguir enlaces (`NOFOLLOW_LINKS`), omitir con advertencia; comprobar `isReparsePoint` en Windows |
| Bomba de ficheros | Ficheros enormes, millones de ficheros, directorios profundos | Límites: 2 MB/fichero, 50 000 ficheros, profundidad 30, tiempo/fichero 10 s, total 10 min (configurables; los efectivos se registran en el Run) |
| Parser DoS | Expresiones anidadas, ficheros patológicos | Hilo con pila acotada, timeout, captura de `StackOverflowError` |
| XXE/entity expansion | `pom.xml` hostil | `XMLConstants.FEATURE_SECURE_PROCESSING`, DTD y entidades externas desactivados |
| YAML hostil | Alias recursivos, tags arbitrarios | SnakeYAML `SafeConstructor`, `LoaderOptions` con `maxAliasesForCollections` y `codePointLimit` bajos |
| Archivos binarios/JAR/ZIP | JARs en el repo | No se abren archivos comprimidos en MVP 1 |
| Ejecución de código | Scripts, `pom` con plugins | Nunca se invoca `mvn`, `gradle`, `java` ni procesos; sin reflexión sobre clases del objetivo |
| Fuga de secretos | Evidencias, logs, API | Política de redacción §9.3; test de canarios |
| XSS en informe HTML | Nombres de fichero y extractos con `<script>` | Autoescape, sin JS, sin recursos externos, CSP `default-src 'none'; style-src 'sha256-<hash del bloque de estilos>'`; cabecera `X-Content-Type-Options: nosniff` |
| Log injection | Rutas con `\n` | Saneado de caracteres de control antes de loguear |
| Acceso no autorizado a la API | Proceso local o red | Loopback por defecto, token Bearer, comparación en tiempo constante, token ≥ 32 bytes obligatorio |
| SSRF | n/a MVP 1 | La aplicación no hace peticiones salientes |
| Cadena de suministro propia | Dependencias vulnerables | Versiones fijadas, `dependency-check`, `maven-enforcer` (convergencia, sin SNAPSHOT) |

### 9.2 Principios

- Solo lectura sobre el proyecto objetivo. En Docker el volumen se monta `:ro`.
- Cuenta de BD con privilegios mínimos (sin DDL en runtime; Flyway usa credencial de migración distinta).
- Secretos de la propia aplicación (token, credenciales BD) solo desde variables de entorno o secretos de Docker; nunca en el repositorio.

### 9.3 Política de redacción

1. Valores de propiedades: se persisten únicamente si la clave está en la lista de valores no sensibles del catálogo. Cualquier otra clave: `<redacted>`.
2. Extractos de código: se reconstruyen desde el AST de la llamada. Los literales de cadena se conservan solo en la posición del argumento de algoritmo/tipo/proveedor/protocolo; los restantes se sustituyen por `"<redacted>"`. Los literales de más de 64 caracteres siempre se redactan.
3. Si un literal de posición permitida coincide con patrones de secreto (base64 largo, `-----BEGIN`), se redacta igualmente.
4. No se persisten ni muestran contenidos de keystores o certificados; solo su ruta.
5. Test obligatorio: fixtures con «canarios» (cadenas únicas) en contraseñas y claves; ningún canario puede aparecer en BD, informes, API ni logs.

## 10. Informe

- JSON: `{schemaVersion, run: {…volátil…}, content: {coverage, rules, findings[], dependencies[], inventory[]}}`. `contentHash = SHA-256(canonical(content))`. Orden: ruta, línea, ruleId, elemento. Marcas de tiempo solo en `run`.
- HTML: plantilla Thymeleaf en modo standalone (sin Spring), un solo fichero, estilos inline, sin JS. Secciones: resumen, cobertura y límites, inventario, detalle de hallazgos, dependencias, reglas aplicadas.
- No contiene riesgo ni puntuaciones (FR-047).

## 11. Estrategia de pruebas

| Nivel | Qué | Herramientas |
|---|---|---|
| Unitarias | Dominio, normalización de algoritmos, resolución de constantes, redacción | JUnit 5, AssertJ |
| Reglas (golden) | Cada regla con fixtures `positive/`, `negative/`, `edge/` y `expected.json` | JUnit 5 parametrizado |
| Calidad de hallazgos | Corpus etiquetado; precisión/recall por regla; falla si baja de umbral | Informe en `target/quality` |
| Arquitectura | Reglas de capas y de dependencias | ArchUnit, `maven-enforcer` (banned dependencies) |
| Integración | Persistencia con PostgreSQL real | Testcontainers, Flyway |
| API | Contratos, errores, paginación, auth | Spring Boot Test + MockMvc; validación contra OpenAPI generado |
| Seguridad | Path traversal, symlinks, ficheros gigantes, XXE, YAML bomb, XSS en informe, canarios, token | Fixtures maliciosos generados en test (no versionados si son grandes) |
| Regresión | Hash de informe estable sobre proyecto de referencia | Golden hash |
| Rendimiento | Repo sintético de 5 000 ficheros | Test etiquetado `@Tag("perf")`, fuera del build rápido |
| Versiones Java | Fixtures con sintaxis de Java 8, 11, 17, 21 (records, sealed, switch patterns) | Golden |
| Sin mocks falsos | Los analizadores se prueban con ficheros reales; Mockito solo en límites (por ejemplo `ProjectSource` en tests de casos de uso) | Revisión |

## 12. Puntos de extensión

- MVP 2: `Assessment` y `RiskRule` en `domain`; `PqcReadiness` como paquete nuevo; puertos nuevos; UI.
- MVP 3: puerto `AiProvider`; el agente solo lee Findings vía casos de uso de consulta; sin herramientas de ejecución.
- MVP 4: `RunComparator` usa `FindingId` estable; tablas de usuarios y auditoría; endpoint de CI.

## 13. Despliegue (MVP 1)

`docker-compose.yml`: servicios `app` y `db` (PostgreSQL con versión fijada), red interna, puerto de la app publicado solo en `127.0.0.1`, volumen de proyectos `:ro`, secretos por variables de entorno.
