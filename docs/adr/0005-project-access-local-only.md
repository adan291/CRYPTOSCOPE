# ADR-0005: MVP 1 solo acepta rutas locales dentro de raíces permitidas

Estado: Propuesta (revisada en T0)

## Contexto
Clonar con git ejecuta componentes con superficie de ataque (hooks, filtros, submódulos, URL). Subir ZIP introduce zip-slip y bombas de descompresión. Las rutas UNC provocan acceso de red (y posible envío de credenciales NTLM) con solo resolverlas.

## Decisión
Solo directorios locales bajo `cryptoscope.projects.allowed-roots`. La ruta se valida primero de forma léxica, antes de cualquier acceso al disco (FR-002): sin `..`, NUL, UNC, rutas de dispositivo ni nombres reservados. La raíz del proyecto se resuelve con `toRealPath()` y debe quedar dentro de una raíz permitida; dentro del proyecto no se sigue ningún enlace simbólico ni junction. La raíz se revalida en cada Run (FR-004). Las raíces permitidas no pueden ser la raíz de un sistema de ficheros, el directorio personal, `/proc`, `/sys`, `/dev` ni UNC (FR-005). Sin extracción de archivos. Clonado Git y ZIP se especifican en MVP 2 con aislamiento.

## Consecuencias
Menos comodidad en MVP 1; superficie de ataque mínima. Riesgos residuales aceptados y documentados en design §9.1: TOCTOU por fichero (NIO no ofrece `openat`) y enlaces duros, ambos mitigados con montaje `:ro` y volumen dedicado.
