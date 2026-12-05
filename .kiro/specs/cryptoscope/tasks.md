# CRYPTOSCOPE — Plan de tareas (MVP 1)

Estado: borrador. No iniciar T1 hasta aprobar requisitos/diseño y completar T0.
Cada tarea es pequeña y termina con una verificación ejecutable. Una tarea no se marca hecha si su verificación falla.

Leyenda: `[ ]` pendiente, `[x]` hecha (PR mergeada en `develop`).

Proceso de entrega: cada tarea sigue `.kiro/specs/delivery-workflow/` (rama `feature/tNN-<slug>`, PR hacia `develop` con `/deliver`, espera a la revisión de Codex hasta monitor en `0`, merge por el usuario). Una tarea no está hecha hasta que su PR está mergeada.

## Fase C — Revisión crítica

- [ ] **T0** Revisión independiente con tres subagentes (arquitecto de software, especialista en criptografía/seguridad, ingeniero de calidad/testing). Cada uno recibe requirements, design y ADRs y debe objetar. Resolver cada objeción (aceptar, rechazar con justificación) y actualizar los documentos. Verificación: `docs/reviews/` contiene tres informes y una tabla de resolución.

## Cimientos

- [ ] **T1** Repositorio y esqueleto Maven multi-módulo (`domain`, `application`, 4 adaptadores, `api`, `app`), JDK 21 vía toolchain, `release=21`, `maven-enforcer` (JDK ≥ 21, sin SNAPSHOT, convergencia), `.gitignore`, `git init` (repositorio y `.gitignore` ya existen: solo ampliar `.gitignore` si hace falta). Req: NFR-001. Verif.: `mvn -q verify` en verde con JDK 25 por defecto y compila con release 21.
- [ ] **T2** Pruebas de arquitectura (ArchUnit) y restricciones de dependencias por módulo. Req: NFR-002, 003, 004, 016. Verif.: test que falla si `domain` importa `org.springframework`; comprobado introduciendo una violación temporal.
- [ ] **T3** Dominio base: identificadores, `Location`, `Confidence`, `Classification`, `Category`, `Attribute`, `Evidence`, `Finding` (inmutable, validado). Req: FR-028. Verif.: tests unitarios de invariantes.
- [ ] **T4** `FindingId` determinista y orden canónico. Req: FR-014. Verif.: tests de estabilidad e independencia de `runId`.
- [ ] **T5** Dominio de reglas: `DetectionRule`, `RuleId` (formato validado), `Ruleset`, versionado semántico. Req: FR-043. Verif.: tests de formato y versión.
- [ ] **T6** `AnalysisRun`, estados y transiciones válidas, `Coverage`, `Warning`, `Limits`. Req: FR-011, FR-016, FR-017. Verif.: tests de transiciones inválidas.

## Acceso seguro a proyectos

- [ ] **T7** Adaptador `projectsource`: validación de rutas, raíces permitidas, `toRealPath`, enlaces simbólicos y junctions, nombres reservados de Windows. Req: FR-002. Verif.: tests de seguridad (traversal, symlink hacia fuera, `CON`, ADS).
- [ ] **T8** Límites de recursos (tamaño, número, profundidad, tiempo total) y hash de fuente. Req: FR-016, FR-017. Verif.: fixtures generados en test que exceden cada límite.
- [ ] **T9** Redacción y saneado: `Redactor` de extractos y valores, saneado de logs. Req: FR-035, NFR-009. Verif.: tests unitarios con canarios.

## Descubrimiento Java

- [ ] **T10** Infraestructura del analizador Java: JavaParser (versión a fijar tras comprobar nivel de lenguaje soportado), ejecución con timeout y pila acotada, `PARSE_ERROR` como advertencia. Req: FR-015. Verif.: fichero inválido y fichero patológico no abortan el análisis.
- [ ] **T11** Catálogos YAML (`algorithms`, `config-keys`, `crypto-dependencies`) y `RuleCatalog` con validación al arrancar; el build falla si una regla carece de fixture positivo/negativo. Req: FR-042, FR-043. Verif.: test que elimina un fixture y espera fallo.
- [ ] **T12** Resolución de tipo del receptor y cálculo de confianza (imports explícitos, comodín, FQN, clase homónima). Req: FR-026, FR-027. Verif.: golden con casos `com.acme.Cipher`.
- [ ] **T13** Resolución de constantes locales (literales, `static final`, concatenación). Req: FR-023. Verif.: golden `RESOLVED`/`UNRESOLVED`.
- [ ] **T14** Regla CS-DET-JCA-001 (`Cipher`) de extremo a extremo con fixtures positivos, negativos y de borde (`"AES"`, `"AES/GCM/NoPadding"`, variable, comentario, string suelta). Req: FR-020, 027, 028. Verif.: golden. **Es el corte vertical de referencia: se revisa antes de continuar.**
- [ ] **T15** Reglas JCA-002 a JCA-006 (Digest, Signature, KeyGen, KeyAgreement, Factories/Mac). Req: FR-021. Verif.: golden por regla.
- [ ] **T16** Reglas JCA-007 (Random) y JCA-008 (key size, asociación intraprocedural). Req: FR-021, FR-022. Verif.: golden incluida asociación y caso `LOW` no asociado.
- [ ] **T17** Reglas TLS-001 a TLS-003, PRV-001, IMP-001. Req: FR-021, FR-024, FR-025, FR-037. Verif.: golden.
- [ ] **T18** Analizador `pom.xml` seguro (XXE desactivado), propiedades locales, `dependencyManagement`, `UNRESOLVED_EXTERNAL`, catálogo cripto. Req: FR-030, 031, 032, 033. Verif.: pom con DTD hostil rechazado; goldens de resolución.
- [ ] **T19** Analizador de configuración `properties`/YAML seguro, lista blanca de claves, redacción, referencias a keystores sin lectura. Req: FR-034, 035, 036. Verif.: canarios no aparecen en la salida; el fichero keystore referenciado no se abre (verificado con fixture inaccesible).

## Aplicación y persistencia

- [ ] **T20** Casos de uso: `RegisterProject`, `StartAnalysis`, `ExecuteAnalysis`, consultas de hallazgos/inventario/dependencias/reglas. Req: FR-001, 010, 013, 040, 041. Verif.: tests con `ProjectSource` real sobre fixtures; Mockito solo para repositorios.
- [ ] **T21** Persistencia: migraciones Flyway, repositorios JDBC. Req: NFR-013. Verif.: tests con Testcontainers PostgreSQL (ida y vuelta de todos los agregados, índices, cascada).
- [ ] **T22** Ejecución asíncrona, recuperación al arranque, exclusión de análisis concurrentes. Req: FR-010, 012, 013. Verif.: test de integración que simula caída con Run en `RUNNING`.

## API e informes

- [ ] **T23** Capa REST: controladores, validación, problem+json, paginación. Req: FR-001, 003, 011, 040-042, NFR-012. Verif.: tests MockMvc.
- [ ] **T24** Seguridad de la API: token Bearer, loopback, arranque rechazado sin token, `/actuator/health` abierto. Req: NFR-015. Verif.: tests de 401/200 y de arranque fallido.
- [ ] **T25** OpenAPI generado y test de contrato. Req: NFR-011. Verif.: el spec generado coincide con el snapshot versionado.
- [ ] **T26** Informe JSON canónico y `contentHash`. Req: FR-044, 046, 047. Verif.: golden y comprobación de ausencia de campos de riesgo.
- [ ] **T27** Informe HTML autocontenido con CSP. Req: FR-044, 045. Verif.: fixture con `<script>` en nombre de fichero y extracto aparece escapado; test de cabeceras.
- [ ] **T28** Reproducibilidad: dos ejecuciones producen el mismo hash. Req: FR-014. Verif.: test de integración extremo a extremo.

## Calidad y entrega

- [ ] **T29** Corpus de calidad etiquetado y medición de precisión/recall por regla. Se propone al usuario un proyecto open source Java pequeño para validación manual. Req: NFR-006, criterio de éxito 1. Verif.: informe `target/quality`; umbrales confirmados y versionados.
- [ ] **T30** Pruebas de seguridad transversales: canarios en BD/logs/API/informes, fixtures maliciosos extremo a extremo, NFR-008 (sin procesos ni red). Req: NFR-008, 009. Verif.: suite `security` en verde.
- [ ] **T31** Rendimiento sobre repo sintético. Req: NFR-007. Verif.: test `perf` con medición registrada.
- [ ] **T32** `dependency-check` y fijación de versiones. Req: NFR-010. Verif.: build falla ante CVE alta simulada.
- [ ] **T33** Dockerfile y `docker-compose.yml` endurecidos. Req: NFR-014. Verif.: `docker compose up` y análisis completo de un fixture con volumen `:ro`.
- [ ] **T34** Verificación de trazabilidad: cada FR/NFR de MVP 1 tiene tarea y prueba; actualizar documentación y ADRs. Verif.: script que cruza IDs de requisitos con etiquetas `@Requirement("FR-xxx")` en tests.

## Dependencias entre tareas

T1 → T2 → T3 → T4/T5/T6 → T7 → T8 → T9 → T10 → T11 → T12 → T13 → T14 (revisión) → T15-T17 → T18-T19 → T20 → T21 → T22 → T23 → T24 → T25 → T26 → T27 → T28 → T29-T34.
T18/T19 pueden hacerse antes que T15-T17 si conviene; T20 requiere al menos T14.
