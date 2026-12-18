# Patch Manager iOS / NEX Patches

Módulo de gestión de catálogo, licencias y descarga de paquetes iOS.

## Estructura
- `ios-client/`: app cliente NEX Patches.
- `ios-admin/`: panel de administración de paquetes y KEY.
- `shared/PatchAPI.swift`: cliente HTTP compartido.
- `backend/`: API Express, PostgreSQL y almacenamiento S3.

## Flujo disponible
1. El usuario introduce una KEY.
2. La API valida la KEY contra PostgreSQL.
3. El cliente consulta el catálogo.
4. El usuario descarga un paquete.
5. El archivo queda guardado en el espacio privado de NEX Patches.

Esta versión no modifica contenedores privados ni archivos de otras aplicaciones.

## Estado
- API y rutas de catálogo/licencias implementadas.
- Cliente y panel SwiftUI incluidos en el paquete de revisión.
- Respuestas JSON API ↔ Swift corregidas.
- Compilación completa en Xcode y prueba en dispositivo real pendientes.
- No está implementada la aplicación de paquetes a otras apps.

## Compilar (Mac + Xcode + XcodeGen)
En cada proyecto ejecutar `xcodegen generate` y compilar con su scheme `PatchClient` o `PatchAdmin`. Para instalar en un iPhone, configurar firma y provisioning en Xcode.

## Railway
El backend debe ejecutarse como servicio independiente con Root Directory `backend`. No cambies la raíz ni la configuración del servidor que aloja la web principal.


## Compilación iOS
Las aplicaciones cliente y administrador se compilan por separado mediante GitHub Actions en macOS. El flujo genera paquetes IPA sin firma para que el propietario los firme con su certificado de distribución.
