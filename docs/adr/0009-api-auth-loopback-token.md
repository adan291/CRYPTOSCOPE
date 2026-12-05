# ADR-0009: Token estático y loopback en MVP 1

Estado: Propuesta, pendiente de confirmación (Q2)
## Contexto
La API lee rutas del disco del servidor. Sin autenticación, cualquier proceso o equipo con acceso de red podría pedir análisis de directorios.
## Decisión
Escucha en `127.0.0.1` por defecto; `Authorization: Bearer` con token ≥ 32 bytes desde variable de entorno; la aplicación no arranca sin él. Autenticación de usuarios, roles y auditoría quedan para MVP 4.
## Consecuencias
Protección básica y honesta; no es multiusuario.