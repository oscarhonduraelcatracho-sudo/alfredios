# ALFRED IOS — Patch Manager

Repositorio de trabajo para el módulo Patch Manager iOS / NEX Patches.

El código de esta aplicación se está preparando en una rama independiente para no alterar la configuración ni el despliegue que pueda estar conectado a `main`.

## Componentes
- Cliente iOS (SwiftUI)
- Panel de administración iOS (SwiftUI)
- API Node.js / Express
- PostgreSQL

## Nota de despliegue
No se deben modificar las variables, el directorio raíz ni el servicio Railway que actualmente aloja la página principal. El backend del administrador debe desplegarse como servicio independiente cuando su configuración se haya verificado.

## Seguridad
Esta versión conserva los paquetes dentro del almacenamiento privado de la aplicación y no intenta modificar contenedores privados de otras apps.
