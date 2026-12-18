# NEX Patches Admin — iOS

Panel para administrar paquetes y KEY de acceso.

## Funciones
- Conexión mediante URL editable y token de administración.
- Publicar, editar, reemplazar, ocultar y retirar paquetes.
- Crear, renovar, revocar y eliminar KEY.
- El token administrativo no se guarda en el repositorio ni en la app cliente.

## Compilar
En macOS con Xcode y XcodeGen: ejecutar `xcodegen generate` y compilar el scheme `PatchAdmin`. Configura firma y provisioning desde Xcode para instalar.
