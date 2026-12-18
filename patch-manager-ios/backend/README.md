# Patch Manager API

API para las dos aplicaciones iOS. Requiere Node 20+.

## Variables de Railway
- `DATABASE_URL`: conexión PostgreSQL.
- `PATCH_ADMIN_TOKEN`: secreto fuerte de administración; nunca incluir en la app cliente.
- `S3_ENDPOINT`, `S3_REGION`, `S3_BUCKET`, `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY`: almacenamiento S3.
- `CORS_ORIGIN`: orígenes permitidos (opcional).

## Rutas
- `GET /health`
- `POST /v1/keys/validate`
- `GET /v1/patches`
- `GET /v1/patches/:id/download`
- `GET /v1/admin/patches`
- `POST /v1/admin/patches`
- `PATCH /v1/admin/patches/:id`
- `PUT /v1/admin/patches/:id/file`
- `DELETE /v1/admin/patches/:id`
- `GET /v1/admin/keys`
- `POST /v1/admin/keys`

Las rutas de administración requieren `Authorization: Bearer <PATCH_ADMIN_TOKEN>`. Las rutas de archivos son relativas y rechazan traversal con `.` o `..`. El cliente guarda descargas localmente y no las aplica a otras aplicaciones.

## Despliegue
Crea un servicio Railway independiente `patch-api`, Root Directory `backend`, PostgreSQL dedicado y bucket S3. Mantén este servicio separado de la web que ya existe.
