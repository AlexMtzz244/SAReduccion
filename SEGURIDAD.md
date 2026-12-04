# Seguridad e integración (SAReducción)

Mecanismos comunes de autenticación, autorización, CSRF, auditoría y logs de SAReducción. Todo vive en el paquete `com.itt.sareduccion.security` y en `modulo-compartido/`.

**Resumen para quien tiene prisa**

| Si necesitas… | Haz esto |
| --- | --- |
| Proteger un endpoint por rol | Publícalo bajo un prefijo reglado (`/api/admin/**`, `/api/estudiante/**`, `/api/aspirante/**`, `/api/solicitante/**`) o anota el controller con `@RequiereRol`. |
| Saber quién hace la petición | `SessionAttributes.principal(request.getSession(false))` |
| Llamar a la API desde JavaScript | `ITTSecurity.json('/api/...', { method: 'POST', body: {...} })` |
| Escribir en el log | `LOG.info("Solicitud {} aprobada", id)` con SLF4J; la correlación y el enmascarado son automáticos. |

---

## 1. Qué hace el backend en cada petición a `/api/**`

`AuthorizationInterceptor` se ejecuta antes que cualquier controller y aplica, en este orden:

1. **Sesión.** Si la ruta no es pública y no hay sesión autenticada responde `401`.
2. **CSRF.** En `POST`, `PUT`, `PATCH` y `DELETE` exige el token de la sesión en la cabecera `X-CSRF-TOKEN`; si falta o no coincide responde `403`.
3. **Rol.** Si la ruta exige un rol que la sesión no tiene responde `403` y lo registra en la auditoría.

Las únicas rutas públicas son las de autenticación (`/api/auth/...`). **Cualquier otra ruta bajo `/api/` exige sesión aunque no tenga regla de rol.**

Lo que el interceptor **no** hace: validar que un dato pertenezca a quien lo pide (por ejemplo, que la solicitud 25 sea del alumno en sesión). Esa regla sigue en el servicio de cada equipo, usando la identidad de la sesión y nunca un identificador enviado por el cliente.

### Respuesta uniforme de error

```json
{
  "error": "SESSION_EXPIRED",
  "message": "Su sesión expiró. Inicie sesión de nuevo.",
  "redirect": "/solicitante/login.html",
  "correlationId": "5b0c6c1e-..."
}
```

| HTTP | `error` | Significado |
| --- | --- | --- |
| 401 | `SESSION_EXPIRED` | La cookie de sesión ya no es válida (inactividad). |
| 401 | `NOT_AUTHENTICATED` | No se ha iniciado sesión. |
| 401 | `INVALID_CREDENTIALS` | Usuario, contraseña, ficha, CURP o perfil no válidos. |
| 401 | `OTP_INVALID` | Código temporal incorrecto o vencido (`restart: true` si hay que volver a iniciar). |
| 400 | `CAPTCHA_INVALID` | Captcha incorrecto, vencido o ya usado. |
| 403 | `CSRF_INVALID` | Falta el token CSRF o no corresponde a la sesión. |
| 403 | `ACCESS_DENIED` | La sesión no tiene el rol requerido. `redirect` apunta al panel de su rol. |
| 429 | `TOO_MANY_ATTEMPTS` | Bloqueo temporal; cabecera `Retry-After` y campo `retryAfterSeconds`. |
| 429 | `IP_BLOCKED` | La IP de origen está bloqueada para iniciar sesión por infracciones repetidas; `Retry-After` y `retryAfterSeconds`. |
| 403 | `IP_BLOCKED` | La IP de origen está en la lista de denegación (`SAR_IP_DENYLIST`). |
| 503 | `AUTH_UNAVAILABLE` | Oracle o el correo no están disponibles. |
| 500 | `INTERNAL_ERROR` | Error no controlado; el detalle queda en el log con el mismo `correlationId`. |

`error` es un código estable para el frontend y `message` el texto para la persona usuaria. Construye tus propios errores con `SecurityResponses.body(codigo, mensaje)` para mantener el formato.

---

## 2. Proteger endpoints nuevos

### Opción A: usar un prefijo ya reglado (recomendada)

| Prefijo | Roles permitidos |
| --- | --- |
| `/api/admin/**` | `ADMIN` |
| `/api/estudiante/**` | `STUDENT` |
| `/api/aspirante/**` | `APPLICANT` |
| `/api/solicitante/**` | `STUDENT`, `APPLICANT` |
| `/api/solicitudes/**`, `/api/convocatorias/**`, `/api/montos/**`, `/api/deducciones/**`, `/api/notificaciones/**` | `ADMIN` (endpoints administrativos existentes) |

```java
@RestController
@RequestMapping("/api/admin/reportes")   // ya queda restringido a ADMIN
public class ReporteController {

    @GetMapping
    public List<Reporte> listar(HttpServletRequest request) {
        SessionPrincipal principal = SessionAttributes.principal(request.getSession(false));
        return servicio.listar(principal.getIdentity());   // identidad de la sesión, no del cliente
    }
}
```

### Opción B: anotar el controller o el método

```java
@RestController
@RequestMapping("/api/notificaciones")
@RequiereRol(AuthRole.ADMIN)                       // toda la clase
public class NotificacionController {

    @GetMapping("/mias")
    @RequiereRol({AuthRole.STUDENT, AuthRole.APPLICANT})   // el método tiene prioridad
    public List<Aviso> mias(HttpServletRequest request) { ... }
}
```

### Opción C: regla por configuración

En `application.properties`, sin tocar código. Tiene prioridad sobre las reglas de la opción A:

```properties
sar.security.role-rules=/api/reportes/**=ADMIN;/api/formularios/**=ADMIN,STUDENT,APPLICANT
```

Prioridad: anotación del método, anotación de la clase, `sar.security.role-rules`, reglas de prefijo. Sin ninguna, basta con estar autenticado.

Ya no hace falta comprobar el rol ni el CSRF dentro de cada método; los controllers existentes que lo hacen siguen funcionando igual.

### Datos de la sesión

`SessionPrincipal` expone `getRole()` (`STUDENT`, `ADMIN`, `APPLICANT`), `getIdentity()` (número de control, id de administrador o ficha), `getUsername()` y, para aspirantes, `getPeriodo()` y `getAnio()`.

---

## 3. Consumir la API desde JavaScript

Incluye el cliente común antes del script de tu módulo:

```html
<link rel="stylesheet" href="/compartido/css/itt-security.css" />
<script src="/compartido/js/itt-security.js"></script>
```

```js
// GET
const solicitudes = await ITTSecurity.json('/api/solicitante/solicitudes');

// POST, PUT, PATCH, DELETE: el token CSRF se agrega solo
await ITTSecurity.json('/api/solicitante/solicitudes/25/retirar', { method: 'PUT', body: { motivo } });

// Errores de negocio: Error con .status, .code y .payload
try {
  await ITTSecurity.json('/api/admin/solicitudes/25/aprobar', { method: 'PUT', body: datos });
} catch (error) {
  if (error.status === 409) mostrar(error.message);
}
```

`ITTSecurity.fetch(url, opciones)` hace lo mismo pero devuelve el `Response` (útil para descargar archivos o enviar `FormData`).

Lo que resuelve por ti:

- **CSRF:** obtiene el token de `/api/auth/me`, lo envía en `X-CSRF-TOKEN` y, si el servidor responde `CSRF_INVALID`, lo renueva y reintenta una vez.
- **Sesión expirada (401):** muestra un aviso accesible y redirige al inicio de sesión que indica `redirect`.
- **Acceso denegado (403):** muestra el aviso con el mensaje del servidor.
- Pasa `{ sinAviso: true }` si prefieres manejar tú el 401/403.

Si tu módulo mantiene su propio envoltorio de `fetch`, lo mínimo es enviar la cabecera `X-CSRF-TOKEN` con el `csrfToken` de `GET /api/auth/me` en toda operación que modifique datos. En formularios HTML clásicos también se acepta el campo oculto `_csrf`.

### Proteger una pantalla

```js
document.addEventListener('DOMContentLoaded', async () => {
  const sesion = await ITTSecurity.protegerPagina(['STUDENT', 'APPLICANT']);
  if (!sesion) return;            // ya se redirigió
  iniciarPantalla(sesion);        // sesion.identity, sesion.role, sesion.home
});
```

Además activa el aviso de inactividad: un minuto antes de que la sesión expire muestra una advertencia y, al cumplirse el plazo, cierra la sesión.

### Navegación compartida

```html
<div data-itt-nav></div>
```

Dibuja una barra con las pantallas del rol en sesión como un grupo de botones unidos, la identidad y «Cerrar sesión». Cada botón es un enlace directo o abre un submenú; el botón de la sección actual queda resaltado. Es navegable con teclado (`Tab`, `Enter`, `Esc`).

- `ADMIN`: **Panel administrativo** (enlace) y **Convocatorias ▾** (submenú con *Administrar convocatorias*, *Crear o editar convocatoria* e *Historial de convocatorias*).
- `STUDENT` y `APPLICANT`: **Vistas ▾** con su panel y `/solicitante/formulario.html`.

Para agregar tus pantallas a la barra:

```js
// Botón directo
ITTSecurity.Navegacion.registrar('ADMIN', { titulo: 'Reportes', href: '/administrativo/reportes.html' });
// Opción dentro de un submenú existente (o nuevo) por su título
ITTSecurity.Navegacion.registrar('ADMIN', { titulo: 'Montos', href: '/administrativo/montos.html' }, 'Convocatorias');
```

La barra compartida y la protección de sesión ya están integradas en las pantallas protegidas de ambos módulos (`panel-estatus.html`, `panel-aspirante.html`, `formulario.html`, `panel-admin.html`, `convocatorias-admin.html`, `convocatorias-crear-editar.html` y `historial-convocatorias.html`). Para `STUDENT` y `APPLICANT` incluye su panel y `/solicitante/formulario.html`; para `ADMIN` incluye el panel administrativo y, en el submenú *Convocatorias*, las tres vistas de convocatorias. Los envoltorios HTTP de ambos módulos usan `ITTSecurity` para centralizar CSRF, reintento del token y avisos de autorización.

### Captcha

```html
<div id="mi-captcha" data-itt-captcha></div>
```

```js
const captcha = ITTSecurity.captchaDe('#mi-captcha');
enviar({ ...datos, captcha: captcha.valor() });
captcha.recargar();   // tras cada intento: el desafío es de un solo uso
```

Ofrece una imagen y, con «Usar pregunta accesible», una operación redactada en texto que un lector de pantalla puede leer.

---

## 4. Autenticación

| Endpoint | Uso |
| --- | --- |
| `GET /api/auth/me` | Estado de la sesión y token CSRF. Sin sesión responde `401` con `csrfToken`. |
| `GET /api/auth/captcha?tipo=imagen\|accesible` | Desafío nuevo. |
| `POST /api/auth/login` | Estudiante o administrador: `{username, password, captcha, perfil}` con `perfil` = `ESTUDIANTE` o `ADMINISTRADOR`. |
| `POST /api/auth/login/aspirante` | `{ficha, curp, captcha}`. Con OTP activo responde `202 {otpRequired: true, destino}`. |
| `POST /api/auth/login/aspirante/otp` | `{codigo}`. Completa el acceso del aspirante. |
| `POST /api/auth/login/aspirante/otp/reenviar` | Envía un código nuevo (una vez por minuto). |
| `POST /api/auth/logout` | Invalida la sesión y expira la cookie. |

Orden de controles en cada inicio de sesión: bloqueo por IP, límite de frecuencia por IP, CSRF, bloqueo temporal, captcha y, solo entonces, credenciales. Al autenticar se cambia el identificador de sesión (protección contra fijación de sesión).

**Sesión.** `HttpSession` con cookie `HttpOnly`, `SameSite=Lax` y `Secure` cuando `SESSION_COOKIE_SECURE=true`. Expira por inactividad (`SAR_SESSION_TIMEOUT`, 30 minutos por omisión). No hay JWT ni otro sistema de tokens.

**Intentos repetidos.** 5 fallos por usuario (perfil + identificador) o 20 por IP en 15 minutos producen un bloqueo temporal que se libera solo. Se configura con `sar.auth.max-attempts`, `sar.auth.max-attempts-per-origin` y `sar.auth.attempt-window-seconds`. El contador vive en memoria: se reinicia con el backend y no se comparte entre réplicas.

**Límite de frecuencia (rate limiting).** `LoginRateLimitFilter` limita por IP, con el algoritmo *token bucket* (`RequestRateLimiter`), todas las peticiones a los endpoints de autenticación, exitosas o no, antes de que lleguen al controller. Así se protege a Oracle (cada intento de login abre una validación de credenciales) y al generador de captcha frente a ráfagas automatizadas. Complementa a los intentos repetidos, que solo cuentan fallos.

| Grupo | Endpoints | Ráfaga | Ritmo sostenido |
| --- | --- | --- | --- |
| `login` | `POST /api/auth/login`, `/login/aspirante`, `/login/aspirante/otp`, `/login/aspirante/otp/reenviar` | 20 | 20 por minuto (1 cada 3 s) |
| `captcha` | `GET /api/auth/captcha` | 30 | 30 por minuto |

`/api/auth/me` y `/api/auth/logout` no se limitan. Criterio de los valores: una persona hace 1-3 peticiones de login por acceso, así que nunca alcanza el límite; la ráfaga de 20 permite que un grupo (por ejemplo, un laboratorio detrás de una misma IP con NAT) entre a la vez, y el ritmo de 1 cada 3 s vuelve inviable un ataque automatizado. El captcha tiene más margen porque la persona puede pedir una imagen nueva. Al rebasar el límite se responde `429 TOO_MANY_ATTEMPTS` con `Retry-After`, y se audita un `INTENTO_BLOQUEADO` por racha (no uno por petición rechazada). En IPv6 se agrupa por prefijo `/64`. Se configura con `sar.auth.rate-limit.*` y se puede desactivar con `SAR_RATE_LIMIT_ENABLED=false`; como el resto de contadores, vive en memoria.

**Bloqueo por IP.** `IpBlockService` y `IpBlockFilter` (antes del límite de frecuencia, así que una IP bloqueada no llega al controller) aplican dos mecanismos:

1. *Bloqueo automático escalonado.* Cada vez que una IP provoca un bloqueo temporal se le anota una infracción: al alcanzar los 20 fallos por IP de los intentos repetidos, o al rebasar el límite de frecuencia (una por racha). Se cuenta como máximo una infracción cada 5 minutos por IP. Con 3 infracciones en 24 horas la IP queda bloqueada para iniciar sesión (`429 IP_BLOCKED`): 1 hora la primera vez y el doble en cada reincidencia (2 h, 4 h, 8 h, 16 h) hasta un máximo de 24 horas. La reincidencia se olvida tras 7 días sin bloqueos. Cada bloqueo se audita como `INTENTO_BLOQUEADO` con la duración y el motivo.
2. *Listas estáticas* de IPs o rangos CIDR (IPv4 o IPv6) separados por coma. `SAR_IP_DENYLIST`: sin acceso a ninguna ruta de `/api/` (`403 IP_BLOCKED`, auditado como `ACCESO_DENEGADO` una vez cada 10 minutos por IP). `SAR_IP_ALLOWLIST`: nunca se bloquean automáticamente, aunque siguen sujetas al límite de frecuencia y a los bloqueos por usuario. Una entrada inválida detiene el arranque.

Criterio de los valores: el bloqueo automático solo actúa ante abuso sostenido; tres infracciones espaciadas al menos 5 minutos equivalen, como mínimo, a unos 60 fallos o a tres ráfagas automatizadas en un día, algo que el uso normal no produce. Para no afectar a quien comparte la IP (laboratorios o la red del campus con NAT), el bloqueo automático solo cubre el inicio de sesión y el captcha: las sesiones ya iniciadas desde esa IP siguen funcionando. Si todo el plantel sale a Internet por una misma IP, conviene añadirla a `SAR_IP_ALLOWLIST`. No existe desbloqueo manual: el bloqueo vence solo o se libera al reiniciar el backend. Parámetros en `sar.security.ip-block.*`; se desactiva con `SAR_IP_BLOCK_ENABLED=false`. Igual que los demás contadores, el estado vive en memoria.

### Código temporal de aspirantes (OTP)

Está implementado y desactivado por omisión en desarrollo (`SAR_OTP_ENABLED=false`). El perfil `prod` lo activa por defecto y el Compose de producción fuerza `SAR_OTP_ENABLED=true`. `com.itt.sareduccion.security.CorreoOtpDelivery` usa `JavaMailSender`; se requiere un SMTP configurado (si falla el envío, el acceso responde `503`). Para configurar correo y despliegue TLS, consulta [`NOTIFICACIONES.md`](NOTIFICACIONES.md).

Para probarlo sin servidor de correo, en `.env` define `SAR_OTP_ENABLED=true` y `SAR_OTP_LOG_CODE=true`; el código aparece en `docker compose logs backend` como `OTP-DEV`. No usar `SAR_OTP_LOG_CODE` fuera de desarrollo.

---

## 5. Auditoría en Oracle

`docker/init-db/05-auditoria-seguridad.sql` crea la tabla `SEG_AUDITORIA_ACCESOS` y el paquete `PKG_SEGURIDAD`. `registrar_evento` usa `PRAGMA AUTONOMOUS_TRANSACTION`: el evento se confirma aunque la transacción de negocio haga `ROLLBACK`, y nunca confirma la transacción de quien lo llama. La cuenta `SAR_BACKEND` solo tiene `EXECUTE` sobre el paquete; no puede leer ni modificar la bitácora.

Eventos: `LOGIN_EXITOSO`, `LOGIN_FALLIDO`, `LOGOUT`, `INTENTO_BLOQUEADO`, `SESION_EXPIRADA`, `CAPTCHA_FALLIDO`, `OTP_ENVIADO`, `OTP_FALLIDO`, `ACCESO_DENEGADO`.

El backend ya registra todos. Si tu módulo necesita auditar un evento de acceso:

```java
auditService.registrar(SecurityEvent.ACCESO_DENEGADO, principal.getIdentity(),
        principal.getRole().getPerfil(), request.getRemoteAddr(), "Solicitud ajena");
```

Nunca se guardan contraseñas, CURP, correos ni códigos.

**Instalación.** En una base nueva lo ejecuta `init-db.sh`. Sobre una base ya inicializada, sin borrar datos:

```bash
docker exec sareduccion-oracle bash /opt/sareduccion/init-db/aplicar-05-auditoria.sh
# con pruebas del paquete:
docker exec sareduccion-oracle bash /opt/sareduccion/init-db/aplicar-05-auditoria.sh --probar
```

Consulta (como `SA_REDUCCION`):

```sql
SELECT fecha_evento, evento, tipo_perfil, identificador_usuario, direccion_ip, detalle, correlation_id
  FROM SEG_AUDITORIA_ACCESOS ORDER BY fecha_evento DESC FETCH FIRST 20 ROWS ONLY;
```

Retención: `JOB_SEG_DEPURAR_AUDITORIA` (`DBMS_SCHEDULER`) ejecuta automáticamente `PRC_SEG_DEPURAR_AUDITORIA(365)` cada día a las 03:00 (borra lo anterior a 365 días; mínimo permitido 30). También puede invocarse manualmente como `SA_REDUCCION` con `EXEC PRC_SEG_DEPURAR_AUDITORIA(365)`.

---

## 6. Estándar de logs

**Formato.** Una línea por evento, en consola y en archivo:

```
2026-11-15T10:15:30.123-06:00 level=INFO  corr=5b0c6c1e-... ip=187.190.1.20 thread=http-nio-8080-exec-3 logger=c.i.s.service.SolicitudAdminService msg="Solicitud 25 aprobada"
```

**Cómo escribir.** Solo SLF4J, con parámetros (`{}`), nunca concatenando ni con `System.out`:

```java
private static final Logger LOG = LoggerFactory.getLogger(MiServicio.class);

LOG.info("Solicitud {} aprobada por {}", idSolicitud, idAdministrador);
LOG.warn("Convocatoria {} cerrada; solicitud rechazada", idConvocatoria);
LOG.error("No se pudo generar el reporte {}", idReporte, excepcion);   // la excepción va al final, sin {}
```

**Correlación.** `CorrelationIdFilter` asigna un identificador a cada petición, lo pone en el MDC (`corr=`) y lo devuelve en la cabecera `X-Correlation-ID` y en el campo `correlationId` de los errores. No hay que hacer nada para que aparezca en tus logs. Si lanzas trabajo en otro hilo, copia el contexto:

```java
Map<String, String> contexto = MDC.getCopyOfContextMap();
executor.submit(() -> {
    if (contexto != null) MDC.setContextMap(contexto);
    try { tarea(); } finally { MDC.clear(); }
});
```

**Errores de Oracle en formularios y servicios administrativos.** Los códigos conocidos se traducen a errores de negocio y se registran una sola vez como `WARN` con operación, código Oracle y tipo de respuesta; no se registra el texto interno de Oracle, datos personales ni respuestas del formulario. Los errores desconocidos se propagan sin registrarlos en los servicios y los registra una sola vez `GlobalExceptionHandler` como `ERROR` con su traza; la respuesta es genérica e incluye `correlationId` para facilitar el diagnóstico.

**Autenticación y OTP.** La indisponibilidad técnica al autenticar se registra una sola vez como `ERROR` con traza, y el endpoint responde `503` sin exponer el detalle. Un fallo de entrega OTP se propaga desde las capas de entrega sin registrarse allí; el controlador escribe un único `WARN` genérico, sin correo, código ni detalle SMTP.

**Notificaciones y auditoría.** Un fallo SMTP esperado al enviar una notificación se registra como un único `WARN`. Los fallos técnicos de consulta o de una tarea asíncrona de notificación, y los fallos al persistir auditoría de seguridad, se registran como un único `ERROR` con traza en la capa que los captura; estos caminos son intencionalmente no bloqueantes y no pasan por `GlobalExceptionHandler`.

**Capa responsable.** Los servicios registran una vez los rechazos de reglas de negocio y las traducciones Oracle; los controladores no vuelven a registrar esas mismas excepciones. El controlador registra solo validaciones que responde directamente antes de llamar al servicio (por ejemplo, un identificador inválido o un cuerpo requerido). Los fallos técnicos de peticiones síncronas se propagan al manejador global para su único `ERROR`; los trabajos asíncronos o no bloqueantes que capturan el error lo registran una sola vez en esa capa.

**Niveles.**

| Nivel | Cuándo |
| --- | --- |
| `ERROR` | Fallo que impide completar la operación y requiere atención (excepción no esperada, Oracle caído). |
| `WARN` | Anomalía recuperable o intento rechazado (regla de negocio violada, correo no enviado, acceso denegado). |
| `INFO` | Hitos de negocio y de sesión (solicitud creada, aprobada, inicio de sesión). Una línea por hito. |
| `DEBUG` | Diagnóstico de desarrollo. Solo se escribe con el perfil `dev`. |

**Errores.** Captura solo lo que puedas resolver. Lo demás déjalo propagar: `GlobalExceptionHandler` lo registra una vez con su traza y responde `500 INTERNAL_ERROR` sin exponer detalles. No registres y relances la misma excepción (sale duplicada).

**Datos sensibles.** El conversor `%mmsg` enmascara automáticamente contraseñas, tokens, CSRF, códigos, CURP y correos (`password=****`, `MOPA**************`, `j***@dominio.mx`). Aun así, no los pases al log: el enmascarado es una red de seguridad. Para identificadores usa `SensitiveDataMasker.identifier(numeroControl)` (`******81`). Nunca registres cuerpos completos de peticiones ni respuestas.

**Rotación y retención.** `logs/sareduccion.log` rota a diario y al llegar a 10 MB, comprimido; se conservan 30 días con un tope de 500 MB. El directorio se cambia con `SAR_LOG_DIR`.

---

## 7. Proxy, IP real, cookies y cabeceras

- **IP del cliente.** Nginx sobrescribe `X-Forwarded-For` y `X-Real-IP` con la IP de la conexión, de modo que el cliente no puede falsearlas. El backend (`server.forward-headers-strategy=native`) solo acepta esas cabeceras cuando la conexión viene de un proxy de confianza (`SAR_TRUSTED_PROXIES`; por omisión la red interna de Docker). En tu código usa siempre `request.getRemoteAddr()`; no leas `X-Forwarded-For` directamente.
- **Puertos directos.** El Compose de desarrollo publica Oracle y backend para facilitar pruebas locales. El Compose de producción (`docker-compose.smtp-production.yml`) elimina esos puertos: el único acceso público entra por Nginx.
- **Cabeceras.** La API responde con `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Content-Security-Policy: default-src 'none'`, `Cache-Control: no-store` y, por HTTPS, `Strict-Transport-Security`. Las páginas reciben de Nginx `nosniff`, `X-Frame-Options`, `Referrer-Policy` y una CSP que solo permite recursos propios y los CDN de fuentes e iconos en uso.
- **CSP de las páginas.** `docker/nginx/nginx.conf` aplica CSP estricta sin `'unsafe-inline'` en `script-src` ni `style-src`; todo código y estilo vive en archivos `.js`/`.css` externos con `addEventListener`.
- **HTTPS.** El Compose de producción usa `docker/nginx/nginx.prod.conf`: redirige HTTP a HTTPS, activa HSTS y monta el certificado TLS del despliegue. También fuerza `SESSION_COOKIE_SECURE=true`. El perfil `prod` habilita OTP y evita registrar sus códigos.

---

## 8. Pruebas

Las pruebas del Equipo 1 no necesitan Oracle:

```bash
docker run --rm -v "${PWD}:/app" -w /app maven:3.8.8-eclipse-temurin-8 mvn -B test "-Dtest=Security*Test"
```

| Clase | Cubre |
| --- | --- |
| `SecurityFlowTest` | CSRF en login y en operaciones de negocio, captcha (incorrecto, un solo uso, accesible), fijación de sesión, logout, sesión expirada, autorización por rol y por anotación, bloqueo por usuario y por IP, límite de frecuencia de login y captcha, bloqueo automático de IP y lista de denegación, OTP de aspirantes, cabeceras y correlación. |
| `SecurityUnitTest` | Limitador de intentos, limitador de frecuencia, clave de IP, bloqueo escalonado por IP, rangos CIDR, captcha, enmascarado de logs, reglas de rol y OTP. |

Las pruebas `*IntegrationTest` existentes siguen requiriendo Oracle levantado y sus variables de entorno.

---

## Documentación relacionada

- [Revisión de seguridad e integridad](REVISION-SEGURIDAD.md)
- [Arquitectura técnica](ARQUITECTURA.md)
- [Base de datos](BASE_DE_DATOS.md)
- [Notificaciones por correo](NOTIFICACIONES.md)
- [Guía de pruebas](PRUEBAS.md)
