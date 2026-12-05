# ADR-0003: Separar hechos (Finding) de juicios (Assessment)

Estado: Propuesta
## Contexto
El encargo exige no mezclar riesgo confirmado, sospecha, información insuficiente y presencia, y no declarar inseguro un algoritmo solo por su nombre.
## Decisión
`Finding` registra un hecho observado con `Confidence` (fiabilidad de la detección) y `Classification` (`PRESENCE`, `USAGE`, `INSUFFICIENT_INFO`). No tiene riesgo. El riesgo es un `Assessment` aparte (MVP 2), enlazado a Findings, con estados `CONFIRMED`, `SUSPECTED`, `INSUFFICIENT_INFO`. La IA (MVP 3) solo produce `Explanation` no autoritativas.
## Consecuencias
MVP 1 no muestra riesgo. Las reglas de riesgo pueden versionarse sin reanalizar el código. Más entidades, pero cada una con una sola responsabilidad.