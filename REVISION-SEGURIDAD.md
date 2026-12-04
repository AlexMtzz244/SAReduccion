# Revisión de seguridad e integridad

## 1. Alcance y método

El 4 de diciembre de 2026 se revisó el código de `dev` en el commit `257a20f`, base de `revision-seguridad`. Se siguieron las rutas desde el controlador hasta Oracle para verificar la identidad de sesión, el rol y el acceso a cada objeto. También se revisaron los logs, la auditoría y los procedimientos y disparadores que insertan o modifican datos. Las correcciones se contrastaron con el diff y con los registros de pruebas de la rama.

## 2. Autorización por objeto (IDOR/BOLA)

Las rutas de la tabla son relativas a `/api`. Oracle identifica al estudiante por número de control y al aspirante por ficha, periodo y año. Las operaciones que modifican datos también requieren el token CSRF de la sesión.

| Ruta o recurso | Control |
| --- | --- |
| `GET /solicitante/perfil`, `/solicitante/convocatorias`, `/solicitante/solicitudes` y `/solicitante/solicitudes/{id}` | La identidad sale de la sesión. Oracle acota las solicitudes al propietario y Java busca el ID del detalle dentro de ese conjunto. Las convocatorias de aspirante se acotan por periodo y año. |
| `GET /solicitante/formulario` y `POST /solicitante/solicitudes` | El servidor verifica la convocatoria y el tipo habilitados, resuelve el formulario y asigna el propietario desde la sesión. Oracle revalida la combinación y el plazo. |
| `GET /solicitante/solicitudes/{id}/respuestas` y `GET` o `PUT /solicitante/solicitudes/{id}/reenvio` | Oracle exige ID y propietario para leer. Al reenviar, vuelve a verificar la propiedad bajo `FOR UPDATE`. |
| `PUT /solicitante/solicitudes/{id}/retirar` y `PUT /solicitante/solicitudes/{id}/descargar-pdf` | Java busca la solicitud entre las propias. Oracle vuelve a comprobar la propiedad bajo `FOR UPDATE` y valida estado y plazo. |
| `GET /solicitudes`, `/solicitudes/estadisticas`, `/solicitudes/{id}`, `/montos` y `/deducciones` | Rol `ADMIN` con alcance global. El detalle se acota por ID. |
| `PUT /solicitudes/{id}/aprobar` o `/rechazar` y `PUT /deducciones/{id}/cancelar` o `/aplicar` | Rol `ADMIN`. El actor sale de la sesión. Oracle valida al administrador y bloquea el objeto antes de actualizarlo. |
| `/admin/convocatorias`, detalle, edición, baja e historiales | Rol `ADMIN`. Oracle valida al actor. El detalle y ambos historiales se acotan por convocatoria. |
| `POST /notificaciones` | Rol `ADMIN`. Oracle obtiene el destinatario a partir de la solicitud indicada. |

La revisión no encontró IDOR/BOLA entre solicitantes en las rutas examinadas. El permiso para aplicar una deducción propia desde la descarga simulada sigue pendiente.

## 3. Hallazgos y correcciones

| Hallazgo | Riesgo | Corrección | Archivo | Prueba que lo cubre |
| --- | --- | --- | --- | --- |
| El botón Guardar quedaba bloqueado y el alta podía recortar montos. | El alta podía guardar un importe distinto del capturado o dejar la pantalla bloqueada. | Se restauró el botón al terminar el guardado, conservando el bloqueo tras un 401/403. Se validan el rango y los dos decimales antes de enviar. | [convocatorias-crear-editar.js](modulo-administrativo/js/convocatorias-crear-editar.js) | `panel-admin.test.js`, guardado, monto límite y rechazo sin POST. |
| El historial de convocatorias fallaba al cargar. | El personal no podía consultar los cambios. | Se cargó el formateador de fechas antes del historial y se corrigieron los filtros y el botón de detalle. | [historial-convocatorias.html](modulo-administrativo/historial-convocatorias.html), [historial-convocatorias.js](modulo-administrativo/js/historial-convocatorias.js) | `panel-admin.test.js`, historial, filtro de fecha y detalle. |
| El contador conservaba el valor de la solicitud anterior. | El texto visible y su contador eran inconsistentes. | Se reinicia a `0 / 500` al cambiar de solicitud. | [app.js](modulo-administrativo/js/app.js) | `panel-admin.test.js`, cambio de solicitud. |
| La plantilla `.env.example` usaba comentarios en línea. | Un comentario podía interpretarse como parte del valor y afectar el arranque. | Se movieron a líneas propias. El lector de listas IP ignora entradas vacías o que empiezan con `#`. | [.env.example](.env.example), `IpAddresses.java` | `SecurityUnitTest` cubre el lector. La plantilla se verificó en el diff. |
| Los caracteres CR/LF podían pasar a logs y auditoría. | Se podían generar líneas espurias o exponer datos de una excepción. | Se neutralizan caracteres de control y se registra únicamente la clase de la excepción. | `SensitiveDataMasker.java`, `MaskingMessageConverter.java`, `CorrelationIdFilter.java`, `SecurityAuditService.java`, [logback-spring.xml](src/main/resources/logback-spring.xml) | `SecurityUnitTest` y `SecurityAuditServiceTest`, caracteres de control y clase de excepción. |
| Faltaban eventos por CSRF inválido y perfil inválido. El rechazo por rol guardaba la ruta concreta. | Los rechazos quedaban incompletos o incluían valores de la ruta. | CSRF genera `ACCESO_DENEGADO` y perfil inválido genera `LOGIN_FALLIDO`, con motivos fijos. El rechazo por rol guarda la plantilla de ruta. | `AuthorizationInterceptor.java`, `AuthController.java` | `SecurityFlowTest`, CSRF, perfil y plantilla. `AuthenticationIntegrationTest`, logout con y sin CSRF. |
| Los comentarios administrativos podían superar 500 bytes. | Oracle podía rechazar la escritura y la API devolver un 500. | Aprobar, rechazar, cancelar y aplicar validan 500 bytes en UTF-8 y devuelven 400 antes de llamar al repositorio. | `SolicitudAdminService.java`, `SolicitudAdminController.java` | `SolicitudAdminServiceTest` y `SolicitudAdminControllerTest`, límite exacto, exceso y HTTP 400. |
| Oracle aceptaba una cuota de otro origen al autorizar. | Se podía calcular el descuento sobre una cuota incorrecta. | Inscripción para aspirantes y reinscripción para estudiantes. Una cuota incompatible produce `-20876`. | [05-crear-paquetes-permisos.sql](docker/init-db/05-crear-paquetes-permisos.sql) | PL/SQL reglas de negocio, casos 8 previo y 14b. |
| `aplicar_propia` conservaba el descuento autorizado. | El saldo final podía quedar desactualizado. | Usa el cálculo compartido con la aplicación administrativa, toma el descuento oficial vigente y verifica que no supere la cuota. | `05-crear-paquetes-permisos.sql` | PL/SQL, caso 10 propia, recálculo y conservación de estado ante descuento inválido. |
| La extracción del JSON podía convertir campos inválidos en nulos. | Se podían guardar respuestas incompletas. | Se conserva la validación de JSON estricto y se exige que los campos presentes sean convertibles. Se rechazan respuestas y motivos de rechazo compuestos solo por espacios en blanco. | `05-crear-paquetes-permisos.sql`, [02-crear-estructura.sql](docker/init-db/02-crear-estructura.sql) | PL/SQL, casos 3a, 5c y 5d, obligatoriedad, texto no escalar y respuesta en blanco. |
| La edición podía ignorar fechas o montos nulos. Algunos montos se redondeaban al guardar. | Una operación inválida podía aparentar éxito o dejar un movimiento sin cambio. | Se rechazan los nulos antes de comparar y se valida rango y escala de los montos oficiales. | `05-crear-paquetes-permisos.sql` | PL/SQL, casos 10 previo y 13c. Los casos 12b, 12c y 13b verifican fechas fuera del periodo, traslape y baja con fechas válidas. |
| Faltaban restricciones en perfiles e historiales. | Podían entrar identificadores mal formados, fechas desordenadas o descuentos superiores al pago. | Se reforzaron los `CHECK` de ficha, CURP, correo administrativo, orden de fechas anteriores y nuevas y tope del descuento en el historial. | `02-crear-estructura.sql` | Revisión del DDL y ejecución con datos iniciales. Sin casos negativos específicos para esos `CHECK`. |
| El alta directa admitía un estado distinto de `PENDIENTE`. | Se podía iniciar una solicitud fuera del flujo. | El disparador exige `PENDIENTE` al insertar (`-20008`). | `02-crear-estructura.sql` | PL/SQL, caso 1 previo. |
| El historial de montos podía reescribirse. | Se perdía evidencia de cambios. | Se bloquea su actualización o borrado (`-20076`), con excepción del borrado durante la baja administrativa. | `05-crear-paquetes-permisos.sql` | PL/SQL, casos 11c y 13c. |
| La clave de configuración de montos se podía cambiar. | Un monto podía trasladarse a otra convocatoria o tipo de solicitud. | Se bloquea el cambio de `(id_convocatoria, id_tipo_solicitud)` (`-20077`). | `05-crear-paquetes-permisos.sql` | Revisión del disparador. Sin caso dedicado. |
| Auditoría aceptaba IP de formato inválido. | El origen registrado podía ser engañoso. | Se validan IPv4 e IPv6. Una IP inválida se guarda como `NULL` y se conserva el evento. | [05-auditoria-seguridad.sql](docker/init-db/05-auditoria-seguridad.sql) | [Pruebas de auditoría](docker/init-db/pruebas/07-auditoria-seguridad-test.sql), IPv4, IPv6 e IP inválidas. |

## 4. Trazas de excepción

Consola y archivo registran la clase de la excepción. Se retiraron el mensaje y la traza porque podían contener datos sensibles o introducir saltos de línea en el log. Para recuperar la traza durante una depuración local, sustituir temporalmente `%nopex%n` por `%n%ex` en `SAR_PATTERN` de `logback-spring.xml`, reiniciar la aplicación y restaurar el patrón al terminar.

## 5. Decisiones pendientes del equipo

- **Descarga de PDF (riesgo alto).** `descargar-pdf` todavía permite al solicitante marcar su deducción como `APLICADO` y atribuye el movimiento al administrador que autorizó. Falta reservar esa transición al rol `ADMIN`, como pide RF-70.
- **Baja de convocatorias.** Eliminar una convocatoria sin solicitudes borra sus historiales de fechas y montos. Falta definir cómo conservarlos conforme a RNF-22.
- **Código OTP en logs.** Reservar `SAR_OTP_LOG_CODE` para desarrollo y mantenerlo desactivado en producción.
- **Datos iniciales.** La convocatoria `900002` está etiquetada como `2/2026` y calcula sus fechas a partir del día de instalación. En la corrida de diciembre quedó con fechas de noviembre de 2026 a enero de 2027. Falta alinear la etiqueta y las fechas con el periodo académico.
- **Claves foráneas compuestas.** Falta reforzar la correspondencia entre convocatoria y tipo en las solicitudes y entre solicitud y convocatoria en las deducciones.
- **Aviso manual y baja.** Por ahora se registran solo en el log técnico, con actor enmascarado. Falta definir eventos en el catálogo de auditoría de Oracle.
- **Volúmenes Oracle existentes.** Falta una migración del esquema y los paquetes. El init solo se ejecuta con volumen vacío. Para recrear una base de desarrollo descartable se usa `docker compose down -v` y después se levanta el entorno. Ese comando elimina los volúmenes del proyecto y sus datos.

## 6. Resultados de pruebas

Registros del 4 de diciembre de 2026, con la base de desarrollo recreada. La guía conserva las corridas anteriores para referencia. [PRUEBAS.md](PRUEBAS.md)

| Suite | Resultado |
| --- | --- |
| PL/SQL, reglas de negocio | 40/40 |
| PL/SQL, auditoría | 9/9 |
| JavaScript | 151/151 (formulario 64, solicitante 23, administración 64) |
| Java, unitarias | 142/142 |
| Java, integración | 18 casos, 17 correctos y 1 omitido por diseño. `EstudianteRepositoryIntegrationTest` requiere `SAR_JDBC_TEST_NUMERO_CONTROL`. |
| E2E | 22/22 |

## 7. Códigos de error nuevos

| Código Oracle (SQLCODE) | Motivo |
| --- | --- |
| `-20876` | La cuota base es incompatible con el origen de la solicitud. |
| `-20008` | La solicitud debe iniciar en `PENDIENTE`. |
| `-20076` | El historial de montos es inmutable, salvo el borrado durante la baja administrativa. |
| `-20077` | La clave de configuración de montos es inmutable. |
