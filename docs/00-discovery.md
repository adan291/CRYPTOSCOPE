# CRYPTOSCOPE — Fase A: Discovery

Fecha: 2026-12-05. Estado: propuesta para revisión.

## 1. Diagnóstico del entorno

| Elemento | Hallazgo | Implicación |
|---|---|---|
| `D:\CRYPTOSCOPE` | Carpeta vacía. No hay código, git ni configuración previa. | Proyecto nuevo, nada que preservar. |
| Java por defecto | Temurin 25.0.4 (`JAVA_HOME` apunta a JDK 25). | Compilar con el JDK por defecto produciría bytecode/API no verificados contra Java 21. Se exige toolchain con JDK 21 y `maven.compiler.release=21`. |
| JDK 21 | Existe en `C:\Program Files\Java\jdk-21`. | Utilizable vía Maven Toolchains o `JAVA_HOME` en el build. |
| Maven | 3.9.9. | Suficiente para Spring Boot 3.5.x / 4.x. |
| Docker | 29.9.3, daemon accesible. | Testcontainers y Compose viables. |
| Node | 22.15 | No se necesita en MVP 1 (sin SPA). |
| Git | 2.45.1 | Se inicializará repositorio en T1. |
| Spring Boot | Último 3.x en Maven Central: 3.5.16. Existe 4.x (4.2.0). | Ver ADR-0002: la línea 3.5 puede estar fuera de soporte OSS; no he podido verificarlo en fuente primaria. |
| JavaParser | Último: 3.28.2. | Candidato para el análisis estático (ADR-0004). |

No se ha inspeccionado nada fuera de `D:\CRYPTOSCOPE` salvo las versiones de herramientas indicadas.

## 2. Alternativas arquitectónicas evaluadas

| Alternativa | Ventajas | Inconvenientes | Decisión |
|---|---|---|---|
| Monolito en un único módulo Maven con paquetes hexagonales | Mínimo arranque | El dominio puede importar Spring sin que el compilador lo impida; solo ArchUnit lo detecta | Rechazada |
| **Monolito modular con módulos Maven por capa/adaptador** | El compilador impide que el dominio dependa de infraestructura; extracción futura sencilla | Más `pom.xml` | **Elegida** (ADR-0001) |
| Microservicios | Escalado independiente | Complejidad operativa sin necesidad demostrada | Rechazada |
| Spring Modulith | Verificación de módulos por convención | No sustituye aislamiento de capas; añade dependencia | Rechazada de momento |

## 3. Cuestionamientos a la propuesta inicial

1. **"Aplicar reglas verificables" en MVP 1 mezcla detección y riesgo.** Se separan: en MVP 1 hay reglas de *detección* (hecho observado). Los juicios de riesgo son una entidad distinta (`Assessment`) que llega en MVP 2. Un `Finding` nunca contiene un veredicto. Así se cumple "no mezclar presencia, sospecha, riesgo confirmado e información insuficiente" desde el modelo de datos (ADR-0003).
2. **Gradle y análisis de dependencias transitivas.** Resolver el árbol real de dependencias exige ejecutar Maven/Gradle o descargar artefactos, lo que viola el requisito de no ejecutar scripts del proyecto objetivo. MVP 1 solo analiza dependencias *declaradas* en `pom.xml`, con versiones resueltas únicamente por propiedades locales y `dependencyManagement` del propio fichero. Gradle (scripts Groovy/Kotlin, ejecutables) solo admite heurística textual de confianza baja; se aplaza (ADR-0007).
3. **Acceso a proyectos.** Clonar repositorios Git ejecuta código de git (hooks, filtros, submódulos) y subir ZIP introduce riesgo de zip-slip. MVP 1 solo acepta ruta local dentro de raíces permitidas (ADR-0005).
4. **Autenticación.** Una API que lee rutas del disco no puede quedar abierta. Aunque la gestión multiusuario es MVP 4, MVP 1 exige escucha en loopback y token estático configurado (ADR-0009). Propuesta pendiente de tu confirmación.
5. **Frontend.** No se construye SPA en MVP 1. El informe HTML estático autocontenido es la primera interfaz. La UI interactiva llega tras estabilizar los contratos REST (MVP 2).
6. **Versión de Spring Boot.** Ver ADR-0002 y pregunta abierta Q1.
7. **PQC en Java.** El soporte nativo de ML-KEM/ML-DSA en el JDK no existe en 21. Mi recuerdo es que aparece en JDK posteriores (JEP 496/497, JDK 24), pero **no está verificado**. Se verificará con fuente primaria al especificar MVP 2; no se escribe ninguna regla basada en ello antes.

## 4. Riesgos del producto

| ID | Riesgo | Mitigación |
|---|---|---|
| R1 | Falsos positivos que destruyen la credibilidad | Corpus etiquetado con fixtures negativos; métricas de precisión por regla; confianza explícita; clasificación `INSUFFICIENT_INFO` en lugar de adivinar |
| R2 | Falsos negativos por uso indirecto (reflexión, wrappers propios, constantes en otra clase) | Documentar límites de cada regla; no prometer exhaustividad; informe lista qué *no* se analizó |
| R3 | El analizador es vector de ataque (repo hostil) | Modelo de amenazas (design §9), límites de recursos, parsers endurecidos, pruebas con fixtures maliciosos |
| R4 | Evidencias que filtran secretos del repo analizado | Política de redacción: nunca se almacenan valores de propiedades sensibles ni literales fuera de posiciones de nombre de algoritmo |
| R5 | Resolución de símbolos incompleta sin classpath | Confianza `MEDIUM`/`LOW` cuando el tipo no se resuelve; no ejecutar build para obtener classpath |
| R6 | Alcance excesivo | Backlog explícito fuera de MVP (sección 5); cada tarea con verificación |
| R7 | Compatibilidades PQC inventadas | Toda afirmación de compatibilidad requiere cita de fuente primaria en el catálogo; si no, `UNKNOWN` |
| R8 | Reproducibilidad rota por timestamps/orden | Orden canónico, hash de contenido excluyendo metadatos volátiles, test de doble ejecución |
| R9 | Deriva de reglas sin versionar | Ruleset con versión semántica; cada finding registra `ruleId` + `ruleVersion` |
| R10 | Dependencia del soporte de Spring Boot 3.5 | Spring confinado a `api` y `app`; migración acotada |

## 5. Fuera del MVP 1

Gradle; dependencias transitivas; clonado Git; subida ZIP; análisis de bytecode/JAR; escaneo de certificados X.509 binarios y keystores (solo se detectan *referencias*); riesgo y puntuaciones; PQC; IA; comparación histórica; CI/CD; multiusuario; SPA; análisis dinámico; otros lenguajes.

## 6. MVP propuesto

Se mantiene la secuencia 1-4 del encargo con dos ajustes: (a) MVP 1 usa reglas de detección, el motor de riesgo pasa íntegro a MVP 2; (b) la comparación entre ejecuciones se adelanta parcialmente a MVP 1 solo en el sentido de garantizar reproducibilidad (mismo hash), sin UI de diff.

## 7. Preguntas abiertas

| ID | Pregunta | Propuesta por defecto |
|---|---|---|
| Q1 | ¿Spring Boot 3.5.16 (como pides) o 4.x? | 3.5.16 con ADR que documenta el riesgo de fin de soporte; revisar antes de implementar |
| Q2 | ¿Aceptas token estático + loopback en MVP 1? | Sí |
| Q3 | ¿Aceptas aplazar Gradle y repositorios Git/ZIP? | Sí |
| Q4 | ¿Idioma de código, API y documentación? | Documentación en español; identificadores de código y API en inglés |
| Q5 | ¿Licencia y nombre de `groupId`? | `io.cryptoscope`, sin licencia hasta que decidas |
| Q6 | ¿Hay un proyecto Java real de referencia para el criterio de éxito 1? | Un proyecto open source pequeño elegido en T20, con tu aprobación |
