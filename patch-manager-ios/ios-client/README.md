# NEX Patches — cliente iOS

App de usuario para consultar el catálogo y guardar paquetes con una KEY válida.

## Funciones
- Validar KEY mediante la API.
- Mostrar catálogo publicado.
- Descargar un paquete desde una URL S3 firmada de corta duración.
- Guardar el archivo dentro de Documents de NEX Patches.
- Mostrar el estado real de guardado local y permitir eliminar la copia.
- Configurar la URL del backend desde la pantalla de acceso.

Los archivos quedan en el espacio propio de NEX Patches; no se aplican ni modifican contenedores de otras apps.

## Compilar
En macOS con Xcode y XcodeGen: ejecutar `xcodegen generate` y compilar el scheme `PatchClient`. Configura firma/provisioning desde Xcode para instalar en un iPhone.
