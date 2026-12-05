# ADR-0001: Monolito modular hexagonal con módulos Maven

Estado: Propuesta
## Contexto
Se requiere dominio independiente de Spring/PostgreSQL/IA y posibilidad de extraer componentes después. No hay evidencia de necesidad de escalado independiente.
## Decisión
Un solo despliegue. Módulos Maven: `domain`, `application`, `adapter-projectsource`, `adapter-analysis-java`, `adapter-persistence`, `adapter-reporting`, `api`, `app`. Dependencias forzadas por Maven y ArchUnit.
## Alternativas
- Un módulo con paquetes: el compilador no impide violaciones. Rechazada.
- Microservicios: complejidad operativa sin necesidad. Rechazada.
- Spring Modulith: no aísla capas hexagonales. Rechazada por ahora.
## Consecuencias
Más ficheros `pom.xml`. A cambio, el compilador garantiza aislamiento. Un adaptador puede extraerse a servicio si hay una razón medible.