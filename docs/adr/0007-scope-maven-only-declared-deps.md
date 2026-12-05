# ADR-0007: Solo Maven y dependencias declaradas en MVP 1; Gradle aplazado

Estado: Propuesta
## Contexto
Resolver el árbol transitivo exige ejecutar la herramienta de build o descargar artefactos. Los scripts de Gradle son código ejecutable.
## Decisión
MVP 1 lee `pom.xml` como XML endurecido y reporta dependencias declaradas; versiones heredadas de parent/BOM externos se marcan `UNRESOLVED_EXTERNAL`. Gradle se evalúa en MVP 2 con parseo heurístico de confianza `LOW`, o mediante entrada aportada por el usuario (por ejemplo un fichero de lockfile).
## Consecuencias
El inventario de dependencias es incompleto y se declara así en el informe. Contradice parcialmente el listado de Módulo 1; se acepta por el requisito de no ejecutar scripts.