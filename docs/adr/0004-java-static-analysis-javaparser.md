# ADR-0004: Análisis estático Java con JavaParser sin resolución de classpath

Estado: Propuesta
## Contexto
El código objetivo no es confiable y no puede compilarse ni ejecutarse. Obtener el classpath exige ejecutar Maven/Gradle.
## Decisión
JavaParser (3.28.2 disponible; fijar tras verificar nivel de lenguaje) para obtener AST. Resolución de tipos por imports y nombres cualificados. La confianza refleja la calidad de la resolución. Constantes solo locales al fichero.
## Alternativas
- Regex: falsos positivos en comentarios y cadenas. Rechazada.
- Compilador `javac` (Compiler Tree API): exige classpath completo o produce errores de símbolos; más pesado. Rechazada para MVP 1.
- Análisis de bytecode (ASM): requiere compilar. Futuro.
- Spoon/OpenRewrite: más potentes, mucho más pesados. Reevaluar si el recall es insuficiente.
- JavaSymbolSolver con classpath real: solo si se proporciona un classpath fuera del proyecto. Futuro.
## Consecuencias
Recall limitado para usos indirectos; se declara en el informe. Sin dependencia de que el proyecto compile.