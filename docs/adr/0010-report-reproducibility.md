# ADR-0010: Informes reproducibles con hash de contenido

Estado: Propuesta
## Decisión
El informe separa `run` (volátil) de `content` (determinista). `contentHash` es SHA-256 del `content` en forma canónica. `FindingId` no depende del `runId`. El orden es canónico. El `sourceHash` identifica el estado exacto del código analizado.
## Consecuencias
Permite verificar reproducibilidad (FR-014) y sienta la base de la comparación histórica de MVP 4.