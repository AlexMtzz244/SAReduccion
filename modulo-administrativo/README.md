# Módulo Administrativo – SAReducción ITT

## Descripción

Interfaz web exclusiva para el personal de la **Subdirección Académica** del Instituto Tecnológico de Toluca. Permite revisar, aprobar, rechazar, cancelar o aplicar deducciones sobre las solicitudes recibidas y administrar convocatorias y montos oficiales.

Se comunica con el backend (Spring Boot) mediante peticiones `fetch()` a la API REST usando [`ITTSecurity`](../SEGURIDAD.md).

---

## Estructura del módulo

```text
modulo-administrativo/
├── login.html                     → Acceso restringido para administradores
├── panel-admin.html               → Bandeja de solicitudes, detalle, respuestas y deducciones
├── convocatorias-admin.html       → Listado, detalle y edición rápida de convocatorias
├── convocatorias-crear-editar.html→ Creación y edición de convocatorias y montos
├── historial-convocatorias.html   → Consulta del historial de cambios de fechas
├── css/
│   ├── itt-base.css               → Variables, componentes y utilidades base ITT
│   ├── administrativo.css         → Estilos del login y panel administrativo
│   ├── convocatorias.css          → Estilos de gestión de convocatorias
│   └── historial-convocatorias.css→ Estilos del historial de convocatorias
├── js/
│   ├── app.js                     → Lógica de login, bandeja, detalle y decisiones
│   ├── fecha-convocatoria.js      → Entrada y conversión de fechas DD/MM/AAAA
│   ├── convocatorias-admin.js     → Listado y edición de convocatorias
│   ├── convocatorias-crear-editar.js → Alta y validación de convocatorias y montos
│   └── historial-convocatorias.js → Consulta y filtros de historial de convocatorias
└── img/
    ├── logo.png
    ├── header.png
    └── footer.png
```

---

## Páginas y equipos responsables

| Página | Funcionalidad | Equipo |
|---|---|---|
| `login.html` | Autenticación exclusiva de administradores | **Equipo 1** |
| `panel-admin.html` | Bandeja, detalle y resolución de solicitudes y deducciones | **Equipo 2** |
| `convocatorias-admin.html`, `convocatorias-crear-editar.html`, `historial-convocatorias.html` | Gestión, edición de montos/fechas e historial de convocatorias | **Equipo 4** |
| Notificaciones (backend) | Envío de avisos al cambiar estatus | **Equipo 6** |

---

## Tecnologías

- **HTML5** – Estructura semántica
- **CSS3 / Vanilla CSS** – Estilos con variables CSS
- **JavaScript (ES6+)** – Lógica del navegador con `fetch()` (sin jQuery)
- **API REST** – Comunicación con Spring Boot en `/api/...`

---

## Convenciones de JS

Todos los módulos de JS siguen el patrón de objeto literal:
```js
const MiModulo = {
  init() { /* inicialización */ },
  async cargarDatos() { /* fetch */ },
};
```

Inicialización automática:
```js
document.addEventListener('DOMContentLoaded', () => {
  const pagina = document.body.id;
  switch (pagina) {
    case 'pagina-login-admin': LoginAdmin.init(); break;
    case 'pagina-panel-admin': PanelAdmin.init(); break;
  }
});
```

---

## Endpoints API esperados

| Método | Endpoint | Descripción |
|---|---|---|
| `POST` | `/api/auth/login` | Autenticación de administrador |
| `POST` | `/api/auth/logout` | Cierre de sesión |
| `GET`  | `/api/solicitudes` | Listar solicitudes; filtros opcionales `estatus`, `convocatoria` y `solicitante` |
| `GET`  | `/api/solicitudes/estadisticas` | Contadores por estatus |
| `GET`  | `/api/solicitudes/{id}` | Detalle + respuestas + deducción |
| `GET`  | `/api/deducciones` | Listar deducciones con filtro opcional `estatus` |
| `PUT`  | `/api/solicitudes/{id}/aprobar` | Aprobar la solicitud y autorizar su deducción; el comentario es opcional |
| `PUT`  | `/api/solicitudes/{id}/rechazar` | Rechazar la solicitud (o devolverla para corrección); exige comentario |
| `PUT`  | `/api/deducciones/{id}/aplicar` | Aplicar definitivamente una deducción autorizada |
| `PUT`  | `/api/deducciones/{id}/cancelar` | Cancelar una deducción autorizada; el comentario es opcional |
| `GET`  | `/api/admin/convocatorias` | Listar convocatorias registradas con su estado calculado |
| `GET`  | `/api/admin/convocatorias/{id}` | Detalle de convocatoria, montos vigentes y banderas de edición |
| `POST` | `/api/admin/convocatorias` | Crear nueva convocatoria con montos iniciales |
| `PUT`  | `/api/admin/convocatorias/{id}` | Actualizar fechas y montos de una convocatoria |
| `DELETE` | `/api/admin/convocatorias/{id}` | Eliminar solo si no tiene solicitudes registradas; el historial de cambios se retira junto con la convocatoria (`ADMIN` + CSRF) |
| `GET`  | `/api/admin/convocatorias/{id}/historial` | Historial de cambios de fechas de la convocatoria |
| `POST` | `/api/notificaciones` | Envío manual de un aviso al solicitante (`ADMIN` + CSRF) |

---

## Notas técnicas y notificaciones

- **Acceso administrativo:** presenta el formulario en una tarjeta compacta centrada bajo el encabezado institucional, con diseño adaptable; conserva los controles, el CAPTCHA compartido y el flujo de inicio de sesión existente.
- **Seguridad y sesión:** todas las llamadas pasan por `ITTSecurity` (token CSRF automático y manejo de `401`/`403`) y cumplen la política CSP estricta sin scripts ni estilos en línea (ver [`../SEGURIDAD.md`](../SEGURIDAD.md)).
- **Convocatorias:** las fechas se capturan y muestran como `dd/mm/aaaa` en estas pantallas; el cliente las convierte a ISO antes de enviarlas a la API. La eliminación confirma la acción en el panel y el servidor vuelve a validar que no existan solicitudes ni historial.
- **Oracle existente:** el procedimiento nuevo y los conteos de elegibilidad están en [`../docker/init-db/05-crear-paquetes-permisos.sql`](../docker/init-db/05-crear-paquetes-permisos.sql). Como `init-db.sh` solo inicializa volúmenes vacíos, una base ya inicializada debe recompilar el paquete `PKG_ADMINISTRADOR` aplicando ese script como `SA_REDUCCION`; no hace falta borrar el volumen ni los datos.
- **Modal de detalle:** se abre con `Modal.abrir('modal-detalle')` y se cierra con `Modal.cerrar('modal-detalle')`.
- **Estadísticas y filtros:** las tarjetas se cargan en `PanelAdmin.cargarEstadisticas()` y el combo de estatus (`#filtro-estatus`: Todas, Pendientes, Autorizadas, Rechazadas, Canceladas, Aplicadas, Retiradas) filtra mediante `PanelAdmin.cargarSolicitudes()`, combinado con el combo de convocatoria y el buscador.
- **Decisiones y montos:** el comentario es **obligatorio solo al rechazar** y opcional al aceptar, reautorizar, aplicar o cancelar. El monto base se elige automáticamente por perfil (inscripción para aspirantes, reinscripción para estudiantes; el de ID más alto si hay varios).
- **Respuestas del formulario:** el modal de respuestas lleva el título `Respuestas al formulario` en el encabezado azul; debajo muestra folio, solicitante, tipo de solicitud, estatus y un resumen (`X de Y preguntas respondidas`) con aviso si hay obligatorias sin responder; filtros `Todas`, `Obligatorias` y `Sin respuesta`; y las preguntas numeradas en orden, en dos columnas (una sola en pantallas angostas), cada una con etiquetas de obligatoriedad y tipo (`Abierta`, `Opción única`, `Mixta`). La opción elegida se resalta, la especificación de las mixtas aparece aparte y las respuestas vacías se marcan como `Sin respuesta` (opcional) o `Falta respuesta obligatoria`.
- **Notificaciones por correo:** un único campo de comentario sirve para todas las decisiones. El botón de la acción guarda e inicia el aviso automático; el modal bloquea las acciones durante el guardado y conserva el texto si este falla. La vista previa desplegable utiliza el contenido de la plantilla (`src/main/resources/mail/aviso-tramite.html`); también permite consultar un rechazo ya registrado. Los avisos son asíncronos y un fallo SMTP no revierte la decisión en Oracle. `POST /api/notificaciones` se mantiene como API de compatibilidad, sin formulario manual en el modal. Para configuración Brevo, cobertura y pruebas, consulta [`../NOTIFICACIONES.md`](../NOTIFICACIONES.md) y [`../PRUEBAS.md`](../PRUEBAS.md).
- **Logs técnicos y pruebas:** `SolicitudAdminService` registra con el estándar común (`SEGURIDAD.md` §6) las revisiones (`SOLICITUD_REVISADA`), decisiones y cambios de estado (`SOLICITUD_APROBADA`, `SOLICITUD_REAUTORIZADA`, `SOLICITUD_RECHAZADA`, `DEDUCCION_CANCELADA`, `DEDUCCION_APLICADA`), los rechazos de reglas de negocio y Oracle esperado (`OPERACION_RECHAZADA`, `ORACLE_RECHAZO`). `SolicitudAdminController` registra los accesos denegados (`ACCESO_ADMIN_DENEGADO`). Los fallos técnicos inesperados se propagan para que `GlobalExceptionHandler` los registre una sola vez con traza. Solo se registran identificadores necesarios y el administrador enmascarado, nunca comentarios, respuestas ni datos personales. Las operaciones autorizadas y no autorizadas se prueban en `SolicitudAdminControllerTest`.
## Decisiones y plantillas de correo del equipo 6

1. Abre el detalle de la solicitud.
2. Escribe una observación en **Comentario para el solicitante** si corresponde
   (hasta 500 caracteres simples, con validación del espacio UTF-8 de Oracle; obligatorio al rechazar).
3. Opcionalmente despliega **Vista previa del correo**. El selector permite
   consultar las plantillas y no modifica el estado.
4. Pulsa **Aceptar solicitud**, **Rechazar solicitud** o la acción disponible.
   Ese botón registra la decisión e inicia el envío automático, sin otro paso.

El aviso utiliza el correo del aspirante o estudiante asociado a la solicitud.
Una solicitud ya rechazada permite consultar su plantilla y último motivo desde
la misma vista previa. La consulta no envía un nuevo mensaje.
El éxito de la decisión confirma el cambio en Oracle; los registros SMTP y el
buzón de destino permiten verificar el envío y la recepción respectivamente.

La plantilla HTML está en
[src/main/resources/mail/aviso-tramite.html](../src/main/resources/mail/aviso-tramite.html).
El comentario opcional de Aplicado se envía en el correo. Su guardado en el
historial Oracle requiere ampliar el procedimiento correspondiente.

Para configurar el contenedor, integrar Oracle, comprobar los envíos y ejecutar
las pruebas, consulta la [guía de notificaciones del equipo 6](../NOTIFICACIONES.md).
