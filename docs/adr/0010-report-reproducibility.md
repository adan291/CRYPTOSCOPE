# ADR-0010: Informes reproducibles con hash de contenido

Estado: Propuesta (revisada en T0)

## Decisión
El informe separa `run` (volátil) de `content` (determinista). `contentHash` es SHA-256 del `content` en forma canónica JSON (RFC 8785, JCS), uno por Run e independiente del formato; se calcula al renderizar y se devuelve en el informe y en `X-Content-Hash`. Los informes no se almacenan. `FindingId` no depende del `runId` (ADR-0013). El orden es canónico y total.

`sourceHash` es SHA-256 sobre la lista de pares (ruta relativa, SHA-256 del contenido) de los ficheros analizados, con esta codificación: rutas con separador `/`, normalizadas a Unicode NFC, ordenadas por bytes UTF-8; cada campo se serializa con prefijo de longitud (4 bytes big-endian) seguido de sus bytes UTF-8. Los ficheros omitidos no entran en el hash; se listan aparte con su motivo.

## Consecuencias
Permite verificar reproducibilidad (FR-014) y sienta la base de la comparación histórica de MVP 4. Los hashes identifican contenido: no prueban autoría ni ausencia de manipulación, porque cualquiera puede recalcularlos. Para eso haría falta firma, fuera de MVP 1.
