# T0 — Revisión crítica: criptografía aplicada y seguridad

Rol: especialista en criptografía aplicada y seguridad (revisor independiente, tarea T0).

Documentos revisados: `.kiro/specs/cryptoscope/requirements.md`, `design.md`, `tasks.md` y `docs/adr/0001` a `0011`.

Alcance: semántica JCA/JSSE de las reglas de detección, clasificación de algoritmos, modelo de amenazas (§9), política de redacción (§9.3, FR-034/035/036) y despliegue. Donde no estoy seguro de un detalle de la JCA o del JDK lo indico como «verificar»; las propuestas se refieren al texto de los documentos, no a código.

---

### SEC-01 — La gramática de `Cipher.getInstance` no cubre las transformaciones reales
- Severidad: Alta
- Ubicación: requirements.md FR-020, FR-023; design.md §6 (ejemplo `mode: NOT_SPECIFIED`), §8 CS-DET-JCA-001.
- Descripción: FR-020 asume `alg/mode/padding` y solo trata el caso de un único componente (`"AES"`). La JCA acepta `alg` o `alg/mode/padding`; las formas de dos componentes no son válidas (verificar en el JDK de referencia). Casos que el texto no define:
  - `RSA/ECB/OAEPWithSHA-256AndMGF1Padding`: el padding contiene hash y MGF. `ECB` en RSA es un marcador nominal, no un modo de bloque.
  - `PBEWithHmacSHA256AndAES_128` y similares: un solo componente que mezcla KDF, HMAC y cifrado.
  - `ChaCha20-Poly1305`, `AES/GCM/NoPadding`: AEAD, donde «mode» y «padding» no significan lo mismo. Con `ChaCha20-Poly1305` no hay modo y `NOT_SPECIFIED` induce a error.
  - `AESWrap`, `AESWrapPad`, `DESedeWrap`, `RSA/ECB/...` usados con `Cipher.WRAP_MODE`: es cifrado de claves, no de datos.
  - Modos con tamaño de feedback (`AES/CFB8/NoPadding`, `AES/OFB32/...`).
  - Nombres insensibles a mayúsculas (`aes/gcm/nopadding`) y con espacios.
  - Las categorías `SYMMETRIC_ENCRYPTION`/`ASYMMETRIC_ENCRYPTION` no se derivan del texto de la transformación sin una tabla.
- Propuesta: sustituir el párrafo de FR-020 por:
  1. La transformación se divide por `/` en 1 o 3 componentes. Con otro número de componentes, `algorithm=<literal>`, `mode` y `padding` quedan `UNRESOLVED` y se emite advertencia, sin Finding de uso.
  2. `mode` y `padding` se registran como literales en mayúsculas, sin interpretarlos. Se añade el estado `NOT_APPLICABLE` (algoritmos AEAD o sin modo según el catálogo, p. ej. `ChaCha20-Poly1305`) distinto de `NOT_SPECIFIED` (omitido por el desarrollador).
  3. `algorithms.yaml` declara por entrada: nombre normalizado, familia, categoría y `kind` (`CIPHER`, `WRAP`, `PBE`, `AEAD`). `PBEWith*` se descompone en atributos `kdfOrMac` y `cipher`. Una transformación con `AESWrap` o `RSA` usada con `WRAP_MODE` conserva la categoría de cifrado y añade el atributo `purpose` si la constante `Cipher.WRAP_MODE` se ve en `init` de la misma variable (si no, se omite).
  4. Cualquier algoritmo ausente del catálogo da `UNCLASSIFIED_CIPHER` con el literal conservado solo si supera la validación de SEC-08.
  5. Fixtures obligatorios en T14: los nueve ejemplos anteriores, más mayúsculas/minúsculas mezcladas.

### SEC-02 — Normalización de alias y mapeo de categorías sin especificar
- Severidad: Media
- Ubicación: design.md §3 (categorías), §8 (JCA-004, JCA-006, `algorithms.yaml`); requirements.md FR-021; tasks.md T15.
- Descripción:
  - No existe requisito de normalización. Los nombres JCA no distinguen mayúsculas (`sha-256`, `SHA256`, `SHA-256`) y existen alias y OID (`1.2.840.113549.1.1.5`, `OID.2.16.840.1.101.3.4.2.1`). No sé con certeza qué alias concretos acepta cada proveedor: el catálogo debe basarse en la documentación de nombres estándar y en los alias de los proveedores del JDK, no en memoria. Sin normalización, el inventario (FR-040) cuenta `SHA1`, `SHA-1` y `sha-1` como algoritmos distintos y `FindingId` varía por escritura.
  - Las firmas compuestas (`SHA256withRSA`, `SHA256withECDSA`, `RSASSA-PSS`, `Ed25519`, `EdDSA`) mezclan hash y algoritmo de clave. FR-021 solo pide `algorithm`.
  - JCA-006 (§8) agrupa `Mac` con `SecretKeyFactory` y `KeyFactory` como «KDF/Factory», pero existe la categoría `MAC`. `SecretKeyFactory` sirve tanto para derivar (`PBKDF2WithHmacSHA256`, `PBEWith...`) como para convertir especificaciones de clave (`AES`, `DESede`): la categoría debe depender del algoritmo, no de la clase.
  - `KeyGenerator` (claves simétricas, incluidas claves HMAC como `HmacSHA256`) y `KeyPairGenerator` (RSA/EC/DH/XDH) comparten JCA-004 sin distinguir `KEY_GENERATION` simétrica de asimétrica.
  - `KeyAgreement` (`ECDH`, `DH`, `X25519`) y `KeyFactory` (`RSA`, `EC`) no tienen `kind`.
- Propuesta:
  1. Añadir FR-029: «CUANDO se resuelve un algoritmo, EL SISTEMA DEBERÁ registrar `algorithm` (literal tal cual, tras validación de SEC-08) y `algorithmNormalized` (nombre canónico del catálogo, comparación sin distinguir mayúsculas, con alias y OID), más `family` y, en firmas, `digest` y `keyAlgorithm` separados». Si el literal no está en el catálogo, `algorithmNormalized=UNRESOLVED_CATALOG`.
  2. En §8: JCA-006 se divide en JCA-006a (`Mac` → `MAC`) y JCA-006b (`SecretKeyFactory`/`KeyFactory` → `KEY_DERIVATION` o `KEY_FACTORY` según `algorithms.yaml`).
  3. Añadir a `algorithms.yaml` la columna `category` por clase JCA (`Cipher`, `Mac`, `SecretKeyFactory`, etc.) y un test que falle si un nombre del catálogo carece de categoría.
  4. `FindingId` debe usar `algorithmNormalized` y el literal; si no, dos escrituras del mismo algoritmo generan IDs distintos. Decidirlo y documentarlo.

### SEC-03 — Tamaños de clave y curvas: `KEY_SIZE_INIT` ignora `AlgorithmParameterSpec` y otras sobrecargas
- Severidad: Alta
- Ubicación: requirements.md FR-022; design.md §4 (asociación intraprocedural), §8 JCA-008; tasks.md T16.
- Descripción: FR-022 solo contempla `KeyPairGenerator.initialize(int)` y `KeyGenerator.init(int)`. Es la información más relevante para el inventario cripto (tamaño RSA, curva EC, tamaño de tag GCM, iteraciones PBKDF2) y queda fuera:
  - `initialize(int, SecureRandom)`, `init(int, SecureRandom)`, `initialize(AlgorithmParameterSpec[, SecureRandom])`, `init(AlgorithmParameterSpec)`.
  - Especificaciones: `RSAKeyGenParameterSpec(keysize, exponent)`, `ECGenParameterSpec("secp256r1")` (nombres tipo `secp256r1`, `NIST P-256`, `prime256v1`, OID: la normalización debe cubrirlos), `DHParameterSpec`, `GCMParameterSpec(tLen, iv)` y `IvParameterSpec` (el IV es dato sensible de contexto: solo se debe conservar `tLen`, nunca el IV), `PBEKeySpec(password, salt, iterations, keyLength)` y `PBEParameterSpec`.
  - La asociación «mismo método» no cubre el patrón frecuente de campo inicializado en el constructor y usado en otro método (el texto dice «variable local o campo» pero limita al mismo método). Tampoco indica qué ocurre con la reasignación de la variable ni con dos `getInstance` sobre la misma variable.
  - El argumento de tamaño puede ser una constante `static final int`; FR-023 solo resuelve `String`.
  - `KeyPairGenerator.getInstance("EC")` seguido de `ECGenParameterSpec` es la única fuente de la curva.
- Propuesta:
  1. Ampliar FR-022 a la lista de sobrecargas anterior y a los constructores de spec indicados. Para `PBEKeySpec`, `GCMParameterSpec` e `IvParameterSpec` solo se extraen atributos numéricos (`iterations`, `keyLength`, `tagLength`); los argumentos `password`, `salt` e `iv` no se leen ni se emiten en el extracto (SEC-08).
  2. Nuevo atributo `curve` (normalizado) y `exponent` en `RSAKeyGenParameterSpec`.
  3. FR-023 se extiende a `static final int` del mismo fichero.
  4. Definir la asociación: misma variable (local o campo) dentro de la misma clase, sin reasignación intermedia; si hay varios candidatos, emitir `KEY_SIZE_INIT` independiente con `LOW`. Documentar como limitación el patrón multi-método.
  5. Fixtures: `kpg.initialize(2048)`, `initialize(new RSAKeyGenParameterSpec(3072, F4))`, `initialize(new ECGenParameterSpec("secp256r1"))`, `GCMParameterSpec(128, iv)`, tamaño por constante, campo inicializado en otro método.

### SEC-04 — Sobrecargas de `getInstance`, proveedor, `SecureRandom` y `Random`
- Severidad: Media
- Ubicación: requirements.md FR-020, FR-021, FR-024; design.md §8 JCA-007, PRV-001.
- Descripción:
  - «El proveedor si se indica» no define formas. Las sobrecargas `getInstance(alg, String provider)` y `getInstance(alg, Provider)` pasan el proveedor como literal (`"BC"`), constante (`BouncyCastleProvider.PROVIDER_NAME`), `Security.getProvider("BC")` o `new BouncyCastleProvider()`. Sin reglas de resolución, el atributo será casi siempre `UNRESOLVED`.
  - `SecureRandom.getInstance(alg, SecureRandomParameters)` (Java 9+, verificar nombres exactos) y `SecureRandom.getInstance(alg, params, provider)` tienen el algoritmo en la primera posición, pero distinto número de argumentos. `SecureRandom()` sin argumentos no tiene algoritmo: el atributo debe ser `NOT_SPECIFIED` (el valor depende del proveedor y la plataforma). `getInstanceStrong()` toma el algoritmo de `securerandom.strongAlgorithms`, no del código.
  - `new SecureRandom(byte[] seed)` y `setSeed(...)`: el argumento es una semilla potencialmente fija. No debe aparecer en el extracto (SEC-08).
  - FR-021 incluye `SecureRandom` pero no `java.util.Random`; el diseño (§8 JCA-007) sí incluye `new Random` como «PRNG no criptográfico». Es incoherente y genera ruido (`Random` aparece en código sin relación con criptografía) con clasificación `PRESENCE` pero categoría `RANDOM`. «No criptográfico» es una afirmación técnica correcta, pero debe ser un atributo del catálogo, no de la regla. `ThreadLocalRandom`, `Math.random()` y `SplittableRandom` no se mencionan.
  - `Security.insertProviderAt(provider, position)` y `Security.addProvider` pueden tener el proveedor como expresión no literal; `Security.getProvider(...)` es un uso, no una instalación.
- Propuesta:
  1. FR-020/021: añadir «El proveedor se resuelve si es literal de `String`, constante local o `new <ClaseProveedor>()`; en otro caso `provider=UNRESOLVED`. Se contemplan las sobrecargas con `String` y con `Provider`».
  2. FR-021: incluir `new java.util.Random(...)` (y `Math.random`, `ThreadLocalRandom`, opcional) con clasificación `PRESENCE`, categoría `RANDOM`, atributo `cryptographicallyStrong` tomado del catálogo (`false`/`true`) y confianza que respete FR-026. Decidir en el documento si estos hallazgos son opt-in para no inundar el inventario.
  3. `SecureRandom()` sin algoritmo: `algorithm=NOT_SPECIFIED`.
  4. FR-024: registrar `position` de `insertProviderAt` si es literal entero.

### SEC-05 — JSSE: «TLS», «Default», `SSLParameters` y objetos por defecto
- Severidad: Media
- Ubicación: requirements.md FR-021 (`SSLContext.getInstance`); design.md §8 TLS-001, TLS-002.
- Descripción:
  - `SSLContext.getInstance("TLS")` no fija versión: los protocolos habilitados dependen del JDK y de `jdk.tls.client.protocols`/`jdk.tls.server.protocols` y de `java.security`. Registrar `protocol=TLS` como si fuera una versión engaña al lector. `"Default"` (y `SSLContext.getDefault()`, `SSLContext.setDefault`) delega en el contexto por defecto; `SSLContext.getDefault()` y `SSLSocketFactory.getDefault()` no tienen argumento y FR-021 no los cubre.
  - `SSLParameters.setProtocols`, `setCipherSuites`, `SSLSocket/SSLEngine.setEnabledProtocols/setEnabledCipherSuites`, `setEndpointIdentificationAlgorithm`, `setNamedGroups`/`setSignatureSchemes` (Java 20+, verificar) aparecen en §8 solo parcialmente; FR-021 no los menciona, por lo que no tienen requisito ni clasificación. Sus argumentos son `String[]` o `new String[]{...}`: hace falta regla para extraer listas de literales.
  - Implementaciones propias de `X509TrustManager`, `HostnameVerifier`, `HttpsURLConnection.setDefaultHostnameVerifier` y `TrustManager[]` vacíos son hechos relevantes para TLS. No se pide emitir juicio: solo presencia y ubicación. No están en ningún requisito.
  - `KeyStore.getInstance` con tipos (`JKS`, `PKCS12`, `JCEKS`, `BKS`, `PKCS11`, `Windows-MY`, `DKS`): el catálogo debe normalizar el tipo. `KeyStore.getDefaultType()` no tiene literal. `KeyStore.getInstance(File, char[])` (Java 9+, verificar) pasa un fichero y una contraseña: el literal de contraseña debe redactarse y la ruta tratarse como en FR-036.
  - `TrustManagerFactory.getInstance("PKIX"|"SunX509")` y `getDefaultAlgorithm()`: igual.
- Propuesta:
  1. Añadir en FR-021 y TLS-001/002: `SSLContext.getInstance` (con atributo `protocolIsVersion=false` si el valor es `TLS`/`SSL`/`Default`), `SSLContext.getDefault`, `SSLSocketFactory.getDefault`, `SSLParameters.setProtocols/setCipherSuites`, `setEnabledProtocols/CipherSuites`, `setEndpointIdentificationAlgorithm`.
  2. Añadir FR-038: detección de presencia de `X509TrustManager`/`HostnameVerifier` propios y de `HttpsURLConnection.setDefault*`, categoría `TLS_CONFIG`, sin calificar.
  3. Extender `algorithms.yaml` con tipos de `KeyStore` y protocolos con columna `isVersion`.
  4. Fixtures: `"TLS"`, `"TLSv1.2"`, `"Default"`, `setProtocols(new String[]{"TLSv1.3"})`, lista no literal.

### SEC-06 — Propiedades de seguridad: alcance y emparejamiento de la lista blanca
- Severidad: Media
- Ubicación: requirements.md FR-034, FR-037; design.md §8 TLS-003, CFG-001; docs de catálogos `config-keys.yaml`.
- Descripción:
  - FR-037 / TLS-003 solo detectan `System.setProperty`. Quedan fuera `Security.setProperty("jdk.tls.disabledAlgorithms", ...)` y otras propiedades de `java.security` (`securerandom.source`, `keystore.type`, `ssl.KeyManagerFactory.algorithm`, `crypto.policy`), `Properties.setProperty` sobre `System.getProperties()` y claves construidas con constantes. Las propiedades `jdk.tls.*` no son todas del mismo tipo: `jdk.tls.disabledAlgorithms` y `jdk.certpath.disabledAlgorithms` son propiedades de seguridad (se fijan con `Security.setProperty`, no con `System.setProperty`; verificar).
  - `System.setProperty("javax.net.ssl.keyStorePassword", "…")` y `trustStorePassword` contienen secretos. FR-037 no dice qué se registra del valor ni aplica FR-035 al código.
  - El fichero `java.security` (y `*.security` referenciado por `-Djava.security.properties`) no tiene extensión `.properties` y por tanto no entra en FR-034, aunque `security.provider.*` está en la lista.
  - Los `-D...` en `pom.xml` (`argLine` de surefire/failsafe, `jvmArguments`), `.mvn/jvm.config`, `Dockerfile`, scripts `.sh`/`.bat` no se analizan; es una limitación que debe declararse en FR-046.
  - FR-034 mezcla patrones con comodín (`server.ssl.*`, `javax.net.ssl.*`) con una lista de claves «de valor no sensible» expresada como nombres sueltos (`enabled`, `algorithm`, `protocol`). No dice si esos nombres se comparan contra la clave completa o contra el último segmento. Con último segmento, `app.secret.algorithm` o `spring.ssl.bundle.*.key.alias` se tratarían como no sensibles sin decisión explícita.
- Propuesta:
  1. FR-037: ampliar a `Security.setProperty` y `System.setProperty`, resolviendo la clave con FR-023; la clave se registra siempre; el valor solo si la clave está en la lista de valores no sensibles de `config-keys.yaml` (comparación por clave completa normalizada, no por sufijo).
  2. FR-034: incluir ficheros `java.security`, `*.security` y `*.properties`; cada entrada de `config-keys.yaml` define `pattern` (clave completa) y `valuePolicy` (`RECORD` o `REDACT`).
  3. FR-046: añadir como limitación «no se analizan argumentos de JVM en pom, scripts ni Dockerfile».

### SEC-07 — Política de redacción: lista blanca y lista negra contradictorias y sin reglas de normalización
- Severidad: Alta
- Ubicación: requirements.md FR-034 y FR-035; design.md §9.3 puntos 1 y 5, `config-keys.yaml`.
- Descripción: hay dos mecanismos incompatibles.
  - FR-035 es una lista negra por subcadena (`password`, `secret`, `token`, `private-key`, `key-password` «o equivalente del catálogo»).
  - §9.3.1 y FR-034 son una lista blanca (solo se persisten valores de claves en la lista de no sensibles).
  - `config-keys.yaml` define «clave → sensible sí/no» (§8), lo que sugiere un tercer modelo con valor por defecto implícito.
  - No se dice qué ocurre con una clave desconocida: la frase «registrar la clave» de FR-034 se limita a la lista blanca, por lo que `jwt.secret` o `spring.datasource.password` no se registran ni se redactan (tampoco se detecta que existe). Si se quiere detectar secretos incrustados, eso es un requisito nuevo; si no, debe decirse que no se registran.
  - Spring Boot usa «relaxed binding»: `server.ssl.key-store-password`, `server.ssl.keyStorePassword`, `SERVER_SSL_KEYSTOREPASSWORD`, `server.ssl.key_store_password`, `server.ssl.key-store-password[0]`. Una coincidencia por subcadena en minúsculas con guion falla con `keyStorePassword`; `passwd`, `pwd`, `pass`, `passphrase`, `credential`, `apikey`, `api-key`, `secret-key` y `store-pass` no están en FR-035.
  - YAML anidado: la clave real es la ruta aplanada (`server` → `ssl` → `key-store-password`); el texto no dice que se aplane antes de comparar.
- Propuesta: reescribir FR-034/035/§9.3.1 como un único contrato:
  1. Las claves se normalizan: aplanado de YAML, minúsculas, eliminación de `-`, `_`, `.` y índices `[n]` para la comparación.
  2. Regla por defecto (default-deny): el valor de toda clave se redacta salvo que su patrón esté en `config-keys.yaml` con `valuePolicy=RECORD`.
  3. Denegación explícita que prevalece sobre la lista blanca: si la clave normalizada contiene `password`, `passwd`, `pwd`, `pass`, `passphrase`, `secret`, `token`, `privatekey`, `credential`, `apikey` o `keypass`, se redacta aunque coincida con la lista blanca (p. ej. `server.ssl.key-store-password` bajo el patrón `server.ssl.*`).
  4. Las claves fuera de la lista blanca y de la denegación no se registran (decisión explícita), salvo que se añada un requisito de «existencia de secreto incrustado» con valor `<redacted>` y sin el valor.
  5. Test T19 con una tabla de claves en las cuatro escrituras anteriores y con YAML anidado.

### SEC-08 — Fuga por literales en posiciones permitidas, claves `byte[]`/hex y argumentos secretos
- Severidad: Alta
- Ubicación: design.md §9.3 puntos 2 y 3, §3 (`Evidence.excerpt`, `Attribute.value`); requirements.md FR-023, FR-028.
- Descripción:
  - §9.3.2 conserva literales en posición de algoritmo/tipo/proveedor/protocolo. Un proyecto hostil o descuidado puede colocar cualquier cadena en esa posición (`Cipher.getInstance("<secreto>")`, `KeyStore.getInstance("<password>")`). El valor llega a `Attribute.value`, al extracto, a la BD y al HTML. La barrera «patrones de secreto» (§9.3.3) no está definida (qué es «base64 largo»; una clave AES en hexadecimal tiene 32 o 64 caracteres y no coincide con `-----BEGIN`; el umbral de 64 caracteres deja pasar claves de 32 y de 64 hex).
  - Valores que no son literales de cadena: `byte[] key = {0x00, 0x01, ...}`, `new byte[]{...}`, `"...".getBytes()`, `Base64.getDecoder().decode("...")`, `new SecretKeySpec(bytes, "AES")`, `new PBEKeySpec("pass".toCharArray(), salt, n, len)`, `new SecureRandom(seed)`, `KeyStore.load(in, "changeit".toCharArray())`, `System.setProperty("javax.net.ssl.keyStorePassword", "x")`. §9.3.2 dice «literales de cadena», pero el secreto puede ser un array de enteros o una constante resuelta por FR-023. El extracto «reconstruido desde el AST» no dice qué ocurre con `ArrayInitializerExpr`, text blocks (`"""`), `char[]` ni identificadores.
  - FR-023 resuelve constantes `static final String` y las pone en `Attribute.value` con estado `RESOLVED`: si esa constante es en realidad una contraseña pasada a una posición permitida, se persiste.
- Propuesta:
  1. En §9.3.2, sustituir por una lista blanca por regla: cada regla declara qué posiciones de argumentos se conservan (p. ej. JCA-001: arg 0 y arg 1 si es proveedor) y el resto se emite como `<redacted>` sin leer su valor. Cualquier expresión que no sea literal de cadena/entero en posición permitida (arrays, `getBytes`, `toCharArray`, llamadas) se sustituye por `<expr>`.
  2. Validar todo valor de atributo `algorithm/type/provider/protocol` con un patrón estricto (`^[A-Za-z0-9._+\-/]{1,64}$`) y, si no está en `algorithms.yaml`, conservarlo solo si además no contiene más de 24 caracteres consecutivos hex o base64; en otro caso `<redacted>` con `state=UNRESOLVED`. Documentar los umbrales; no usar «base64 largo» sin cifra.
  3. Los argumentos `password`, `salt`, `iv`, `seed`, `key` de `PBEKeySpec`, `SecretKeySpec`, `IvParameterSpec`, `SecureRandom(byte[])`, `KeyStore.load` y `setProperty(<clave sensible>, ...)` se declaran explícitamente como no extraíbles en el catálogo (lista de llamadas «sink de secretos»).
  4. T9: añadir canarios en `byte[]`, hex de 32 y 64 caracteres, text blocks, constantes y en posición de algoritmo.

### SEC-09 — Valores YAML multilínea, placeholders `${...}` y defaults embebidos
- Severidad: Media
- Ubicación: requirements.md FR-034, FR-035; design.md §9.3; tasks.md T19.
- Descripción:
  - Un valor multilínea YAML (`|`, `>`, `"…\n…"`) o una clave PEM insertada (`spring.ssl.bundle.pem.*.keystore.private-key: |-\n-----BEGIN ...`) llega como un solo `String` con saltos de línea: el comparador de patrones línea a línea falla y el valor entero acaba en un extracto si la clave no está en la lista de denegación. FR-035 cubre `private-key` pero no `certificate`/`key` embebidos (el certificado no es secreto, pero sí lo es la clave); la protección real es el default-deny de SEC-07.
  - Placeholders: `${SSL_PASS:changeit}`, `${env:TOKEN}`, `#{...}`. El valor por defecto tras `:` puede ser un secreto real. Redactar el valor completo evita la fuga, pero se pierde un hecho útil (secreto externalizado frente a literal), y para claves no sensibles (`protocol: ${TLS_PROTO:TLSv1.2}`) el texto no dice si se resuelve, se conserva o se redacta.
  - Duplicados de clave en YAML o `.properties` (gana la última, o falla el parser según configuración) y múltiples documentos (`---`) con `spring.config.activate.on-profile`: el hallazgo debe llevar el perfil/documento y no asumir valor único.
- Propuesta:
  1. FR-034: añadir atributo `valueKind` con valores `LITERAL`, `PLACEHOLDER`, `EMPTY`, `MULTILINE` (el tipo, nunca el contenido para claves redactadas).
  2. Para claves registrables con `${...}`, registrar `valueKind=PLACEHOLDER` y el nombre de variable si la clave es no sensible; descartar siempre la parte posterior a `:`.
  3. Regla explícita: cualquier valor con salto de línea se redacta salvo que la clave esté en la lista blanca con `allowMultiline=true`.
  4. T19: fixtures YAML con `|`, `>`, comillas con `\n`, PEM, `${X:default-canario}`, claves duplicadas y varios documentos.

### SEC-10 — «No conservar en memoria persistente» no es verificable; los mensajes de excepción filtran contenido
- Severidad: Alta
- Ubicación: requirements.md FR-035, FR-015, NFR-009; design.md §2 (analizadores reciben `SourceFile(bytes/text)`), §9.3; tasks.md T9, T30.
- Descripción:
  - «Memoria persistente» no es un término técnico (¿heap?, ¿BD?, ¿swap?). El valor pasa necesariamente por memoria del analizador (SnakeYAML y `Properties` construyen el árbol completo; el `String` es inmutable y no se puede borrar). La frase no se puede probar: el test de canarios (§9.3.5) comprueba BD, informes, API y logs, no la memoria.
  - Los analizadores reciben el contenido completo de cada fichero (§2). Cualquier valor sensible es accesible a cualquier código de ese módulo, incluido el manejo de errores.
  - Los mensajes de excepción de los parsers incluyen contenido: `MarkedYAMLException` de SnakeYAML añade el contexto (líneas) del documento, `SAXParseException` y los errores de JavaParser (`Problem.getMessage()`) pueden incluir tokens del fuente (verificar versión exacta). FR-015 pide «causa sin contenido del fichero», pero no obliga a descartar `getMessage()`; una implementación natural guardaría `e.getMessage()` en `Warning` y de ahí a BD, API e informe, y a los logs (NFR-009).
- Propuesta:
  1. Reescribir la última cláusula de FR-035: «El valor de una clave sensible NO DEBERÁ salir del componente `ConfigAnalyzer`: el tipo de salida no tiene campo de valor para claves redactadas, y el valor no se pasa a logs, a excepciones ni a ningún otro componente. No se garantiza su borrado del heap».
  2. FR-015: las advertencias de parseo contienen solo `exceptionClass`, `line`, `column` y un código de causa de una enumeración cerrada (`SYNTAX`, `LIMIT`, `ENCODING`). Prohibido persistir o loguear `getMessage()`, `getCause().getMessage()` o el contexto de SnakeYAML/JavaParser. Añadir a T10/T19/T30 un fixture con canario en el origen del error de sintaxis.
  3. NFR-009: añadir que el control de logs se verifica capturando todos los appenders durante la suite de seguridad y buscando canarios.
  4. Registrar en el modelo de amenazas (§9.1) un volcado de heap/core como riesgo residual aceptado, o exigir en Docker `ulimit core=0`.

### SEC-11 — FR-036: referencias a keystore pueden provocar acceso al FS o a la red, y la lista de extensiones es corta
- Severidad: Media
- Ubicación: requirements.md FR-036; design.md §8 CFG-002; tasks.md T19.
- Descripción:
  - «Sin abrir ni leer» no impide `Files.exists`, `toRealPath`, `size` o normalizar la ruta contra el proyecto. En Windows, una ruta como `\\atacante\share\k.p12` (o `file://host/...`) provoca una conexión SMB y puede filtrar credenciales NTLM del usuario que ejecuta CRYPTOSCOPE: eso contradice NFR-008 (sin red) y no lo evita ni el fixture inaccesible de T19 (un fichero local inaccesible no ejercita este caso).
  - La referencia es contenido no confiable que se persiste y se muestra: puede incluir nombres de usuario del host (`C:\Users\x\...`) y secuencias de control.
  - Las extensiones listadas omiten `.keystore`, `.truststore`, `.jceks`, `.bks`, `.key`, `.der`, `.p8`, `.pk8`, `.p7b`. Las referencias de Spring llevan prefijos `classpath:`, `file:`, `${...}`.
  - Un keystore presente en el repositorio pero no referenciado (p. ej. `.jks` commiteado) no es un hallazgo, aunque es dato de inventario relevante; ProjectSource lo omite por extensión sin registrarlo.
- Propuesta:
  1. FR-036: añadir «La referencia se trata exclusivamente como cadena. NO DEBERÁ invocarse ninguna API de sistema de ficheros sobre ella (existencia, normalización contra disco, tamaño, resolución)». El test T19 se amplía con una ruta UNC y una ruta `file://` y comprueba (con un `ProjectSource` espía o un guard de FS) que no hay accesos adicionales.
  2. Registrar `scheme` (`classpath`, `file`, `none`, `placeholder`), extensión y la ruta tal cual (saneada para salida). Detectar por clave (`*key-store`, `*trust-store`, `*keystore.location`) además de por extensión.
  3. Ampliar la lista de extensiones y hacerla parte de `config-keys.yaml`.
  4. Opcional (nuevo FR): registrar como Finding de presencia los ficheros de keystore/clave encontrados por nombre en el árbol, sin abrirlos.

### SEC-12 — Acceso al sistema de ficheros: UNC, TOCTOU, enlaces duros, ficheros especiales y contradicciones entre FR-002 y ADR-0005
- Severidad: Alta
- Ubicación: requirements.md FR-002; design.md §9.1 (path traversal, enlaces, bomba); ADR-0005; tasks.md T7.
- Descripción:
  1. Contradicción: ADR-0005 dice «no se siguen enlaces»; FR-002 y §9.1 dicen «ruta real tras resolver enlaces» y comparar `toRealPath()` con la raíz. Hay que fijar: la ruta raíz del proyecto sí se resuelve (y debe quedar dentro de la raíz permitida) y dentro del proyecto no se sigue ningún enlace.
  2. «Contiene `..` tras normalizar» no tiene sentido: tras `normalize()` desaparecen los `..` interiores. Debe comprobarse antes de normalizar sobre el texto recibido, y rechazar también `~`, variables y rutas con NUL.
  3. UNC y rutas de dispositivo Windows (`\\servidor\recurso`, `\\?\C:\...`, `\\.\`, rutas largas) no están contempladas. Resolver una ruta UNC con `toRealPath` ya abre una conexión SMB (riesgo NTLM; ver SEC-11). La validación contra las raíces permitidas debe ser léxica y anterior a cualquier acceso a disco, y las raíces permitidas no pueden ser UNC salvo configuración explícita.
  4. Nombres reservados de Windows: §9.1 los valida solo en la ruta de la API. También deben validarse todos los nombres de entrada durante el recorrido (`aux.java`, `NUL`, `COM1`, `CON.txt`, nombres con punto o espacio final, 8.3). Abrir un dispositivo puede colgar el hilo. En Linux, FIFOs, sockets y ficheros de dispositivo con nombre `x.java` (en un volumen montado) bloquean la lectura indefinidamente: debe comprobarse `isRegularFile(NOFOLLOW_LINKS)` antes de abrir.
  5. TOCTOU: la ruta se valida al crear el proyecto (FR-001/002) y se usa tiempo después en el análisis (FR-010). Un atacante que controla el repositorio puede sustituir un directorio por un enlace entre ambos momentos, o entre el recorrido y la apertura de cada fichero. El texto no exige revalidar. El control realista es: revalidar la raíz en cada Run, abrir con `NOFOLLOW_LINKS`, y volver a comprobar que el `toRealPath()` del fichero abierto sigue dentro de la raíz tras la lectura; el riesgo residual se acepta y se documenta porque la API de NIO no ofrece `openat`.
  6. Enlaces duros: un fichero dentro de la raíz puede ser un enlace duro a un fichero fuera. `NOFOLLOW_LINKS` no lo detecta. En POSIX se puede comprobar el recuento de enlaces (`unix:nlink`, verificar disponibilidad); en Windows no es práctico. Debe declararse como riesgo residual mitigado por `:ro` y por aislar el volumen (los enlaces duros solo existen dentro del mismo sistema de ficheros).
  7. Junctions: `Files.isSymbolicLink` es `false` para junctions en Windows. §9.1 cita `isReparsePoint` como si fuera API pública; no conozco tal método en la API pública de NIO (verificar). Debe especificarse la comprobación (p. ej. `BasicFileAttributes.isOther()` o la lectura de atributos `dos:` y comparación de `toRealPath` con la ruta léxica) y comprobarse empíricamente en T7 con una junction real.
  8. En Docker (Linux): enlaces simbólicos del repo a `/proc/self/environ` (contiene el token si se pasa por variable de entorno) o `/etc/...`. Si por un fallo se siguen, se filtra el token. Es un argumento adicional para NOFOLLOW y para que `allowed-roots` no admita raíces como `/`, `/proc` ni la raíz del volumen del sistema.
- Propuesta:
  1. Unificar FR-002 y ADR-0005 con el texto de (1) y reemplazar «contiene `..` tras normalizar» por «el texto recibido contiene el segmento `..`, NUL, prefijo `\\` o `//` (UNC/dispositivo), o nombre reservado».
  2. Nuevo requisito FR-004 (S): «EL SISTEMA DEBERÁ revalidar la raíz del proyecto al iniciar cada Run y, por cada fichero, abrirlo sin seguir enlaces, comprobar que es fichero regular y que su ruta real sigue bajo la raíz; ante discrepancia, omitirlo con advertencia `SECURITY_SKIP`».
  3. Añadir a T7 pruebas para: UNC, `\\?\`, `CON.java`, trailing dot, FIFO (en Linux/CI), junction real, enlace duro (POSIX), reemplazo del directorio entre validación y lectura.
  4. Añadir a §9.1 una fila «Enlaces duros / TOCTOU» con riesgo residual aceptado.
  5. Restringir `allowed-roots`: rechazar al arrancar raíces que sean la raíz del sistema, el directorio personal o `/proc`.

### SEC-13 — Límites y parsers: bytes reales, total acumulado, número de hallazgos, XML con `maven-model` y SnakeYAML
- Severidad: Media
- Ubicación: design.md §9.1 (bomba de ficheros, XXE, YAML hostil, parser DoS); requirements.md FR-016, FR-031, FR-033; ADR-0007; tasks.md T8, T18, T19.
- Descripción:
  - Los límites se comprueban sobre el tamaño anunciado. Ficheros especiales (`/proc`, algunos sistemas de ficheros virtuales) devuelven tamaño 0 y datos ilimitados; un fichero puede crecer entre `size()` y la lectura. Debe aplicarse el límite sobre los bytes realmente leídos (lectura acotada a `max+1`).
  - No hay límite de bytes totales: 50 000 ficheros × 2 MB son 100 GB de lectura, incompatible con NFR-007 (50 MB, 1 GB de heap). Tampoco hay tope de hallazgos y advertencias por fichero ni por Run (un fichero de 2 MB con 100 000 llamadas genera 100 000 Findings; las advertencias pueden crecer sin límite).
  - XXE (§9.1, FR-033): se cita `XMLConstants.FEATURE_SECURE_PROCESSING` (API JAXP), pero T18 y ADR-0007 hablan de `maven-model`. El lector de `maven-model` usa su propio analizador (plexus), no JAXP; los atributos JAXP no se aplican. No estoy seguro de cómo trata entidades internas ni DOCTYPE esa versión: debe verificarse con fixtures (XXE externa, entidades internas anidadas tipo «billion laughs», DOCTYPE) y no confiar en la configuración. Si se usa JAXP, añadir `disallow-doctype-decl=true` y `ACCESS_EXTERNAL_DTD/SCHEMA=""`; rechazar el DOCTYPE por completo es más simple que filtrarlo.
  - Interpolación de propiedades del `pom.xml` (FR-031): ciclos (`a=${b}`, `b=${a}`) y expansión exponencial no tienen tope definido; propiedades de Maven con prefijo `env.`, `project.`, `settings.` no deben resolverse.
  - SnakeYAML: §9.1 menciona `SafeConstructor` y `LoaderOptions`; faltan `nestingDepthLimit` (verificar nombre/versión) y `allowRecursiveKeys=false`, y un único documento frente a multi-documento. Una opción más segura es construir solo el árbol de nodos (`compose`) sin instanciar objetos, ya que solo hacen falta escalares.
  - `.properties`: líneas con continuación `\` y valores gigantes; cubiertos por el límite de tamaño, pero conviene declararlo.
- Propuesta:
  1. FR-016: la medición de tamaño usa bytes leídos; añadir límites `max-total-bytes` (por defecto 512 MB, configurable y registrado en el Run), `max-findings-per-file` (por defecto 5 000) y `max-warnings` (por defecto 1 000, con contador de omitidos).
  2. FR-033: «el DOCTYPE se rechaza (advertencia `PARSE_ERROR`); no se resuelven entidades; se prueba con fixtures de XXE y entidades anidadas contra el lector efectivamente usado».
  3. FR-031: máximo 10 niveles de interpolación, detección de ciclos, no resolver `env.*`, `project.*`, `settings.*`; resultado `UNRESOLVED_CYCLE`.
  4. §9.1 YAML: añadir `allowRecursiveKeys=false`, límite de profundidad y preferir `compose` sin construir objetos; límites de tamaño del fichero antes de parsear.

### SEC-14 — Informe HTML: la CSP con `style-src` por hash no admite atributos `style`; directivas sin cobertura y saneado de salida
- Severidad: Media
- Ubicación: design.md §9.1 (XSS y log injection), §10 (HTML «estilos inline»); requirements.md FR-045, NFR-009; tasks.md T27.
- Descripción:
  - `style-src 'sha256-<hash>'` autoriza solo un bloque `<style>` cuyo contenido coincide exactamente con el hash. Los atributos `style="..."` (frecuentes en tablas, barras, colores de estado) quedan bloqueados (hacer que funcionen exige `'unsafe-hashes'` con el hash de cada atributo, o `'unsafe-inline'`, que se debe evitar). Debe prohibirse el uso de atributos `style` y usar clases definidas en el bloque único.
  - `default-src 'none'` no cubre `base-uri`, `form-action` ni `frame-ancestors` (no heredan de `default-src`). Faltan `base-uri 'none'; form-action 'none'; frame-ancestors 'none'`.
  - FR-045 pide CSP «cuando se sirve por HTTP»: el informe es «autocontenido» y se guarda/ envía como fichero, donde no hay cabecera. Se puede añadir `<meta http-equiv="Content-Security-Policy">` (no soporta `frame-ancestors` ni `report-uri`; verificar), pero hay que decir que la protección completa solo existe en HTTP.
  - Cabeceras de respuesta no especificadas para todos los endpoints: `X-Content-Type-Options: nosniff` (§9.1 solo lo cita para HTML), `Referrer-Policy: no-referrer`, `Cache-Control: no-store` (los informes y el inventario son sensibles), `Content-Type` con `charset` y, para descargas, `Content-Disposition: attachment` con nombre saneado (CRLF).
  - Contextos de escape: Thymeleaf escapa con `th:text`, pero `th:utext`, `[(...)]` o valores en atributos `href`/`src` reintroducen el riesgo. Una ruta de proyecto con `javascript:` o `data:` en un `href` no se escapa por HTML-escape.
  - Log injection (§9.1) cita «caracteres de control». Debe incluir los de C0/C1, `U+2028`/`U+2029` y controles bidireccionales (`U+202A–U+202E`, `U+2066–U+2069`) que falsean la visualización de rutas en HTML y consola. Debe distinguirse la ruta cruda (necesaria para `FindingId`) de su forma de salida.
- Propuesta:
  1. §9.1/§10: «El HTML usa un único bloque `<style>` y ningún atributo `style` ni manejador de eventos. CSP: `default-src 'none'; style-src 'sha256-…'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'`. Además `X-Content-Type-Options: nosniff`, `Referrer-Policy: no-referrer`, `Cache-Control: no-store` en todas las respuestas de la API».
  2. FR-045: incluir `<meta http-equiv="Content-Security-Policy">` y la declaración de que `frame-ancestors` solo se aplica por cabecera.
  3. Test T27: el test de cabeceras compara el hash declarado con el hash real del bloque `<style>` renderizado; el HTML renderizado no contiene `style=`, `on\w+=`, `javascript:`, ni `th:utext` en las plantillas (ArchUnit o test de plantillas).
  4. NFR-009: la función de saneado escapa (no elimina) C0/C1, `U+2028/2029` y controles bidi (`\uXXXX`) en cualquier salida: logs, HTML, `Content-Disposition`, JSON de error. La ruta cruda se conserva internamente.

### SEC-15 — Token de la API: longitud ambigua, generación, comparación, rotación y exposición
- Severidad: Media
- Ubicación: ADR-0009; requirements.md NFR-015; design.md §9.1 (acceso no autorizado), §9.2, §13.
- Descripción:
  - «Token ≥ 32 bytes» desde una variable de entorno es ambiguo: la variable contiene texto, no bytes. Un texto de 32 caracteres elegidos por una persona no tiene 32 bytes de entropía. Nada impide `changeme…` repetido.
  - No se define generación (la aplicación no debe generarlo ni imprimirlo en logs) ni formato (p. ej. 32 bytes aleatorios codificados en base64/hex).
  - «Comparación en tiempo constante» queda sin concretar. La comparación directa de cadenas de longitud distinta revela la longitud; el método habitual es `MessageDigest.isEqual` sobre digests (SHA-256) de ambos valores.
  - Almacenamiento: la variable de entorno es visible en `docker inspect` y `/proc/<pid>/environ`. §9.2 menciona «secretos de Docker» y ADR/NFR solo variables: incoherente. Es preferible soportar `CRYPTOSCOPE_API_TOKEN_FILE` (fichero montado) además de la variable.
  - Rotación: no hay procedimiento. Sin tokens múltiples, rotar exige reiniciar con corte del servicio.
  - Filtrado en logs: no hay requisito explícito de no registrar la cabecera `Authorization` (registro de peticiones de Spring con `log-request-details`, access logs de Tomcat, trazas de depuración). Tampoco se prohíbe aceptar el token por query string (tentación para abrir el informe HTML en el navegador), con riesgo de aparecer en historial y logs.
  - Fuerza bruta local: sin límite de intentos. Con loopback el riesgo es bajo, pero es barato de mitigar.
  - `/actuator/health` abierto: sin restringir `management.endpoints.web.exposure.include` y `show-details/show-components`, los demás endpoints pueden quedar accesibles o exponer información de la BD.
- Propuesta:
  1. NFR-015/ADR-0009: «El token debe tener al menos 32 caracteres, con un mínimo de 128 bits de entropía estimada (se recomienda 32 bytes aleatorios en base64); la aplicación rechaza valores de una lista de valores débiles y valores con un único carácter repetido. La aplicación no genera ni imprime el token. Se admite `CRYPTOSCOPE_API_TOKEN` o `CRYPTOSCOPE_API_TOKEN_FILE`».
  2. «Comparación: `MessageDigest.isEqual` sobre SHA-256 de ambos valores».
  3. Aceptar hasta dos tokens simultáneos (`..._TOKEN` y `..._TOKEN_NEXT`) para rotar sin corte (opcional, MVP 1 puede diferirlo si se documenta que la rotación requiere reinicio).
  4. Añadir: el token solo se acepta en `Authorization: Bearer`, nunca en la URL; el contenido de `Authorization` no se registra (verificado en T30 con canario); respuestas 401 con `WWW-Authenticate: Bearer` y sin diferenciar causa; limitación de intentos fallidos por origen.
  5. Actuator: `management.endpoints.web.exposure.include=health`, `show-details=never` y comprobar en un test que `/actuator/env`, `/actuator/beans`, etc. devuelven 404/401.

### SEC-16 — Loopback, `Host`, CORS/CSRF y despliegue Docker: contradicción de binding y endurecimiento insuficiente
- Severidad: Alta
- Ubicación: requirements.md NFR-014, NFR-015; design.md §9.1, §9.2, §13; tasks.md T24, T33.
- Descripción:
  - Contradicción: NFR-015 exige escuchar en `127.0.0.1` por defecto; §13 publica el puerto en `127.0.0.1` del host. Dentro del contenedor, escuchar en `127.0.0.1` hace inaccesible el puerto publicado. Hay que escuchar en `0.0.0.0` dentro del contenedor y restringir con la publicación `127.0.0.1:8080:8080`. El texto no lo dice, y quien «lo arregle» cambiando solo `server.address` puede dejar la API abierta en la red.
  - «Red interna» para la BD: una red Docker `internal: true` impide publicar puertos si la app solo está en ella. Se necesitan dos redes (una interna para la BD y otra normal para la app) y no publicar el puerto de PostgreSQL.
  - Navegador local como atacante: el binding a loopback no protege frente a páginas web que hacen peticiones a `localhost` ni frente a DNS rebinding. Lo que protege es el token obligatorio en cabecera (una página ajena no puede añadir `Authorization` sin preflight CORS ni conoce el token). Eso debe decirse expresamente, y añadir validación del encabezado `Host` (solo `localhost`, `127.0.0.1`, `[::1]` y el nombre configurado) como defensa en profundidad, y no habilitar CORS. En el mismo sentido, CSRF queda desactivado de forma justificada solo porque la API es sin estado y sin cookies; si en algún momento se acepta token en cookie, la decisión caduca.
  - Arranque con `server.address` no loopback: el texto no exige TLS ni confirmación explícita; el token viajaría en claro.
  - Endurecimiento Docker (NFR-014, T33) listado de forma incompleta. Faltan: `read_only: true` con `tmpfs` para `/tmp`, `cap_drop: [ALL]`, `security_opt: no-new-privileges:true`, UID numérico no root, sin `privileged` ni socket de Docker, límites de memoria/CPU/PIDs coherentes con NFR-007 (1 GB de heap), imagen base fijada por digest, sin publicar el puerto de BD, credenciales de BD por secretos de fichero, `ulimit core=0`.
- Propuesta:
  1. NFR-015: «Fuera de contenedor, escucha en `127.0.0.1`. En el perfil `docker` escucha en `0.0.0.0` dentro del contenedor y el compose publica solo `127.0.0.1:<puerto>`. Si `server.address` no es loopback, la aplicación exige `cryptoscope.api.allow-non-loopback=true` y TLS configurado, o no arranca».
  2. NFR-015 / §9.1: añadir fila «DNS rebinding / CSRF / CORS»: validación de `Host`, CORS deshabilitado (sin cabeceras `Access-Control-*`), CSRF desactivado justificado por ausencia de cookies. Prueba en T24 con `Host: evil.example` (esperado 400/403) y una petición `OPTIONS` con `Origin` (sin cabeceras CORS).
  3. NFR-014/§13: sustituir la lista por la del punto anterior (`read_only`, `cap_drop`, `no-new-privileges`, UID numérico, límites, dos redes, digest, sin publicar BD, secretos por fichero).
  4. T33: añadir verificación `docker inspect` (usuario, `ReadonlyRootfs`, `CapDrop`, `PortBindings` solo `127.0.0.1`).

### SEC-17 — NFR-008: la verificación propuesta con `SecurityManager` no es viable en JDK 21+/25
- Severidad: Media
- Ubicación: requirements.md NFR-008; tasks.md T30; design.md §9.1 (ejecución de código, SSRF).
- Descripción:
  - NFR-008 propone un «guard tipo `SecurityManager`». El `SecurityManager` está obsoleto para eliminación desde JDK 17 y, según mi conocimiento, deshabilitado de forma permanente en JDK 24 (JEP 486; verificar). El JDK de ejecución por defecto de la máquina es 25 (ADR-0002): la prueba no se puede construir con esa técnica.
  - NFR-008 dice «ni abre conexiones de red salientes», pero la aplicación debe conectarse a PostgreSQL. El requisito debe acotarse al núcleo de análisis.
  - Los analizadores de terceros (resolución de entidades XML, SnakeYAML) pueden provocar acceso a red o a disco por configuración, no por llamada directa.
- Propuesta:
  1. NFR-008: «El módulo de análisis no llama a `ProcessBuilder`, `Runtime.exec`, `java.net.*`, `java.nio.channels.*Socket*`, `HttpClient`. Se verifica con (a) regla ArchUnit y `forbidden-apis` sobre los módulos de análisis y `projectsource`, y (b) ejecución de la suite `security` en CI en un contenedor con `--network none` y, cuando haya soporte, perfil seccomp que bloquee `execve`/`connect` salvo la BD de pruebas».
  2. Aclarar que la conexión a PostgreSQL es la única salida y está en el adaptador de persistencia.
  3. Retirar «SecurityManager» del texto de NFR-008 y T30.

### SEC-18 — Hashes de identidad y fuente: codificación canónica ambigua
- Severidad: Baja
- Ubicación: design.md §3 (`FindingId = SHA-256(ruleId | ruleVersion | …)`), §10; requirements.md FR-017; ADR-0010.
- Descripción:
  - `FindingId` concatena campos con `|`. Una ruta o un elemento puede contener `|`, y distintas combinaciones producen la misma cadena (ambigüedad de concatenación; riesgo real de colisión bajo, pero evitable). Lo mismo en FR-017: «pares ordenados ruta relativa + hash de contenido» no define separadores, orden (¿orden de bytes UTF-8 o de la configuración regional?), separador de ruta (`/` frente a `\`), ni normalización Unicode (NFC/NFD, que varía por sistema de ficheros).
  - `FindingId` usa `startColumn`, pero `Location` y FR-028 solo tienen `startLine`/`endLine`: inconsistencia.
  - `contentHash` y `sourceHash` demuestran repetibilidad, no integridad ni autenticidad: cualquiera puede recalcularlos. El texto de ADR-0010 puede entenderse como evidencia de no manipulación.
  - El `sourceHash` solo cubre ficheros analizados; un cambio en un fichero omitido por límite no altera el hash. No se indica en FR-017.
- Propuesta:
  1. Definir en ADR-0010 la codificación: campos serializados con prefijo de longitud (o JSON canónico RFC 8785), rutas con `/`, normalizadas a NFC, orden por bytes UTF-8.
  2. Añadir `startColumn` a `Location` y a FR-028, o quitarla de `FindingId`.
  3. ADR-0010: «El hash identifica contenido; no prueba autoría ni ausencia de manipulación. Para ello se requeriría firma (fuera de MVP 1)».
  4. FR-017: añadir los ficheros omitidos (ruta y motivo) al cálculo de `sourceHash` o declarar la exclusión.

---

## Aspectos correctos
- Separar `Finding` de `Assessment` (ADR-0003) y prohibir campos de riesgo en MVP 1 (FR-047) es coherente con la clasificación «sin juicio».
- No ejecutar Maven/Gradle ni clonar repositorios (ADR-0005, ADR-0007) elimina las superficies más peligrosas.
- Exigir fixtures de canarios y de entradas maliciosas (T9, T30) es la forma correcta de verificar la redacción.
- Separar `run` de `content` para el hash (ADR-0010) hace viable la reproducibilidad.
