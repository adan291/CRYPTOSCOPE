# ADR-0009: Token estático y loopback en MVP 1

Estado: Propuesta, pendiente de confirmación (Q2). Revisada en T0.

## Contexto
La API lee rutas del disco del servidor. Sin autenticación, cualquier proceso o equipo con acceso de red podría pedir análisis de directorios. Una página web abierta en el navegador local puede hacer peticiones a `localhost` y usar DNS rebinding.

## Decisión
- Escucha en `127.0.0.1` por defecto. En el perfil `docker` escucha en `0.0.0.0` dentro del contenedor y compose publica solo `127.0.0.1:<puerto>`. Una dirección no loopback fuera de ese perfil exige `cryptoscope.api.allow-non-loopback=true`.
- `Authorization: Bearer` obligatorio salvo `/actuator/health`. El token se lee de `CRYPTOSCOPE_API_TOKEN` o de un fichero (`CRYPTOSCOPE_API_TOKEN_FILE`, para secretos de Docker); al menos 32 caracteres, fuera de una lista de valores débiles y no formado por un único carácter repetido. Se recomienda generar 32 bytes aleatorios en base64. La aplicación no arranca sin token válido, no lo genera ni lo imprime.
- Comparación con `MessageDigest.isEqual` sobre el SHA-256 de ambos valores. El token nunca se acepta en la URL ni se registra la cabecera `Authorization`. Las respuestas 401 llevan `WWW-Authenticate: Bearer` sin indicar la causa.
- El token en cabecera es el control principal frente a páginas web locales; como defensa en profundidad se valida la cabecera `Host`, no se emiten cabeceras CORS y no se usan cookies (por eso CSRF está desactivado; si se introducen cookies, esta decisión caduca).
- Autenticación de usuarios, roles, auditoría, rotación de token sin reinicio, TLS propio y limitación de intentos quedan para MVP 4. En MVP 1 rotar el token requiere reiniciar.

## Consecuencias
Protección básica y honesta; no es multiusuario. Exponer la API fuera de loopback sin TLS envía el token en claro: el flag explícito obliga a que sea una decisión consciente.
