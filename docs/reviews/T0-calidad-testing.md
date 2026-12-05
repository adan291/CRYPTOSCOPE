# Revisión crítica T0 — Calidad y testing

Rol: ingeniero de calidad y testing senior (revisión independiente).

Documentos revisados: `.kiro/specs/cryptoscope/requirements.md`, `design.md`, `tasks.md` (T0-T34) y los ADR 0001 a 0011 de `docs/adr/`.

Alcance: verificabilidad de FR y NFR de MVP 1, estrategia de golden tests y corpus de calidad, trazabilidad requisito-tarea-prueba, ejecutabilidad de las verificaciones de tareas y pruebas negativas o de regresión que faltan. No se revisa el contenido criptográfico ni la arquitectura, salvo donde afectan a la verificación.

### QA-01 — Referencias a tareas rotas tras la renumeración

- Severidad: Alta
- Ubicación: requirements.md NFR-006, NFR-007 y §4; design.md §4 (nivel de lenguaje); tasks.md T29.
- Descripción: las referencias apuntan a tareas que ya no corresponden con tasks.md.
  - NFR-006 dice «umbrales se confirman tras T20». T20 son los casos de uso. El corpus es T29.
  - NFR-007 dice «a validar en T20». El rendimiento es T31.
  - §4 dice «T22 verifica que ningún FR/NFR quede sin tarea ni prueba». T22 es ejecución asíncrona. La verificación de trazabilidad es T34.
  - design.md §4 dice «Verificar el nivel máximo en T7». T7 es `projectsource`. La infraestructura de JavaParser es T10.
  - T29 cita «criterio de éxito 1», que no existe en requirements.md.
  - §4 afirma que la matriz está en tasks.md «columna Req», pero tasks.md no tiene tabla, solo texto libre `Req: ...`.
- Propuesta: corregir NFR-006 a «T29», NFR-007 a «T31», §4 a «T34» y design §4 a «T10». En T29 sustituir «criterio de éxito 1» por «NFR-006» o definir el criterio en requirements.md. En §4 cambiar «columna Req» por «campo `Req:` de cada tarea». Añadir a T34 una comprobación de que toda referencia `T\d+` en requirements.md y design.md existe en tasks.md y que el título de esa tarea contiene la palabra clave esperada.

### QA-02 — NFR-005 (cobertura) sin herramienta, sin módulos exactos y sin tarea

- Severidad: Alta
- Ubicación: requirements.md NFR-005; tasks.md (ninguna tarea cita NFR-005).
- Descripción: ninguna tarea implementa ni verifica la cobertura. El método es «I», que no corresponde a una comprobación de build. Faltan la herramienta, la métrica por módulo y la definición de «adaptadores de análisis» (¿`adapter-analysis-java` solo, o también `adapter-projectsource`?). Tampoco se dice si el 80 % se mide por módulo o agregado, ni qué se excluye (clases generadas, `app`, configuración Spring). Si Testcontainers no corre sin Docker, la cobertura de persistencia cambia según el entorno.
- Propuesta: reescribir NFR-005 como «JaCoCo con `check` en `verify`: cobertura de líneas por módulo ≥ 80 % en `domain` y `application`, ≥ 70 % en `adapter-analysis-java` y `adapter-projectsource`; exclusiones solo las listadas en el POM raíz». Cambiar el método a «A (build)». Añadir a T1 la configuración de `jacoco-maven-plugin` con los umbrales, y a T34 la comprobación de que el informe de JaCoCo existe y no está vacío.

### QA-03 — NFR-006: corpus, TP/FP/FN, etiquetador y tamaño sin definir

- Severidad: Alta
- Ubicación: requirements.md NFR-006; tasks.md T29; design.md §11 («Calidad de hallazgos»).
- Descripción:
  - No hay definición de unidad de coincidencia, de TP, FP ni FN. No se dice si un hallazgo con el sitio correcto y `algorithm`, `mode`, `padding`, `classification` o `confidence` erróneos cuenta como TP, o como FP más FN.
  - No hay tamaño mínimo. Con un único proyecto open source pequeño, reglas como CS-DET-JCA-005 o PRV-001 tendrán 0-5 casos y «≥ 95 %» no significa nada (con 5 casos, un solo FP da 83 %).
  - No se dice quién etiqueta. Si etiqueta quien implementa las reglas, la medición es circular. Tampoco se dice si el corpus es distinto de los fixtures golden.
  - El recall no distingue entre FN dentro del alcance y FN por limitaciones declaradas (reflexión, constantes en otras clases).
  - «Los umbrales se confirman tras T20/T29» fija el umbral después de medir. Eso permite ajustar el umbral al resultado.
  - T29 verifica solo «informe `target/quality`». No hay prueba que falle (design §11 dice «falla si baja de umbral»).
  - NFR-006 dice «por regla de MVP 1», pero hay 16 reglas incluidas MVN y CFG, sin criterio de aplicación.
- Propuesta: añadir a NFR-006 y T29 estas definiciones.
  - Unidad: tupla (`ruleId`, ruta, `startLine`, `element`).
  - TP: tupla etiquetada presente en la salida con todos los atributos obligatorios de la regla (`algorithm`, `mode`, `padding`, `state`, `classification`) iguales a la etiqueta.
  - Atributo incorrecto con sitio correcto: cuenta como FP y como FN en la métrica principal. Además se informa una «exactitud de atributos» aparte.
  - FN solo si la etiqueta está dentro del alcance declarado. Los casos fuera de alcance se etiquetan `OUT_OF_SCOPE` y se informan sin entrar en el recall.
  - Corpus: mínimo 20 casos positivos etiquetados por regla. Las reglas con menos casos se informan como «sin soporte estadístico» y no como aprobadas. Se usa el límite inferior de Wilson al 95 % para decidir el umbral, o se justifica no hacerlo.
  - Etiquetado: lo hace una persona distinta de quien implementa la regla, con guía de etiquetado versionada y antes de ejecutar la herramienta. Un 20 % se etiqueta por dos personas y se informa el acuerdo.
  - El corpus no comparte ficheros con los fixtures golden.
  - Umbral inicial fijado en el requisito. Se registra la línea base de T29 en un fichero versionado y a partir de entonces el build falla si cualquier regla baja de ella (test, no solo informe).

### QA-04 — Golden tests: formato de `expected.json`, estabilidad y riesgo de «aprobar el golden»

- Severidad: Alta
- Ubicación: design.md §11 («Reglas (golden)»); tasks.md T12-T19, T26, T28.
- Descripción: design §11 menciona `expected.json` sin definir su estructura, qué campos compara, cómo se compara ni cómo se actualiza. Riesgos concretos:
  - Si `expected.json` se genera con la salida actual de la herramienta, el golden valida lo que la herramienta ya hace, no lo que debería hacer.
  - `FindingId` incluye `ruleVersion`. Subir la versión de una regla invalida todos los ids de sus goldens. Esto empuja a regenerarlos en bloque.
  - Si el comparador admite subconjuntos o ignora campos, un hallazgo extra o un atributo incorrecto pasan.
  - Si los fixtures `negative/` tienen un `expected.json` generado, puede acabar con hallazgos aprobados por error.
  - `explanation` es texto libre: cada cambio de redacción rompe goldens y fomenta la regeneración automática.
- Propuesta: añadir a design §11 un subapartado «Formato y gobierno de goldens».
  - Esquema de `expected.json`: lista ordenada de `{ruleId, file, startLine, endLine, element, category, attributes[], confidence, classification}`, más un campo `why` redactado a mano por caso. Sin `id` ni `explanation` (estos se verifican en tests propios, por ejemplo el id con una prueba de estabilidad aparte).
  - Comparación por igualdad exacta de la lista, sin subconjuntos. Para `negative/`, el `expected.json` debe ser `[]` y una prueba falla si falta.
  - Actualización solo con propiedad `-Dgolden.update=true`, que escribe en el árbol de trabajo. CI falla si esa propiedad está activa. Cualquier cambio en un `expected.json` debe ir en un commit propio con justificación en la PR.
  - `expected.json` se escribe a mano antes de la regla (primero el fixture). T14, como corte vertical de referencia, fija el procedimiento.

### QA-05 — NFR-008: no se puede probar con `SecurityManager` en Java 21+

- Severidad: Alta
- Ubicación: requirements.md NFR-008 (columna Verif.: «`SecurityManager`-like guard / sandbox de red en CI»); tasks.md T30.
- Descripción: el `SecurityManager` está en desuso para eliminación desde Java 17 y desactivado de forma permanente desde Java 24 (JEP 486). El proyecto compila con `release=21` y el JDK por defecto de la máquina es 25. «Guard parecido a SecurityManager» no es un método de verificación. «Sandbox de red en CI» tampoco identifica herramienta ni entorno. T30 solo dice «NFR-008 (sin procesos ni red)».
- Propuesta: sustituir el método por tres comprobaciones concretas en T30.
  1. Estática (ArchUnit en `adapter-*` y `application`): prohibir `java.lang.ProcessBuilder`, `Runtime.exec`, `java.net.Socket`, `java.net.http.*`, `java.net.URL.openConnection`, `javax.script`, `URLClassLoader` y reflexión de carga sobre clases del proyecto (excepto la lista blanca de `app` y `api`).
  2. Dinámica de procesos: durante el análisis de un fixture con `pom.xml` hostil, comprobar que `ProcessHandle.current().children()` está vacío en todo momento (muestreo desde un hilo).
  3. Dinámica de red: servidor local que escucha en un puerto aleatorio. Fixtures cuyo `pom.xml` tiene `<parent>` remoto, DTD con `SYSTEM "http://127.0.0.1:<puerto>/..."` y `xsi:schemaLocation` a ese puerto. Se afirma que el servidor recibió 0 conexiones. Opcionalmente, ejecutar la suite en contenedor con `--network none` como prueba adicional.

### QA-06 — NFR-009: la prueba de canarios en logs no define qué se captura

- Severidad: Media
- Ubicación: requirements.md NFR-009; design.md §9.3 punto 5; tasks.md T9, T30.
- Descripción: «ningún canario puede aparecer en logs» no es medible si no se fija el nivel de log, los appenders capturados ni las rutas por las que puede entrar un canario. Fuentes de fuga que hoy no tienen prueba: mensajes de excepción del parser (JavaParser incluye el token), `PARSE_ERROR` con causa, trazas de Hikari o Flyway, el cuerpo de peticiones con `DEBUG` activo, nombres de fichero con canario y caracteres de control. La parte «rutas saneadas» no tiene criterio (¿qué caracteres?).
- Propuesta: en T30 definir el procedimiento de la prueba. Ejecutar el análisis completo (API + BD + informes) con el nivel raíz en `TRACE`, capturando todos los appenders (consola y fichero). Canarios distintos por vector: contraseña en `.properties`, secreto en `.yml`, literal no-algoritmo en una llamada, literal de más de 64 caracteres, nombre de fichero con `\n` y `\u001b`, contenido de un keystore referenciado y mensaje de error de un fichero inválido. Afirmar 0 apariciones en BD (volcado SQL), respuestas API, JSON, HTML y logs. Redefinir el saneado en NFR-009: «todo carácter de control Unicode (categoría Cc) y los separadores de línea se sustituyen por `?` antes de loguear».

### QA-07 — NFR-007: el entorno de rendimiento no es reproducible

- Severidad: Media
- Ubicación: requirements.md NFR-007; tasks.md T31; design.md §11 («Rendimiento»).
- Descripción: «2 vCPU y 1 GB de heap» no se traduce a un procedimiento. No se define cómo limitar CPU en CI, si se incluye persistencia e informe en los 120 s, cómo se genera el repo sintético (semilla, proporción de ficheros con llamadas criptográficas, tamaño medio) ni cuántas ejecuciones se promedian. Con tiempos de CI compartidos, una sola medición produce falsos fallos. La columna «Rendimiento» no figura en la leyenda de métodos de verificación (U, I, A, API, S, G). T31 solo exige «medición registrada», sin umbral que falle.
- Propuesta: reescribir NFR-007 con: generador determinista (semilla fija), 5 000 ficheros con ≥ 10 % que contienen llamadas criptográficas, ejecución en `-Xmx1g` con `-XX:ActiveProcessorCount=2` (o contenedor con `--cpus=2`), medición de extremo a extremo (Run `PENDING` a `COMPLETED` más generación de informe JSON), mediana de 3 ejecuciones tras un calentamiento, umbral de 120 s y pico de memoria registrado. Añadir «P (rendimiento)» a la leyenda. T31 debe fallar al superar el umbral, y la ejecución con `@Tag("perf")` debe indicarse en un perfil documentado.

### QA-08 — T34 y la anotación `@Requirement`: diseño insuficiente

- Severidad: Alta
- Ubicación: tasks.md T34 y T1; requirements.md §4.
- Descripción:
  - La anotación `@Requirement` no se define en ninguna tarea. No hay módulo de soporte de tests donde viva, y T1 no lo incluye.
  - La verificación dice «script que cruza IDs de requisitos con etiquetas»: no indica lenguaje, ni dónde se ejecuta (¿build Maven o PowerShell manual?), ni si el fallo rompe el build.
  - Que exista la etiqueta no demuestra que el test se ejecute (puede estar `@Disabled`) ni que pase.
  - Los requisitos con método A, S o de build (NFR-001, 002-004, 010, 014) no siempre tienen un test JUnit donde poner la etiqueta.
  - Una etiqueta en un test que cubre solo una parte del requisito marca el requisito como cubierto. Hace falta que un test pueda llevar varios IDs.
  - La trazabilidad solo se comprueba al final (T34), cuando los huecos ya son caros.
  - La comprobación tarea-requisito (§4 «sin tarea») no está en T34.
- Propuesta: mover a T1 la creación de `@Requirement(String...)` (repetible, retención `RUNTIME`) en un módulo `test-support` y un test de build `TraceabilityTest` que falle si algún ID de requirements.md (FR-xxx, NFR-xxx de MVP 1) no aparece (a) en el campo `Req:` de alguna tarea y (b) en algún test no `@Disabled` con esa etiqueta, con una lista explícita de excepciones justificadas para verificaciones de build (NFR-001, 010, 014) que cite la tarea que las comprueba. T34 pasa a revisar que la lista de excepciones es mínima. Añadir a T34 la comprobación inversa: tareas que citan IDs inexistentes y IDs de MVP 2-4 (HL-xxx) usados en tests de MVP 1.

### QA-09 — Requisitos con términos ambiguos o no medibles

- Severidad: Media
- Ubicación: requirements.md FR-002, FR-020, FR-025, FR-026, FR-027, FR-032, FR-035, FR-045, NFR-010.
- Descripción: términos sin criterio objetivo.
  - FR-002: «400/422» no fija un código. Una prueba no sabe cuál afirmar.
  - FR-020: «según algoritmo conocido» sin referenciar el catálogo `algorithms.yaml`.
  - FR-025: «paquetes criptográficos conocidos» ya enumera ocho, pero no dice si se detectan `import static` ni subpaquetes (`javax.crypto.spec`).
  - FR-026: «sin conflicto» no está definido. ¿Conflicto con una clase del mismo paquete, con otro import del mismo nombre simple, o con una clase declarada en el fichero? «Declaración de tipo visible» tampoco está definida para llamadas estáticas como `Cipher.getInstance`, donde no hay variable.
  - FR-027: «literales sin relación con una llamada reconocida» no se puede comprobar.
  - FR-032: «ejemplos» sin enumerar el catálogo.
  - FR-035: «o equivalente del catálogo». Además, «memoria persistente» es ambiguo (¿heap, disco, BD?).
  - FR-045: «CSP restrictiva» sin cabecera exacta (design §9.1 sí la da, el requisito no).
  - NFR-010: «OWASP Dependency-Check o equivalente» y «severidad alta/crítica» sin umbral CVSS.
- Propuesta: aplicar estos cambios de texto.
  - FR-002: «400» para ruta no existente, no directorio o con `..`, y «403» para fuera de raíces o enlace que sale. Se unifica en un solo código si se prefiere, pero uno.
  - FR-020: «según `algorithms.yaml`».
  - FR-026: definir «conflicto» como «existe otra declaración de ese nombre simple (import, clase del mismo paquete en el proyecto o clase anidada)». Para llamadas estáticas, «tipo visible» significa el nombre del tipo en la expresión. Para variables, la declaración local o campo en el mismo fichero.
  - FR-027: «literales que no son argumento de una invocación reconocida».
  - FR-032: enumerar en el requisito las entradas iniciales del catálogo.
  - FR-035: eliminar «o equivalente del catálogo» y escribir «las claves del catálogo `config-keys.yaml` marcadas sensibles»; sustituir «memoria persistente» por «ningún almacenamiento (BD, fichero, informe, log)».
  - FR-045: copiar la cabecera exacta de design §9.1.
  - NFR-010: fijar «Dependency-Check, fallo con CVSS ≥ 7.0».

### QA-10 — Requisitos compuestos y método de verificación incoherente con la letra

- Severidad: Media
- Ubicación: requirements.md FR-014, FR-015, FR-016, FR-017, FR-021, FR-028, FR-043, FR-044, NFR-005, NFR-013, NFR-014, NFR-015.
- Descripción:
  - Compuestos que deberían partirse para trazar tests concretos. FR-016 mezcla cinco límites. FR-021 enumera 13 APIs en un solo requisito. FR-028 lista 12 campos. FR-043 mezcla formato de id, versión, descripción, limitaciones, fixtures y fallo de build. FR-044 mezcla JSON y HTML. NFR-014 mezcla usuario no root, FS de solo lectura y montaje `:ro`. NFR-015 mezcla loopback, token, excepción de `/actuator/health` y fallo sin token.
  - Método incoherente. FR-014 es «G» pero exige dos ejecuciones completas (integración). FR-015 «U» necesita el parser real (integración). FR-017 «U» incluye hash sobre ficheros reales. FR-043 «U» exige que falle el build (arquitectura/build). NFR-013 «I» ya que «ningún cambio manual» no es verificable por test. NFR-014 «I» pero T33 solo hace un `docker compose up`.
- Propuesta: partir en sub-requisitos con ID propio (por ejemplo FR-016a..e para cada límite; FR-021 como tabla con una fila y un fixture por API; FR-043a formato y versión, FR-043b fixtures y fallo de build). Corregir los métodos: FR-014 «I/G», FR-015 «I», FR-017 «I», FR-043 «U/A», NFR-013 «I (migraciones aplican en BD vacía y `flyway validate` pasa; el usuario de runtime no tiene DDL)». Con estos cambios cada fila de la matriz de T34 tiene un test.

### QA-11 — Incoherencias entre requisitos, diseño y tareas

- Severidad: Media
- Ubicación: requirements.md FR-016, FR-021, FR-023, FR-028, FR-046; design.md §3 (`FindingId`, `Location`), §4, §8; tasks.md T8, T13, T17, T18, T19, T26.
- Descripción:
  - FR-023 resuelve literales y `static final String` con inicializador literal. Design §4 y T13 añaden concatenación de literales, que no está en el requisito, por lo que no tiene criterio de aceptación.
  - `FindingId` usa `startColumn` (design §3), pero `Location` solo tiene `startLine` y `endLine` y FR-028 no incluye columna. La reproducibilidad (FR-014) depende de un dato que no está en el modelo ni en el contrato.
  - Reglas de design §8 sin requisito: `new Random` (JCA-007), `SSLParameters.setProtocols/setEnabledProtocols/setEnabledCipherSuites` (TLS-001) no aparecen en FR-021 ni FR-037.
  - T18 y T19 no citan los ids CS-DET-MVN-001, CFG-001 y CFG-002. FR-043 exige fixtures positivo y negativo para cada regla, y T11 solo se verifica con reglas Java.
  - T8 omite el límite «tiempo por fichero» de FR-016 (aparece solo en T10 de forma implícita) y T26 no cita FR-016, aunque el informe debe reflejar la cobertura incompleta.
  - FR-002 solo se asigna a T7 (adaptador). No hay tarea que pruebe «no persistir nada» ni el 400/422 por API (T20, T23).
- Propuesta: añadir «concatenación de literales» a FR-023 o quitarla de T13. Incluir `startColumn` en `Location` y en FR-028, o quitarla de la fórmula de `FindingId`. Añadir las APIs de TLS-001 y `new Random` a FR-021/FR-037 o retirarlas de design §8. Añadir en T18 y T19 «Regla CS-DET-MVN-001» y «CS-DET-CFG-001/002» con fixtures. Añadir FR-016 a T8 (los cinco límites) y a T26. Añadir FR-002 a T20 y T23 con una prueba de que tras el rechazo la tabla `project` queda vacía.

### QA-12 — Tareas que dependen del entorno sin declararlo

- Severidad: Media
- Ubicación: tasks.md T1, T7, T21, T24, T29, T30, T32, T33; `.github/workflows/automation-ci.yml`.
- Descripción:
  - T21 (Testcontainers) y T33 (`docker compose`) requieren Docker. Si Docker no está disponible, la verificación falla o se omite en silencio.
  - T32 (`dependency-check`) necesita descargar la base NVD, con red y normalmente clave de API. «Build falla ante CVE alta simulada» no dice cómo se simula.
  - T1 asume JDK 25 por defecto y toolchain 21, pero no dice dónde se configura `toolchains.xml`.
  - T7 prueba junctions, `CON` y ADS, que solo existen en Windows. En Linux esos tests no pueden correr.
  - T24 prueba «loopback» con MockMvc, que no abre un socket.
  - T29 depende de que el usuario proponga un proyecto: bloquea la tarea hasta una decisión humana.
- Propuesta: añadir en cada tarea una línea «Entorno:» con el requisito (T21 y T33 «Docker», T32 «red y clave NVD, o caché local con datos fijos», T7 «tests Windows con `@EnabledOnOs(WINDOWS)` y equivalentes POSIX en Linux; ambos deben ejecutarse en CI»). Para T21, que el test falle (no se omita) si Docker no está disponible en CI, y se omita solo con una propiedad explícita en local. Para T32, simular el CVE con un `pom` de prueba que incluya una dependencia vulnerable conocida y fija. Para T24, un test `RANDOM_PORT` que verifique `server.address=127.0.0.1` y rechace una conexión desde otra interfaz. Para T29, fijar el corpus de arranque en T29 y dejar la propuesta del proyecto del usuario como paso previo explícito.

### QA-13 — Orden de dependencias con huecos

- Severidad: Media
- Ubicación: tasks.md «Dependencias entre tareas», T2, T11, T14, T20, T21, T26, T29-T34.
- Descripción:
  - T11 verifica «elimina un fixture y espera fallo» antes de que exista ninguna regla (T14 es la primera). El test no puede ejecutarse con datos reales.
  - La calidad de hallazgos no se mide hasta T29. T14, que es el «corte vertical de referencia», se aprueba sin ninguna medición de precisión o recall. Descubrir en T29 que la base es mala obliga a rehacer T14-T19.
  - T20 usa repositorios con Mockito y T21 los implementa después. Los contratos de repositorio (T21) pueden descubrir incompatibilidades que obliguen a cambiar T20.
  - T29-T34 se agrupan como paralelas, pero T34 depende de todas las demás. T30 (canarios extremo a extremo) necesita T19, T26 y T27 hechas.
  - T2 (ArchUnit) solo depende de T1, pero la prueba que «falla si domain importa Spring» necesita código en `domain` para ser significativa.
- Propuesta: mover a T14 un test mínimo de la regla de fixtures (el fallo de T11 se verifica con la regla JCA-001). Añadir a T14 una medición de precisión/recall sobre un mini corpus de 20 casos como prueba de concepto de T29. Escribir en el bloque de dependencias «T34 depende de T1-T33» y «T30 depende de T19, T26, T27». Indicar que T21 define el contrato de repositorios y que T20 usa un repositorio en memoria que ejecuta el mismo test de contrato.

### QA-14 — Pruebas negativas y de regresión que faltan

- Severidad: Media
- Ubicación: tasks.md T10, T12, T13, T16, T18, T19, T22, T23, T26; requirements.md FR-012, FR-013, FR-022, FR-023, FR-026, FR-031, FR-033, FR-034, FR-036.
- Descripción: las verificaciones citan casos positivos y pocos negativos. No hay prueba prevista para:
  - FR-013: dos `POST` simultáneos al mismo proyecto (carrera). Solo se prueba el caso secuencial.
  - FR-022: asociación en métodos distintos, variable reasignada, dos `getInstance` sobre la misma variable, campo frente a variable local, `init(variable)` no literal.
  - FR-023: `static final` con inicializador no literal, constante no `static`, constante en otra clase, ternario, `final` local.
  - FR-026: nombre simple con import comodín y clase del mismo paquete con el mismo nombre.
  - FR-031: ciclo de propiedades (`${a}` → `${b}` → `${a}`), `${env.X}`, `${project.version}`, perfiles.
  - FR-033 y design §9.1: YAML hostil (alias recursivos, tags arbitrarios). T19 no lo cita.
  - FR-034: claves cuyo nombre contiene `password` pero están en la lista blanca de valores no sensibles; claves con mayúsculas o relajadas de Spring (`server.ssl.KEY_STORE`).
  - FR-036: ruta de keystore con `..` o absoluta.
  - NFR-012: excepción no controlada (error 500) sin traza ni rutas internas.
  - Java 8, 11, 17 y 21 (design §11 «Versiones Java»): ninguna tarea los asigna.
  - Reglas sin hallazgos por ficheros vacíos, solo con BOM, con codificación no UTF-8, con CRLF.
- Propuesta: añadir a las verificaciones de las tareas indicadas los casos anteriores. Ejemplos: T22 «test con dos hilos que lanzan `POST` simultáneos; exactamente uno recibe 202 y el otro 409». T16 «golden con los cinco casos negativos de asociación». T13 «golden con constantes no resolubles». T19 «fixture YAML con alias recursivo termina en tiempo acotado y genera advertencia». T10 «fixtures de Java 8, 11, 17 y 21 y ficheros con BOM y CRLF». T23 «endpoint que lanza `RuntimeException` devuelve `problem+json` sin traza».

### QA-15 — Reproducibilidad (FR-014 / T28) insuficiente

- Severidad: Media
- Ubicación: requirements.md FR-014; tasks.md T4, T28; design.md §3 y §10.
- Descripción: T28 compara dos ejecuciones iguales en la misma máquina. No detecta las fuentes habituales de no determinismo: orden de `Files.walk`, hilos, `HashMap`, locale (`toLowerCase()` con `tr_TR`), zona horaria, codificación por defecto, separadores de ruta de Windows, saltos de línea CRLF y la ruta absoluta del proyecto (si se cuela en un extracto o en `sourceHash`). FR-014 dice «sin cambios» sin definir si se mueve el proyecto.
- Propuesta: ampliar T28 con casos: (a) copiar el proyecto a otra ruta absoluta y comparar hash; (b) ordenar los ficheros en orden inverso en el `ProjectSource` de test; (c) ejecutar con `-Duser.language=tr -Duser.country=TR`, `-Duser.timezone` distinta y `-Dfile.encoding` distinta; (d) pasar el proyecto de CRLF a LF y afirmar que el `sourceHash` cambia (porque cambia el contenido) pero que los ids de los hallazgos no cambian si las posiciones no cambian. Añadir en FR-014 «independiente de la ruta absoluta del proyecto, del orden de enumeración, del locale y de la zona horaria».

### QA-16 — Verificaciones de NFR-015 y FR-002 débiles en el nivel API

- Severidad: Baja
- Ubicación: requirements.md NFR-015, FR-002; design.md §9.1; tasks.md T24, T7.
- Descripción:
  - NFR-015 no menciona el token de ≥ 32 bytes ni la comparación en tiempo constante, que sí están en design §9.1 y ADR-0009. T24 prueba 401/200 y fallo de arranque, pero no que 31 bytes sea rechazado, ni que el token no aparezca en logs, ni la comparación en tiempo constante (se puede comprobar al menos que se use `MessageDigest.isEqual`).
  - Faltan pruebas de rutas distintas de `/actuator/health`: que `/actuator/env`, `/actuator/beans` o `/v3/api-docs` también exigen token o no están expuestos.
- Propuesta: añadir a NFR-015 «token de al menos 32 bytes; si es más corto, la aplicación no arranca». En T24 añadir tests: token de 31 bytes falla el arranque, `/actuator/*` salvo `health` devuelve 401 o 404, `/v3/api-docs` sin token devuelve 401, y una prueba estática (ArchUnit o grep en test) de que la comparación del token usa `MessageDigest.isEqual`.

### QA-17 — FR-045 y FR-047: verificaciones demasiado estrechas

- Severidad: Baja
- Ubicación: requirements.md FR-045, FR-047; tasks.md T26, T27.
- Descripción: T27 usa un único fixture con `<script>` en el nombre de fichero. No cubre otros contextos de escape (atributo con comillas, `</style>`, `javascript:` en un href, caracteres bidi), ni «no cargar recursos externos». T26 comprueba «ausencia de campos de riesgo» sin definir cómo. Un test que busca la cadena «risk» no detecta `severity` o `score`. Tampoco hay prueba de que las explicaciones de las reglas no contengan juicios («inseguro», «débil», «obsoleto»), aunque FR-020 prohíbe calificar `NOT_SPECIFIED` como inseguro.
- Propuesta: T27 con un conjunto de payloads (`<script>`, `"><img onerror=...>`, `</style><script>`, `javascript:`, texto bidi) en nombre de fichero, extracto, clave de configuración y ruta, y comprobar que el HTML no contiene `<script`, atributos `on*=`, URLs `http(s)://` en `src`, `href` ni `url()`. T26 con esquema JSON `additionalProperties: false` y lista de denegación de nombres de campo (`risk`, `severity`, `score`, `rating`). Añadir un test sobre `rules.yaml`/explicaciones que falle si aparecen términos de una lista de juicios.

### QA-18 — NFR-010: verificación no determinista y simulación no definida

- Severidad: Baja
- Ubicación: requirements.md NFR-010; tasks.md T1, T32.
- Descripción: «versión fijada» no se comprueba (T1 solo habla de `maven-enforcer` sin SNAPSHOT y convergencia, no de rangos de versión ni de plugins). El resultado de `dependency-check` cambia con el tiempo cuando se actualiza la base NVD, así que un build verde hoy puede fallar mañana sin cambios de código. La prueba «CVE alta simulada» no indica cómo.
- Propuesta: en T1 añadir las reglas de enforcer `requirePluginVersions` y `bannedRanges` (sin rangos `[ , )` ni `LATEST`/`RELEASE`). En T32 separar dos comprobaciones: (a) prueba de la configuración con un artefacto vulnerable fijo, que debe fallar, y (b) escaneo del proyecto real, que corre en un job programado y no en el `verify` local. Indicar en NFR-010 cómo se gestiona un falso positivo (fichero de supresiones versionado con justificación y caducidad).

## Aspectos correctos

- La separación Finding/Assessment y los campos `Confidence` y `Classification` ortogonales (ADR-0003) permiten pruebas de atributos sin mezclar juicio.
- Las reglas FR-043 y ADR-0008 (fixture positivo y negativo por regla, build que falla) son un buen mecanismo, una vez corregidas las incoherencias de QA-11 y QA-13.
- El diseño ya prevé canarios (design §9.3 punto 5), fixtures maliciosos generados en test y la separación de `run` volátil y `content` determinista (ADR-0010).
- T14 como corte vertical con revisión previa a continuar es una buena puerta de calidad.
