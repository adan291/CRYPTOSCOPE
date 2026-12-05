# ADR-0005: MVP 1 solo acepta rutas locales dentro de raíces permitidas

Estado: Propuesta
## Contexto
Clonar con git ejecuta componentes con superficie de ataque (hooks, filtros, submódulos, URL). Subir ZIP introduce zip-slip y bombas de descompresión.
## Decisión
Solo directorios locales bajo `cryptoscope.projects.allowed-roots`. No se siguen enlaces. Sin extracción de archivos. Clonado Git y ZIP se especifican en MVP 2 con aislamiento.
## Consecuencias
Menos comodidad en MVP 1; superficie de ataque mínima.