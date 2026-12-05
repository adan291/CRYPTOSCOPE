# ADR-0013: Identidad de Finding y DependencyRef

Estado: Propuesta (nueva en T0, objeciones ARQ-05, SEC-18, QA-11)

## Contexto
La fórmula inicial de `FindingId` usaba `startColumn`, ausente del modelo, concatenaba campos con `|` (ambiguo), incluía `ruleVersion` (los ids cambiaban con cada versión de regla) y no distinguía dos llamadas idénticas en la misma línea.

## Decisión
- `Location` incluye línea y columna inicial y final.
- `FindingId = SHA-256(enc(ruleId, relativePath, startLine, startColumn, element, atributos canónicos, ordinal))`. No incluye `runId` ni `ruleVersion`; la versión queda como campo del Finding. `ordinal` es el orden de aparición en el fichero entre Findings con los demás campos iguales.
- `DependencyId = SHA-256(enc(relativePath, groupId, artifactId, scope, startLine, startColumn, ordinal))`. `ordinal` se define como en `FindingId`: orden de aparición en el fichero entre declaraciones con los demás campos iguales. Así dos declaraciones iguales en la misma línea (por ejemplo, en perfiles distintos de un `pom.xml` compacto) tienen ids distintos.
- `enc` serializa cada campo con prefijo de longitud (4 bytes big-endian) y bytes UTF-8; rutas con `/` y en NFC; atributos ordenados por nombre. Enteros en decimal.
- El id es único dentro del Run: clave primaria `(run_id, id)`.

## Consecuencias
Ids estables entre Runs y entre versiones de regla, que permiten comparar Runs en MVP 4. Si una regla cambia los atributos que emite, cambian los ids de sus Findings, lo cual es correcto porque el hecho registrado es otro.
