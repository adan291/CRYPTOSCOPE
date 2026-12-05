# ADR-0008: Reglas de detección como código Java con metadatos YAML

Estado: Propuesta
## Contexto
Las reglas deben estar identificadas, versionadas y documentadas, y ser verificables.
## Decisión
La lógica vive en clases Java testeables; el YAML contiene id, versión, categoría, descripción, limitaciones, referencias y las posiciones de argumento cuyo literal puede conservarse en la evidencia (design §9.3; revisión T0, SEC-08). Los metadatos de cada regla se añaden en la tarea que la implementa. Los catálogos de datos (algoritmos, dependencias, claves de configuración) también en YAML. El build falla si una regla no tiene fixtures positivo y negativo.
## Alternativas
- DSL declarativo completo (tipo Semgrep): flexible pero costoso y con semántica propia que validar. Reevaluar si el número de reglas crece.
## Consecuencias
Añadir reglas requiere compilar. Es aceptable en MVP 1.