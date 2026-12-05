# ADR-0001: Monolito modular hexagonal con módulos Maven

Estado: Propuesta (revisada en T0)

## Contexto
Se requiere dominio independiente de Spring/PostgreSQL/IA y posibilidad de extraer componentes después. No hay evidencia de necesidad de escalado independiente.

## Decisión
Un solo despliegue. Módulos Maven: `domain`, `application`, `adapter-projectsource`, `adapter-analysis`, `adapter-persistence`, `adapter-reporting`, `api`, `app`, más `test-support` (solo ámbito de test: anotación `@Requirement` y test de trazabilidad). Dependencias forzadas por Maven y ArchUnit.

`adapter-analysis` (antes `adapter-analysis-java`) agrupa los analizadores de código Java, `pom.xml` y configuración, y los catálogos: el nombre anterior no describía su alcance (revisión T0, ARQ-07).

## Alternativas
- Un módulo con paquetes: el compilador no impide violaciones. Rechazada.
- Microservicios: complejidad operativa sin necesidad. Rechazada.
- Spring Modulith: no aísla capas hexagonales. Rechazada por ahora.
- Un adaptador por tipo de artefacto (Java, Maven, configuración): más módulos sin beneficio en MVP 1; comparten catálogos y redactor. Rechazada por ahora.

## Consecuencias
Más ficheros `pom.xml`. A cambio, el compilador garantiza aislamiento. Un adaptador puede extraerse a servicio si hay una razón medible.
