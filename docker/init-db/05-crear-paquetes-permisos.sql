-- ============================================================================
-- SAReduccion | 05-crear-paquetes-permisos.sql | Oracle XE 21c / XEPDB1
-- Requiere: 01, 02-crear-estructura.sql, 03 y 04.
-- API de operaciones atomicas; el cliente controla COMMIT/ROLLBACK.
-- Las operaciones realizan SAVEPOINT y ROLLBACK TO SAVEPOINT ante errores.
-- IMPORTANTE: la cuenta SAR_BACKEND debe derivar los identificadores del
-- usuario de una sesion autenticada. Estos parametros NO autentican por si solos.
-- Formato de respuestas: JSON array de objetos:
--   [{"id_pregunta":1,"id_opcion":null,"texto_respuesta":"texto"},...]
-- El arreglo debe contener una respuesta por cada pregunta obligatoria.
-- La validacion de propiedad en Oracle no reemplaza la autenticacion del backend.
-- Incluye PKG_FORMULARIO para el formulario dinamico y el envio inicial.
-- ============================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET VERIFY OFF
SET SQLBLANKLINES ON
WHENEVER OSERROR EXIT FAILURE
WHENEVER SQLERROR EXIT SQL.SQLCODE
PROMPT ===== VALIDACION DEL ESQUEMA =====
BEGIN
 IF SYS_CONTEXT('USERENV','SESSION_USER') <> 'SA_REDUCCION' OR
    SYS_CONTEXT('USERENV','CON_NAME') <> 'XEPDB1' THEN
   RAISE_APPLICATION_ERROR(-20801,'Ejecutar como SA_REDUCCION en XEPDB1');
 END IF;
END;
/

-- ============================================================================
-- PAQUETE INTERNO COMPARTIDO. SIN GRANT A SAR_BACKEND.
-- Encapsula reglas de solicitudes para estudiantes y aspirantes.
-- ============================================================================
CREATE OR REPLACE PACKAGE PKG_SOLICITUDES_CORE AUTHID DEFINER AS
 PROCEDURE validar_estudiante(p_control VARCHAR2);
 PROCEDURE validar_aspirante_identidad(p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER);
 PROCEDURE validar_administrador(p_admin VARCHAR2);
 PROCEDURE validar_convocatoria_formulario(p_conv NUMBER,p_tipo NUMBER,p_form NUMBER);
 PROCEDURE guardar_respuestas_completas(p_solicitud NUMBER,p_form NUMBER,p_respuestas CLOB);
 PROCEDURE registrar_solicitud(p_solicitud NUMBER,p_admin VARCHAR2 DEFAULT NULL,p_comentario VARCHAR2 DEFAULT NULL);
 PROCEDURE registrar_deduccion(p_deduccion NUMBER,p_admin VARCHAR2);
 PROCEDURE crear(p_control VARCHAR2,p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER,
   p_conv NUMBER,p_tipo NUMBER,p_form NUMBER,p_respuestas CLOB,p_id OUT NUMBER);
 PROCEDURE retirar(p_solicitud NUMBER,p_control VARCHAR2,p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER);
 PROCEDURE reenviar(p_solicitud NUMBER,p_control VARCHAR2,p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER,
   p_tipo NUMBER,p_form NUMBER,p_respuestas CLOB);
 PROCEDURE obtener_montos(p_conv NUMBER,p_tipo NUMBER,p_mi NUMBER,p_mr NUMBER,
  p_pago OUT NUMBER,p_descuento OUT NUMBER,p_final OUT NUMBER);
 -- TEMPORAL (prueba de PDF): el solicitante aplica su propia deduccion autorizada.
 PROCEDURE aplicar_propia(p_solicitud NUMBER,p_control VARCHAR2,p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER);
 -- Consultas del panel del solicitante (equipo 3). Exactamente uno de
 -- p_control o p_ficha llega informado; los cursores solo devuelven
 -- registros de ese solicitante.
 PROCEDURE abrir_solicitudes(p_control VARCHAR2,p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER,
   p_resultado OUT SYS_REFCURSOR);
 PROCEDURE abrir_historial(p_control VARCHAR2,p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER,
   p_resultado OUT SYS_REFCURSOR);
 PROCEDURE abrir_convocatorias(p_control VARCHAR2,p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER,
   p_resultado OUT SYS_REFCURSOR);
END PKG_SOLICITUDES_CORE;
/
CREATE OR REPLACE PACKAGE BODY PKG_SOLICITUDES_CORE AS
 PROCEDURE validar_estudiante(p_control VARCHAR2) IS n NUMBER;
 BEGIN
  SELECT COUNT(*) INTO n FROM Estudiantes WHERE numero_control=p_control;
  IF n<>1 THEN RAISE_APPLICATION_ERROR(-20810,'Estudiante no registrado'); END IF;
 END;
 PROCEDURE validar_aspirante_identidad(p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER) IS n NUMBER;
 BEGIN
  SELECT COUNT(*) INTO n FROM Aspirantes WHERE ficha=p_ficha AND periodo=p_periodo AND anio=p_anio;
  IF n<>1 THEN RAISE_APPLICATION_ERROR(-20841,'Aspirante no registrado en el periodo indicado'); END IF;
 END;
 PROCEDURE validar_administrador(p_admin VARCHAR2) IS n NUMBER;
 BEGIN
  SELECT COUNT(*) INTO n FROM Administradores WHERE id_administrador=p_admin;
  IF n<>1 THEN RAISE_APPLICATION_ERROR(-20820,'Administrador no registrado'); END IF;
 END;
 PROCEDURE validar_convocatoria_formulario(p_conv NUMBER,p_tipo NUMBER,p_form NUMBER) IS n NUMBER;
 BEGIN
  SELECT COUNT(*) INTO n
  FROM Convocatorias c JOIN Convocatorias_TipoSolicitudes ct ON ct.id_convocatoria=c.id_convocatoria
   JOIN Formularios f ON f.id_tipo_solicitud=ct.id_tipo_solicitud
  WHERE c.id_convocatoria=p_conv AND ct.id_tipo_solicitud=p_tipo AND f.id_formulario=p_form
    AND TRUNC(SYSDATE) BETWEEN TRUNC(c.fecha_inicio_solicitudes) AND TRUNC(c.fecha_fin_solicitudes);
  IF n<>1 THEN RAISE_APPLICATION_ERROR(-20812,'Convocatoria, tipo o formulario fuera de plazo'); END IF;
 END;
 PROCEDURE guardar_respuestas_completas(p_solicitud NUMBER,p_form NUMBER,p_respuestas CLOB) IS
  n NUMBER;
 BEGIN
  IF p_respuestas IS NULL THEN
   RAISE_APPLICATION_ERROR(-20850,'Respuestas deben ser JSON valido');
  END IF;
  SELECT COUNT(*) INTO n FROM dual WHERE p_respuestas IS JSON STRICT;
  IF n<>1 THEN RAISE_APPLICATION_ERROR(-20850,'Respuestas deben ser JSON valido'); END IF;
  -- Validar que el documento raiz sea arreglo, no objeto.
  IF NOT REGEXP_LIKE(DBMS_LOB.SUBSTR(p_respuestas,4000,1),'^[[:space:]]*\[') THEN
   RAISE_APPLICATION_ERROR(-20851,'Respuestas deben ser un arreglo JSON');
  END IF;
  SELECT COUNT(*) INTO n FROM JSON_TABLE(p_respuestas,'$[*]'
    COLUMNS (id_pregunta NUMBER PATH '$.id_pregunta' ERROR ON ERROR));
  IF n=0 THEN
   SELECT COUNT(*) INTO n FROM Formulario_Preguntas fp JOIN Preguntas p ON p.id_pregunta=fp.id_pregunta
    WHERE fp.id_formulario=p_form AND p.obligatoria='S';
   IF n>0 THEN RAISE_APPLICATION_ERROR(-20852,'Faltan preguntas obligatorias'); END IF;
  END IF;
  -- Rechaza ids duplicados, nulos y preguntas ajenas al formulario.
  SELECT COUNT(*) INTO n FROM (
   SELECT j.id_pregunta FROM JSON_TABLE(p_respuestas,'$[*]'
     COLUMNS (id_pregunta NUMBER PATH '$.id_pregunta' ERROR ON ERROR NULL ON EMPTY)) j
   GROUP BY j.id_pregunta HAVING COUNT(*)>1 OR j.id_pregunta IS NULL
  );
  IF n>0 THEN RAISE_APPLICATION_ERROR(-20853,'Preguntas repetidas o sin identificador'); END IF;
  SELECT COUNT(*) INTO n FROM JSON_TABLE(p_respuestas,'$[*]'
    COLUMNS (id_pregunta NUMBER PATH '$.id_pregunta' ERROR ON ERROR NULL ON EMPTY)) j
   WHERE NOT EXISTS (SELECT 1 FROM Formulario_Preguntas fp
                     WHERE fp.id_formulario=p_form AND fp.id_pregunta=j.id_pregunta);
  IF n>0 THEN RAISE_APPLICATION_ERROR(-20854,'Respuesta a pregunta ajena al formulario'); END IF;
  SELECT COUNT(*) INTO n FROM Formulario_Preguntas fp JOIN Preguntas p ON p.id_pregunta=fp.id_pregunta
   WHERE fp.id_formulario=p_form AND p.obligatoria='S'
    AND NOT EXISTS (SELECT 1 FROM JSON_TABLE(p_respuestas,'$[*]'
      COLUMNS (id_pregunta NUMBER PATH '$.id_pregunta')) j WHERE j.id_pregunta=p.id_pregunta);
  IF n>0 THEN RAISE_APPLICATION_ERROR(-20855,'No se respondieron todas las preguntas obligatorias'); END IF;
  -- El formato y la coherencia de cada respuesta (tipo de pregunta, opcion y
  -- especificacion) los valida trg_respuestas_validacion al insertar. Las
  -- respuestas previas se sustituyen dentro de la misma transaccion.
  DELETE FROM Respuestas WHERE id_solicitud=p_solicitud;
  INSERT INTO Respuestas(id_respuesta,id_solicitud,id_pregunta,id_opcion,texto_respuesta)
  SELECT seq_respuestas.NEXTVAL,p_solicitud,j.id_pregunta,j.id_opcion,j.texto_respuesta
  FROM JSON_TABLE(p_respuestas,'$[*]'
    COLUMNS (id_pregunta NUMBER PATH '$.id_pregunta' ERROR ON ERROR,
             id_opcion NUMBER PATH '$.id_opcion' ERROR ON ERROR NULL ON EMPTY,
             texto_respuesta VARCHAR2(4000) PATH '$.texto_respuesta' ERROR ON ERROR NULL ON EMPTY)) j;
 END;
 PROCEDURE registrar_solicitud(p_solicitud NUMBER,p_admin VARCHAR2 DEFAULT NULL,p_comentario VARCHAR2 DEFAULT NULL) IS
  s Solicitudes%ROWTYPE;
 BEGIN
  SELECT * INTO s FROM Solicitudes WHERE id_solicitud=p_solicitud;
  INSERT INTO Historial_Solicitudes(id_historial,id_solicitud,id_estatus,id_tipo_solicitud,id_administrador,comentario)
  VALUES(seq_historial_solicitudes.NEXTVAL,p_solicitud,s.id_estatus_solicitud,s.id_tipo_solicitud,p_admin,p_comentario);
 END;
 PROCEDURE registrar_deduccion(p_deduccion NUMBER,p_admin VARCHAR2) IS
  d Deducciones_autorizadas%ROWTYPE;
 BEGIN
  SELECT * INTO d FROM Deducciones_autorizadas WHERE id_deduccion_autorizada=p_deduccion;
  INSERT INTO Historial_Deducciones(id_historial_deduccion,id_deduccion_autorizada,id_estatus,
    id_administrador,id_tipo_solicitud,monto_pago,monto_deduccion,monto_final)
  VALUES(seq_historial_deducciones.NEXTVAL,p_deduccion,d.estatus_deduccion,p_admin,
    d.id_tipo_solicitud,d.monto_pago,d.monto_deduccion,d.monto_final);
 END;
 PROCEDURE crear(p_control VARCHAR2,p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER,
   p_conv NUMBER,p_tipo NUMBER,p_form NUMBER,p_respuestas CLOB,p_id OUT NUMBER) IS
  v_per NUMBER;v_anio NUMBER;
 BEGIN
  SAVEPOINT sp_crear_solicitud;
  IF (p_control IS NULL AND p_ficha IS NULL) OR (p_control IS NOT NULL AND p_ficha IS NOT NULL) THEN
   RAISE_APPLICATION_ERROR(-20856,'Origen de solicitud invalido');
  END IF;
  IF p_control IS NOT NULL THEN validar_estudiante(p_control);
  ELSE
   validar_aspirante_identidad(p_ficha,p_periodo,p_anio);
   SELECT id_periodo,anio INTO v_per,v_anio FROM Convocatorias WHERE id_convocatoria=p_conv;
   IF p_periodo<>v_per OR p_anio<>v_anio THEN RAISE_APPLICATION_ERROR(-20857,'Aspirante de otro periodo'); END IF;
  END IF;
  validar_convocatoria_formulario(p_conv,p_tipo,p_form);
  SELECT seq_solicitudes.NEXTVAL INTO p_id FROM dual;
  INSERT INTO Solicitudes(id_solicitud,id_estatus_solicitud,id_convocatoria,num_control,ficha,periodo,anio,id_tipo_solicitud,id_formulario)
  VALUES(p_id,1,p_conv,p_control,p_ficha,p_periodo,p_anio,p_tipo,p_form);
  guardar_respuestas_completas(p_id,p_form,p_respuestas);
 EXCEPTION WHEN OTHERS THEN ROLLBACK TO sp_crear_solicitud; RAISE;
 END;
 PROCEDURE retirar(p_solicitud NUMBER,p_control VARCHAR2,p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER) IS
  s Solicitudes%ROWTYPE;v_fin DATE;
 BEGIN
  SAVEPOINT sp_retirar_solicitud;
  SELECT * INTO s FROM Solicitudes WHERE id_solicitud=p_solicitud FOR UPDATE;
  IF NOT ((p_control IS NOT NULL AND s.num_control=p_control AND s.ficha IS NULL)
    OR (p_ficha IS NOT NULL AND s.num_control IS NULL AND s.ficha=p_ficha AND s.periodo=p_periodo AND s.anio=p_anio)) THEN
   RAISE_APPLICATION_ERROR(-20858,'Solicitud ajena');
  END IF;
  IF s.id_estatus_solicitud<>1 THEN RAISE_APPLICATION_ERROR(-20859,'Solo se retiran solicitudes pendientes'); END IF;
  SELECT fecha_fin_solicitudes INTO v_fin FROM Convocatorias WHERE id_convocatoria=s.id_convocatoria;
  IF TRUNC(SYSDATE)>TRUNC(v_fin) THEN RAISE_APPLICATION_ERROR(-20860,'Plazo de retiro cerrado'); END IF;
  UPDATE Solicitudes SET id_estatus_solicitud=6 WHERE id_solicitud=p_solicitud;
  registrar_solicitud(p_solicitud);
 EXCEPTION WHEN OTHERS THEN ROLLBACK TO sp_retirar_solicitud; RAISE;
 END;
 PROCEDURE reenviar(p_solicitud NUMBER,p_control VARCHAR2,p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER,
   p_tipo NUMBER,p_form NUMBER,p_respuestas CLOB) IS
  s Solicitudes%ROWTYPE;
 BEGIN
  SAVEPOINT sp_reenviar_solicitud;
  SELECT * INTO s FROM Solicitudes WHERE id_solicitud=p_solicitud FOR UPDATE;
  IF NOT ((p_control IS NOT NULL AND s.num_control=p_control AND s.ficha IS NULL)
    OR (p_ficha IS NOT NULL AND s.num_control IS NULL AND s.ficha=p_ficha AND s.periodo=p_periodo AND s.anio=p_anio)) THEN
   RAISE_APPLICATION_ERROR(-20861,'Solicitud ajena');
  END IF;
  IF s.id_estatus_solicitud NOT IN (3,4,6) THEN
   RAISE_APPLICATION_ERROR(-20862,'Solo se reenvian solicitudes retiradas, rechazadas o canceladas');
  END IF;
  validar_convocatoria_formulario(s.id_convocatoria,p_tipo,p_form);
  -- El reenvio puede cambiar el formulario, asi que se descartan las respuestas
  -- del formulario anterior antes de insertar las nuevas.
  DELETE FROM Respuestas WHERE id_solicitud=p_solicitud;
  UPDATE Solicitudes SET id_estatus_solicitud=1,id_tipo_solicitud=p_tipo,id_formulario=p_form
   WHERE id_solicitud=p_solicitud;
  guardar_respuestas_completas(p_solicitud,p_form,p_respuestas);
  registrar_solicitud(p_solicitud);
 EXCEPTION WHEN OTHERS THEN ROLLBACK TO sp_reenviar_solicitud; RAISE;
 END;
 PROCEDURE obtener_montos(p_conv NUMBER,p_tipo NUMBER,p_mi NUMBER,p_mr NUMBER,
  p_pago OUT NUMBER,p_descuento OUT NUMBER,p_final OUT NUMBER) IS
 BEGIN
  IF (p_mi IS NULL AND p_mr IS NULL) OR (p_mi IS NOT NULL AND p_mr IS NOT NULL) THEN
   RAISE_APPLICATION_ERROR(-20871,'Indicar exactamente un monto base');
  END IF;
  IF p_mi IS NOT NULL THEN
   SELECT monto_pago INTO p_pago FROM Monto_Inscripciones WHERE id_monto_inscripcion=p_mi;
  ELSE
   SELECT monto_pago INTO p_pago FROM Monto_Reinscripciones WHERE id_monto_reinscripcion=p_mr;
  END IF;
  SELECT monto_deduccion INTO p_descuento FROM Convocatorias_TipoSolicitudes
   WHERE id_convocatoria=p_conv AND id_tipo_solicitud=p_tipo;
  IF p_descuento>p_pago THEN RAISE_APPLICATION_ERROR(-20872,'Deduccion mayor que monto base'); END IF;
  p_final:=p_pago-p_descuento;
 END;
 -- TEMPORAL (prueba de PDF). Quitar junto con el boton cuando se valide.
 -- Los CHECK chk_historial_administrador y chk_hd_administrador exigen un
 -- administrador en los movimientos de estatus 5: se atribuye al que autorizo.
 PROCEDURE aplicar_propia(p_solicitud NUMBER,p_control VARCHAR2,p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER) IS
  s Solicitudes%ROWTYPE;d Deducciones_autorizadas%ROWTYPE;v_lim DATE;
  v_pago NUMBER;v_desc NUMBER;v_final NUMBER;
 BEGIN
  SAVEPOINT sp_aplicar_propia;
  SELECT * INTO s FROM Solicitudes WHERE id_solicitud=p_solicitud FOR UPDATE;
  IF NOT ((p_control IS NOT NULL AND s.num_control=p_control AND s.ficha IS NULL)
    OR (p_ficha IS NOT NULL AND s.num_control IS NULL AND s.ficha=p_ficha AND s.periodo=p_periodo AND s.anio=p_anio)) THEN
   RAISE_APPLICATION_ERROR(-20863,'Solicitud ajena');
  END IF;
  BEGIN
   SELECT * INTO d FROM Deducciones_autorizadas WHERE id_solicitud=p_solicitud FOR UPDATE;
  EXCEPTION WHEN NO_DATA_FOUND THEN
   RAISE_APPLICATION_ERROR(-20864,'La solicitud no tiene deduccion autorizada');
  END;
  IF d.estatus_deduccion<>2 OR s.id_estatus_solicitud<>2 THEN
   RAISE_APPLICATION_ERROR(-20864,'Solo se aplica una deduccion autorizada');
  END IF;
  SELECT fecha_limite_aplicacion INTO v_lim FROM Convocatorias WHERE id_convocatoria=s.id_convocatoria;
  IF TRUNC(SYSDATE)>TRUNC(v_lim) THEN RAISE_APPLICATION_ERROR(-20865,'Plazo de aplicacion cerrado'); END IF;
  obtener_montos(s.id_convocatoria,s.id_tipo_solicitud,d.id_monto_inscripcion,d.id_monto_reinscripcion,
   v_pago,v_desc,v_final);
  UPDATE Deducciones_autorizadas SET estatus_deduccion=5,
   monto_pago=v_pago,monto_deduccion=v_desc,monto_final=v_final
   WHERE id_deduccion_autorizada=d.id_deduccion_autorizada;
  UPDATE Solicitudes SET id_estatus_solicitud=5 WHERE id_solicitud=p_solicitud;
  registrar_solicitud(p_solicitud,d.id_administrador,'Deduccion aplicada (descarga de PDF)');
  registrar_deduccion(d.id_deduccion_autorizada,d.id_administrador);
 EXCEPTION WHEN OTHERS THEN ROLLBACK TO sp_aplicar_propia; RAISE;
 END;
 -- Las seis primeras columnas conservan el contrato original de mis_solicitudes.
 PROCEDURE abrir_solicitudes(p_control VARCHAR2,p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER,
   p_resultado OUT SYS_REFCURSOR) IS
 BEGIN
  OPEN p_resultado FOR
   SELECT s.id_solicitud,s.id_convocatoria,s.id_tipo_solicitud,s.id_estatus_solicitud,
    s.fecha_solicitud,s.fecha_actualizacion,
    es.nombre AS estatus_nombre,t.nombre AS tipo_nombre,s.id_formulario,
    c.id_periodo,pe.descripcion AS periodo_descripcion,c.anio,
    c.fecha_inicio_solicitudes,c.fecha_fin_solicitudes,
    CASE WHEN TRUNC(SYSDATE) BETWEEN TRUNC(c.fecha_inicio_solicitudes) AND TRUNC(c.fecha_fin_solicitudes)
         THEN 'S' ELSE 'N' END AS recepcion_abierta
   FROM Solicitudes s
    JOIN Estatus_Solicitudes es ON es.id_estatus_solicitud=s.id_estatus_solicitud
    JOIN Tipo_Solicitudes t ON t.id_tipo_solicitud=s.id_tipo_solicitud
    JOIN Convocatorias c ON c.id_convocatoria=s.id_convocatoria
    JOIN Periodos pe ON pe.id_periodo=c.id_periodo
   WHERE (p_control IS NOT NULL AND s.num_control=p_control)
      OR (p_ficha IS NOT NULL AND s.ficha=p_ficha AND s.periodo=p_periodo AND s.anio=p_anio)
   ORDER BY c.anio DESC,c.id_periodo DESC,s.id_solicitud DESC;
 END;
 -- No expone la identidad del administrador: solo si el movimiento fue
 -- administrativo y el comentario registrado.
 PROCEDURE abrir_historial(p_control VARCHAR2,p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER,
   p_resultado OUT SYS_REFCURSOR) IS
 BEGIN
  OPEN p_resultado FOR
   SELECT h.id_historial,h.id_solicitud,h.id_estatus,es.nombre AS estatus_nombre,h.comentario,
    h.fecha_registro,CASE WHEN h.id_administrador IS NULL THEN 'N' ELSE 'S' END AS administrativo
   FROM Historial_Solicitudes h
    JOIN Solicitudes s ON s.id_solicitud=h.id_solicitud
    JOIN Estatus_Solicitudes es ON es.id_estatus_solicitud=h.id_estatus
   WHERE (p_control IS NOT NULL AND s.num_control=p_control)
      OR (p_ficha IS NOT NULL AND s.ficha=p_ficha AND s.periodo=p_periodo AND s.anio=p_anio)
   ORDER BY h.id_solicitud,h.fecha_registro,h.id_historial;
 END;
 -- Convocatorias en recepcion con sus tipos configurados. El aspirante solo
 -- ve la convocatoria de su periodo y anio academico.
 PROCEDURE abrir_convocatorias(p_control VARCHAR2,p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER,
   p_resultado OUT SYS_REFCURSOR) IS
 BEGIN
  OPEN p_resultado FOR
   SELECT c.id_convocatoria,c.id_periodo,pe.descripcion AS periodo_descripcion,c.anio,
    c.fecha_inicio_solicitudes,c.fecha_fin_solicitudes,
    ct.id_tipo_solicitud,t.nombre AS tipo_nombre,t.descripcion AS tipo_descripcion,
    f.id_formulario,f.nombre AS formulario_nombre,ct.monto_deduccion,
    (SELECT s.id_solicitud FROM Solicitudes s
      WHERE s.id_convocatoria=c.id_convocatoria
        AND ((p_control IS NOT NULL AND s.num_control=p_control)
          OR (p_ficha IS NOT NULL AND s.ficha=p_ficha AND s.periodo=p_periodo AND s.anio=p_anio))
    ) AS id_solicitud_existente
   FROM Convocatorias c
    JOIN Periodos pe ON pe.id_periodo=c.id_periodo
    JOIN Convocatorias_TipoSolicitudes ct ON ct.id_convocatoria=c.id_convocatoria
    JOIN Tipo_Solicitudes t ON t.id_tipo_solicitud=ct.id_tipo_solicitud
    JOIN Formularios f ON f.id_tipo_solicitud=ct.id_tipo_solicitud
   WHERE TRUNC(SYSDATE) BETWEEN TRUNC(c.fecha_inicio_solicitudes) AND TRUNC(c.fecha_fin_solicitudes)
     AND (p_ficha IS NULL OR (c.id_periodo=p_periodo AND c.anio=p_anio))
   ORDER BY c.fecha_inicio_solicitudes,ct.id_tipo_solicitud;
 END;
END PKG_SOLICITUDES_CORE;
/

-- ============================================================================
-- API ESTUDIANTE
-- ============================================================================
CREATE OR REPLACE PACKAGE PKG_ESTUDIANTE AUTHID DEFINER AS
 PROCEDURE mis_datos(p_numero_control IN VARCHAR2,p_resultado OUT SYS_REFCURSOR);
 PROCEDURE mis_solicitudes(p_numero_control IN VARCHAR2,p_resultado OUT SYS_REFCURSOR);
 PROCEDURE mis_deducciones(p_numero_control IN VARCHAR2,p_resultado OUT SYS_REFCURSOR);
 PROCEDURE crear_solicitud(p_numero_control IN VARCHAR2,p_convocatoria NUMBER,p_tipo NUMBER,p_formulario NUMBER,p_respuestas CLOB,p_id OUT NUMBER);
 PROCEDURE retirar_solicitud(p_numero_control VARCHAR2,p_solicitud NUMBER);
 PROCEDURE reenviar_solicitud(p_numero_control VARCHAR2,p_solicitud NUMBER,p_tipo NUMBER,p_formulario NUMBER,p_respuestas CLOB);
 PROCEDURE mi_historial(p_numero_control IN VARCHAR2,p_resultado OUT SYS_REFCURSOR);
 PROCEDURE convocatorias_disponibles(p_numero_control IN VARCHAR2,p_resultado OUT SYS_REFCURSOR);
 PROCEDURE aplicar_deduccion_propia(p_numero_control VARCHAR2,p_solicitud NUMBER);
END PKG_ESTUDIANTE;
/
CREATE OR REPLACE PACKAGE BODY PKG_ESTUDIANTE AS
 PROCEDURE mis_datos(p_numero_control IN VARCHAR2,p_resultado OUT SYS_REFCURSOR) IS
 BEGIN
  PKG_SOLICITUDES_CORE.validar_estudiante(p_numero_control);
  OPEN p_resultado FOR SELECT numero_control,nombre,primer_apellido,segundo_apellido,carrera,semestre
   FROM Estudiantes WHERE numero_control=p_numero_control;
 END;
 PROCEDURE mis_solicitudes(p_numero_control IN VARCHAR2,p_resultado OUT SYS_REFCURSOR) IS
 BEGIN
  PKG_SOLICITUDES_CORE.validar_estudiante(p_numero_control);
  PKG_SOLICITUDES_CORE.abrir_solicitudes(p_numero_control,NULL,NULL,NULL,p_resultado);
 END;
 PROCEDURE mi_historial(p_numero_control IN VARCHAR2,p_resultado OUT SYS_REFCURSOR) IS
 BEGIN
  PKG_SOLICITUDES_CORE.validar_estudiante(p_numero_control);
  PKG_SOLICITUDES_CORE.abrir_historial(p_numero_control,NULL,NULL,NULL,p_resultado);
 END;
 PROCEDURE convocatorias_disponibles(p_numero_control IN VARCHAR2,p_resultado OUT SYS_REFCURSOR) IS
 BEGIN
  PKG_SOLICITUDES_CORE.validar_estudiante(p_numero_control);
  PKG_SOLICITUDES_CORE.abrir_convocatorias(p_numero_control,NULL,NULL,NULL,p_resultado);
 END;
 PROCEDURE mis_deducciones(p_numero_control IN VARCHAR2,p_resultado OUT SYS_REFCURSOR) IS
 BEGIN
  PKG_SOLICITUDES_CORE.validar_estudiante(p_numero_control);
  OPEN p_resultado FOR SELECT d.id_deduccion_autorizada,d.id_solicitud,d.estatus_deduccion,
   d.monto_pago,d.monto_deduccion,d.monto_final FROM Deducciones_autorizadas d
   JOIN Solicitudes s ON s.id_solicitud=d.id_solicitud WHERE s.num_control=p_numero_control;
 END;
 PROCEDURE crear_solicitud(p_numero_control IN VARCHAR2,p_convocatoria NUMBER,p_tipo NUMBER,p_formulario NUMBER,p_respuestas CLOB,p_id OUT NUMBER) IS
 BEGIN
  PKG_SOLICITUDES_CORE.crear(p_numero_control,NULL,NULL,NULL,p_convocatoria,p_tipo,p_formulario,p_respuestas,p_id);
 END;
 PROCEDURE retirar_solicitud(p_numero_control VARCHAR2,p_solicitud NUMBER) IS
 BEGIN
  PKG_SOLICITUDES_CORE.validar_estudiante(p_numero_control);
  PKG_SOLICITUDES_CORE.retirar(p_solicitud,p_numero_control,NULL,NULL,NULL);
 END;
 PROCEDURE reenviar_solicitud(p_numero_control VARCHAR2,p_solicitud NUMBER,p_tipo NUMBER,p_formulario NUMBER,p_respuestas CLOB) IS
 BEGIN
  PKG_SOLICITUDES_CORE.validar_estudiante(p_numero_control);
  PKG_SOLICITUDES_CORE.reenviar(p_solicitud,p_numero_control,NULL,NULL,NULL,p_tipo,p_formulario,p_respuestas);
 END;
 PROCEDURE aplicar_deduccion_propia(p_numero_control VARCHAR2,p_solicitud NUMBER) IS
 BEGIN
  PKG_SOLICITUDES_CORE.validar_estudiante(p_numero_control);
  PKG_SOLICITUDES_CORE.aplicar_propia(p_solicitud,p_numero_control,NULL,NULL,NULL);
 END;
END PKG_ESTUDIANTE;
/

-- ============================================================================
-- API ASPIRANTE: ficha + CURP identifica el registro de la convocatoria
-- actualmente abierta. Las demas operaciones reciben ficha/periodo/anio
-- autenticados por el backend; NO se debe confiar en parametros del navegador.
-- ============================================================================
CREATE OR REPLACE PACKAGE PKG_ASPIRANTE AUTHID DEFINER AS
 PROCEDURE validar_aspirante(p_ficha IN VARCHAR2,p_curp IN VARCHAR2,
   p_ficha_out OUT VARCHAR2,p_periodo OUT NUMBER,p_anio OUT NUMBER);
 PROCEDURE mis_solicitudes(p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER,p_resultado OUT SYS_REFCURSOR);
 PROCEDURE mis_deducciones(p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER,p_resultado OUT SYS_REFCURSOR);
 PROCEDURE crear_solicitud(p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER,p_convocatoria NUMBER,
   p_tipo NUMBER,p_formulario NUMBER,p_respuestas CLOB,p_id OUT NUMBER);
 PROCEDURE retirar_solicitud(p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER,p_solicitud NUMBER);
 PROCEDURE reenviar_solicitud(p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER,p_solicitud NUMBER,
   p_tipo NUMBER,p_formulario NUMBER,p_respuestas CLOB);
 -- Perfil sin CURP ni correo: solo los datos que muestra el panel.
 PROCEDURE mis_datos(p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER,p_resultado OUT SYS_REFCURSOR);
 PROCEDURE mi_historial(p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER,p_resultado OUT SYS_REFCURSOR);
 PROCEDURE convocatorias_disponibles(p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER,p_resultado OUT SYS_REFCURSOR);
 PROCEDURE aplicar_deduccion_propia(p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER,p_solicitud NUMBER);
END PKG_ASPIRANTE;
/
CREATE OR REPLACE PACKAGE BODY PKG_ASPIRANTE AS
 PROCEDURE validar_aspirante(p_ficha IN VARCHAR2,p_curp IN VARCHAR2,
   p_ficha_out OUT VARCHAR2,p_periodo OUT NUMBER,p_anio OUT NUMBER) IS
  n NUMBER;
 BEGIN
  IF p_ficha IS NULL OR p_curp IS NULL THEN RAISE_APPLICATION_ERROR(-20840,'No autorizado'); END IF;
  SELECT COUNT(*) INTO n FROM Aspirantes a JOIN Convocatorias c
    ON c.id_periodo=a.periodo AND c.anio=a.anio
   WHERE a.ficha=p_ficha AND UPPER(a.curp)=UPPER(p_curp)
     AND TRUNC(SYSDATE) BETWEEN TRUNC(c.fecha_inicio_solicitudes) AND TRUNC(c.fecha_fin_solicitudes);
  IF n<>1 THEN RAISE_APPLICATION_ERROR(-20841,'No autorizado para convocatoria abierta'); END IF;
  SELECT a.ficha,a.periodo,a.anio INTO p_ficha_out,p_periodo,p_anio
   FROM Aspirantes a JOIN Convocatorias c ON c.id_periodo=a.periodo AND c.anio=a.anio
   WHERE a.ficha=p_ficha AND UPPER(a.curp)=UPPER(p_curp)
     AND TRUNC(SYSDATE) BETWEEN TRUNC(c.fecha_inicio_solicitudes) AND TRUNC(c.fecha_fin_solicitudes);
 END;
 PROCEDURE mis_solicitudes(p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER,p_resultado OUT SYS_REFCURSOR) IS
 BEGIN
  PKG_SOLICITUDES_CORE.validar_aspirante_identidad(p_ficha,p_periodo,p_anio);
  PKG_SOLICITUDES_CORE.abrir_solicitudes(NULL,p_ficha,p_periodo,p_anio,p_resultado);
 END;
 PROCEDURE mis_datos(p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER,p_resultado OUT SYS_REFCURSOR) IS
 BEGIN
  PKG_SOLICITUDES_CORE.validar_aspirante_identidad(p_ficha,p_periodo,p_anio);
  OPEN p_resultado FOR SELECT a.ficha,a.nombre,a.primer_apellido,a.segundo_apellido,a.semestre,
    a.periodo,pe.descripcion AS periodo_descripcion,a.anio
   FROM Aspirantes a JOIN Periodos pe ON pe.id_periodo=a.periodo
   WHERE a.ficha=p_ficha AND a.periodo=p_periodo AND a.anio=p_anio;
 END;
 PROCEDURE mi_historial(p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER,p_resultado OUT SYS_REFCURSOR) IS
 BEGIN
  PKG_SOLICITUDES_CORE.validar_aspirante_identidad(p_ficha,p_periodo,p_anio);
  PKG_SOLICITUDES_CORE.abrir_historial(NULL,p_ficha,p_periodo,p_anio,p_resultado);
 END;
 PROCEDURE convocatorias_disponibles(p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER,p_resultado OUT SYS_REFCURSOR) IS
 BEGIN
  PKG_SOLICITUDES_CORE.validar_aspirante_identidad(p_ficha,p_periodo,p_anio);
  PKG_SOLICITUDES_CORE.abrir_convocatorias(NULL,p_ficha,p_periodo,p_anio,p_resultado);
 END;
 PROCEDURE mis_deducciones(p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER,p_resultado OUT SYS_REFCURSOR) IS
 BEGIN
  PKG_SOLICITUDES_CORE.validar_aspirante_identidad(p_ficha,p_periodo,p_anio);
  OPEN p_resultado FOR SELECT d.id_deduccion_autorizada,d.id_solicitud,d.estatus_deduccion,
   d.monto_pago,d.monto_deduccion,d.monto_final FROM Deducciones_autorizadas d
   JOIN Solicitudes s ON s.id_solicitud=d.id_solicitud
   WHERE s.ficha=p_ficha AND s.periodo=p_periodo AND s.anio=p_anio;
 END;
 PROCEDURE crear_solicitud(p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER,p_convocatoria NUMBER,
   p_tipo NUMBER,p_formulario NUMBER,p_respuestas CLOB,p_id OUT NUMBER) IS
 BEGIN
  PKG_SOLICITUDES_CORE.crear(NULL,p_ficha,p_periodo,p_anio,p_convocatoria,p_tipo,p_formulario,p_respuestas,p_id);
 END;
 PROCEDURE retirar_solicitud(p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER,p_solicitud NUMBER) IS
 BEGIN
  PKG_SOLICITUDES_CORE.validar_aspirante_identidad(p_ficha,p_periodo,p_anio);
  PKG_SOLICITUDES_CORE.retirar(p_solicitud,NULL,p_ficha,p_periodo,p_anio);
 END;
 PROCEDURE reenviar_solicitud(p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER,p_solicitud NUMBER,
   p_tipo NUMBER,p_formulario NUMBER,p_respuestas CLOB) IS
 BEGIN
  PKG_SOLICITUDES_CORE.validar_aspirante_identidad(p_ficha,p_periodo,p_anio);
  PKG_SOLICITUDES_CORE.reenviar(p_solicitud,NULL,p_ficha,p_periodo,p_anio,p_tipo,p_formulario,p_respuestas);
 END;
 PROCEDURE aplicar_deduccion_propia(p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER,p_solicitud NUMBER) IS
 BEGIN
  PKG_SOLICITUDES_CORE.validar_aspirante_identidad(p_ficha,p_periodo,p_anio);
  PKG_SOLICITUDES_CORE.aplicar_propia(p_solicitud,NULL,p_ficha,p_periodo,p_anio);
 END;
END PKG_ASPIRANTE;
/

-- ============================================================================
-- API ADMINISTRADOR
-- El backend debe pasar el id del administrador AUTENTICADO. Oracle solo
-- comprueba existencia: no puede inferir la identidad web de SAR_BACKEND.
-- ============================================================================
CREATE OR REPLACE PACKAGE PKG_ADMINISTRADOR AUTHID DEFINER AS
 PROCEDURE consultar_correo_solicitud(p_id_administrador VARCHAR2,p_solicitud NUMBER,p_correo OUT VARCHAR2);
 PROCEDURE listar_estudiantes(p_id_administrador VARCHAR2,p_resultado OUT SYS_REFCURSOR);
 PROCEDURE listar_solicitudes(p_id_administrador VARCHAR2,p_resultado OUT SYS_REFCURSOR);
 PROCEDURE listar_convocatorias(p_id_administrador VARCHAR2,p_resultado OUT SYS_REFCURSOR);
 PROCEDURE listar_respuestas(p_id_administrador VARCHAR2,p_resultado OUT SYS_REFCURSOR);
 PROCEDURE listar_deducciones(p_id_administrador VARCHAR2,p_resultado OUT SYS_REFCURSOR);
 PROCEDURE listar_montos(p_id_administrador VARCHAR2,p_resultado OUT SYS_REFCURSOR);
 PROCEDURE listar_historial_solicitud(p_id_administrador VARCHAR2,p_resultado OUT SYS_REFCURSOR);
 PROCEDURE listar_historial_deduccion(p_id_administrador VARCHAR2,p_resultado OUT SYS_REFCURSOR);
 PROCEDURE crear_solicitud_estudiante(p_id_administrador VARCHAR2,p_control VARCHAR2,p_convocatoria NUMBER,
   p_tipo NUMBER,p_formulario NUMBER,p_respuestas CLOB,p_id OUT NUMBER);
 PROCEDURE rechazar_solicitud(p_id_administrador VARCHAR2,p_solicitud NUMBER,p_comentario VARCHAR2);
 PROCEDURE autorizar_deduccion(p_id_administrador VARCHAR2,p_solicitud NUMBER,
   p_id_monto_inscripcion NUMBER,p_id_monto_reinscripcion NUMBER,p_comentario VARCHAR2,p_id OUT NUMBER);
 PROCEDURE cancelar_deduccion(p_id_administrador VARCHAR2,p_deduccion NUMBER,p_motivo VARCHAR2);
 PROCEDURE aplicar_deduccion(p_id_administrador VARCHAR2,p_deduccion NUMBER);
 PROCEDURE actualizar_fechas_convocatoria(p_id_administrador VARCHAR2,p_convocatoria NUMBER,
   p_inicio DATE,p_fin DATE,p_limite_autorizacion DATE,p_limite_aplicacion DATE);
 PROCEDURE actualizar_monto_oficial(p_id_administrador VARCHAR2,p_convocatoria NUMBER,p_tipo NUMBER,p_monto NUMBER);
  -- Equipo 4: gestion de convocatorias
  PROCEDURE crear_convocatoria(
    p_id_administrador VARCHAR2,
    p_periodo NUMBER,
    p_anio NUMBER,
    p_inicio DATE,
    p_fin DATE,
    p_limite_autorizacion DATE,
    p_limite_aplicacion DATE,
    p_monto_trabajador NUMBER,
    p_monto_homologado NUMBER,
    p_id OUT NUMBER
  );

  PROCEDURE consultar_montos_convocatoria(
    p_id_administrador VARCHAR2,
    p_convocatoria NUMBER,
    p_resultado OUT SYS_REFCURSOR
  );

  PROCEDURE listar_historial_convocatoria(
    p_id_administrador VARCHAR2,
    p_convocatoria NUMBER,
    p_resultado OUT SYS_REFCURSOR
  );

  PROCEDURE eliminar_convocatoria(
    p_id_administrador VARCHAR2,
    p_convocatoria NUMBER
  );

  -- Usada por los triggers de inmutabilidad/plazo para permitir la baja
  -- administrativa de una convocatoria sin solicitudes.
  FUNCTION convocatoria_en_baja(p_convocatoria NUMBER) RETURN BOOLEAN;

  PROCEDURE actualizar_convocatoria(
    p_id_administrador VARCHAR2,
    p_convocatoria NUMBER,
    p_inicio DATE,
    p_fin DATE,
    p_limite_autorizacion DATE,
    p_limite_aplicacion DATE,
    p_monto_trabajador NUMBER,
    p_monto_homologado NUMBER,
    p_fechas_mod OUT NUMBER,
    p_trabajador_mod OUT NUMBER,
    p_homologado_mod OUT NUMBER
  );

  -- Equipo 4: consulta el historial de cambios de montos oficiales de una
  -- convocatoria (ver implementacion en el cuerpo del paquete).
  PROCEDURE listar_historial_montos(
    p_id_administrador VARCHAR2,
    p_convocatoria NUMBER,
    p_resultado OUT SYS_REFCURSOR
  );
END PKG_ADMINISTRADOR;
/

CREATE OR REPLACE PACKAGE BODY PKG_ADMINISTRADOR AS
 -- Convocatoria cuya baja esta en curso en esta sesion. Es privada: solo la
 -- fija eliminar_convocatoria y los triggers la consultan via la funcion.
 g_baja_convocatoria NUMBER := NULL;

 FUNCTION convocatoria_en_baja(p_convocatoria NUMBER) RETURN BOOLEAN IS
 BEGIN
  RETURN g_baja_convocatoria IS NOT NULL
    AND g_baja_convocatoria = p_convocatoria;
 END;

 PROCEDURE consultar_correo_solicitud(p_id_administrador VARCHAR2,p_solicitud NUMBER,p_correo OUT VARCHAR2) IS
 BEGIN
  PKG_SOLICITUDES_CORE.validar_administrador(p_id_administrador);
  -- El destinatario se resuelve desde el perfil del solicitante: aspirante
  -- (ficha/periodo/anio) o estudiante (numero de control). Una solicitud
  -- pertenece a uno u otro, por lo que COALESCE devuelve el correo que exista.
  SELECT COALESCE(a.correo, e.correo) INTO p_correo
    FROM Solicitudes s
    LEFT JOIN Aspirantes a ON a.ficha=s.ficha AND a.periodo=s.periodo AND a.anio=s.anio
    LEFT JOIN Estudiantes e ON e.numero_control=s.num_control
   WHERE s.id_solicitud=p_solicitud;
 EXCEPTION WHEN NO_DATA_FOUND THEN p_correo:=NULL;
 END;

 PROCEDURE comprobar_plazo(p_conv NUMBER,p_tipo VARCHAR2) IS
  c Convocatorias%ROWTYPE;v_lim DATE;
 BEGIN
  SELECT * INTO c FROM Convocatorias WHERE id_convocatoria=p_conv;
  IF p_tipo='AUTORIZAR' THEN v_lim:=c.fecha_limite_autorizacion;
  ELSE v_lim:=c.fecha_limite_aplicacion; END IF;
  IF TRUNC(SYSDATE)>TRUNC(v_lim) THEN RAISE_APPLICATION_ERROR(-20870,'Plazo administrativo cerrado'); END IF;
 END;
 PROCEDURE listar_estudiantes(p_id_administrador VARCHAR2,p_resultado OUT SYS_REFCURSOR) IS
 BEGIN
  PKG_SOLICITUDES_CORE.validar_administrador(p_id_administrador);
  OPEN p_resultado FOR SELECT numero_control,nombre,primer_apellido,segundo_apellido,carrera,semestre FROM Estudiantes;
 END;
 PROCEDURE listar_solicitudes(p_id_administrador VARCHAR2,p_resultado OUT SYS_REFCURSOR) IS
 BEGIN
  PKG_SOLICITUDES_CORE.validar_administrador(p_id_administrador);
  OPEN p_resultado FOR SELECT s.id_solicitud,s.num_control,s.ficha,s.periodo,s.anio,s.id_convocatoria,
    s.id_estatus_solicitud,s.id_tipo_solicitud,s.fecha_actualizacion,t.nombre,
    TRIM(COALESCE(e.nombre,a.nombre)||' '||COALESCE(e.primer_apellido,a.primer_apellido)||
      CASE WHEN COALESCE(e.segundo_apellido,a.segundo_apellido) IS NOT NULL
           THEN ' '||COALESCE(e.segundo_apellido,a.segundo_apellido) ELSE '' END) AS nombre_solicitante
   FROM Solicitudes s LEFT JOIN Tipo_Solicitudes t ON t.id_tipo_solicitud=s.id_tipo_solicitud
    LEFT JOIN Estudiantes e ON e.numero_control=s.num_control
    LEFT JOIN Aspirantes a ON a.ficha=s.ficha AND a.periodo=s.periodo AND a.anio=s.anio;
 END;
 PROCEDURE listar_convocatorias(p_id_administrador VARCHAR2,p_resultado OUT SYS_REFCURSOR) IS
 BEGIN
  PKG_SOLICITUDES_CORE.validar_administrador(p_id_administrador);
  OPEN p_resultado FOR
   SELECT c.id_convocatoria,c.fecha_inicio_solicitudes,c.fecha_fin_solicitudes,
    c.fecha_limite_autorizacion,c.fecha_limite_aplicacion,c.id_periodo,c.anio,
    (SELECT COUNT(*) FROM Solicitudes s
      WHERE s.id_convocatoria=c.id_convocatoria) total_solicitudes,
    (SELECT COUNT(*) FROM Historial_Convocatorias h
      WHERE h.id_convocatoria=c.id_convocatoria) total_historial
   FROM Convocatorias c
   ORDER BY c.anio DESC,c.id_periodo DESC,c.id_convocatoria DESC;
 END;
 PROCEDURE listar_respuestas(p_id_administrador VARCHAR2,p_resultado OUT SYS_REFCURSOR) IS
 BEGIN
  PKG_SOLICITUDES_CORE.validar_administrador(p_id_administrador);
  OPEN p_resultado FOR
   SELECT s.id_solicitud,p.id_pregunta,p.texto_pregunta,p.obligatoria,
          tp.nombre AS tipo_pregunta,fp.orden,
          r.id_respuesta,r.id_opcion,o.texto_opcion,r.texto_respuesta
     FROM Solicitudes s
     JOIN Formularios f ON f.id_formulario=s.id_formulario
     JOIN Formulario_Preguntas fp ON fp.id_formulario=f.id_formulario
     JOIN Preguntas p ON p.id_pregunta=fp.id_pregunta
     JOIN Tipo_Preguntas tp ON tp.id_tipo_pregunta=p.tipo_pregunta
     LEFT JOIN Respuestas r ON r.id_solicitud=s.id_solicitud AND r.id_pregunta=p.id_pregunta
     LEFT JOIN Opciones o ON o.id_opcion=r.id_opcion
    ORDER BY s.id_solicitud,fp.orden;
 END;
 PROCEDURE listar_deducciones(p_id_administrador VARCHAR2,p_resultado OUT SYS_REFCURSOR) IS
 BEGIN
  PKG_SOLICITUDES_CORE.validar_administrador(p_id_administrador);
  OPEN p_resultado FOR SELECT id_deduccion_autorizada,id_solicitud,estatus_deduccion,monto_pago,
   monto_deduccion,monto_final FROM Deducciones_autorizadas;
 END;
 PROCEDURE listar_montos(p_id_administrador VARCHAR2,p_resultado OUT SYS_REFCURSOR) IS
 BEGIN
  PKG_SOLICITUDES_CORE.validar_administrador(p_id_administrador);
  OPEN p_resultado FOR
   SELECT id_monto_inscripcion AS id_monto,monto_pago,'INSCRIPCION' AS tipo_monto
     FROM Monto_Inscripciones
   UNION ALL
   SELECT id_monto_reinscripcion,monto_pago,'REINSCRIPCION'
     FROM Monto_Reinscripciones
   ORDER BY 3,1;
 END;
 PROCEDURE listar_historial_solicitud(p_id_administrador VARCHAR2,p_resultado OUT SYS_REFCURSOR) IS
 BEGIN
  PKG_SOLICITUDES_CORE.validar_administrador(p_id_administrador);
  OPEN p_resultado FOR
   SELECT h.id_historial,h.id_solicitud,h.id_estatus,es.nombre AS estatus_nombre,
    h.id_administrador,
    CASE WHEN h.id_administrador IS NULL THEN NULL
         ELSE TRIM(adm.nombre||' '||adm.primer_apellido||
              CASE WHEN adm.segundo_apellido IS NOT NULL THEN ' '||adm.segundo_apellido ELSE '' END)
    END AS administrador_nombre,
    h.comentario,h.fecha_registro
   FROM Historial_Solicitudes h
    JOIN Estatus_Solicitudes es ON es.id_estatus_solicitud=h.id_estatus
    LEFT JOIN Administradores adm ON adm.id_administrador=h.id_administrador
   ORDER BY h.id_solicitud,h.fecha_registro,h.id_historial;
 END;
 PROCEDURE listar_historial_deduccion(p_id_administrador VARCHAR2,p_resultado OUT SYS_REFCURSOR) IS
 BEGIN
  PKG_SOLICITUDES_CORE.validar_administrador(p_id_administrador);
  OPEN p_resultado FOR
   SELECT h.id_historial_deduccion,h.id_deduccion_autorizada,h.id_estatus,ed.nombre AS estatus_nombre,
    h.id_administrador,
    TRIM(adm.nombre||' '||adm.primer_apellido||
      CASE WHEN adm.segundo_apellido IS NOT NULL THEN ' '||adm.segundo_apellido ELSE '' END) AS administrador_nombre,
    h.monto_pago,h.monto_deduccion,h.monto_final,h.fecha_registro
   FROM Historial_Deducciones h
    JOIN Estatus_Deducciones ed ON ed.id_estatus_deducciones=h.id_estatus
    LEFT JOIN Administradores adm ON adm.id_administrador=h.id_administrador
   ORDER BY h.id_deduccion_autorizada,h.fecha_registro,h.id_historial_deduccion;
 END;
 PROCEDURE crear_solicitud_estudiante(p_id_administrador VARCHAR2,p_control VARCHAR2,p_convocatoria NUMBER,
   p_tipo NUMBER,p_formulario NUMBER,p_respuestas CLOB,p_id OUT NUMBER) IS
 BEGIN
  PKG_SOLICITUDES_CORE.validar_administrador(p_id_administrador);
  PKG_SOLICITUDES_CORE.crear(p_control,NULL,NULL,NULL,p_convocatoria,p_tipo,p_formulario,p_respuestas,p_id);
 END;
 PROCEDURE rechazar_solicitud(p_id_administrador VARCHAR2,p_solicitud NUMBER,p_comentario VARCHAR2) IS
  s Solicitudes%ROWTYPE;
 BEGIN
  SAVEPOINT sp_rechazar;
  PKG_SOLICITUDES_CORE.validar_administrador(p_id_administrador);
  SELECT * INTO s FROM Solicitudes WHERE id_solicitud=p_solicitud FOR UPDATE;
  comprobar_plazo(s.id_convocatoria,'AUTORIZAR');
  IF s.id_estatus_solicitud<>1 THEN RAISE_APPLICATION_ERROR(-20873,'Solo se rechazan solicitudes pendientes'); END IF;
  IF p_comentario IS NULL OR REGEXP_LIKE(p_comentario,'^[[:space:]]*$') THEN
   RAISE_APPLICATION_ERROR(-20874,'Indicar motivo del rechazo');
  END IF;
  UPDATE Solicitudes SET id_estatus_solicitud=3 WHERE id_solicitud=p_solicitud;
  PKG_SOLICITUDES_CORE.registrar_solicitud(p_solicitud,p_id_administrador,p_comentario);
 EXCEPTION WHEN OTHERS THEN ROLLBACK TO sp_rechazar; RAISE;
 END;
 PROCEDURE autorizar_deduccion(p_id_administrador VARCHAR2,p_solicitud NUMBER,
   p_id_monto_inscripcion NUMBER,p_id_monto_reinscripcion NUMBER,p_comentario VARCHAR2,p_id OUT NUMBER) IS
  s Solicitudes%ROWTYPE;v_est NUMBER;v_pago NUMBER;v_desc NUMBER;v_final NUMBER;v_ded NUMBER;
 BEGIN
  SAVEPOINT sp_autorizar;
  PKG_SOLICITUDES_CORE.validar_administrador(p_id_administrador);
  SELECT * INTO s FROM Solicitudes WHERE id_solicitud=p_solicitud FOR UPDATE;
  comprobar_plazo(s.id_convocatoria,'AUTORIZAR');
  IF s.id_estatus_solicitud NOT IN (1,4) THEN RAISE_APPLICATION_ERROR(-20875,'Solicitud no pendiente ni cancelada'); END IF;
  -- El comentario de autorizacion es opcional: se guarda en el historial solo
  -- cuando el administrador lo captura. Rechazo y cancelacion siguen
  -- exigiendo motivo.
  IF s.id_estatus_solicitud=1 THEN
   SELECT COUNT(*) INTO v_est FROM Deducciones_autorizadas WHERE id_solicitud=p_solicitud AND estatus_deduccion<>4;
   IF v_est>0 THEN RAISE_APPLICATION_ERROR(-20877,'Deduccion previa no cancelada'); END IF;
  END IF;
  -- ORA-20876: inscripcion para aspirante, reinscripcion para estudiante.
  IF (s.num_control IS NOT NULL AND p_id_monto_inscripcion IS NOT NULL AND p_id_monto_reinscripcion IS NULL)
     OR (s.ficha IS NOT NULL AND p_id_monto_reinscripcion IS NOT NULL AND p_id_monto_inscripcion IS NULL) THEN
   RAISE_APPLICATION_ERROR(-20876,'El monto base no corresponde al origen de la solicitud');
  END IF;
  PKG_SOLICITUDES_CORE.obtener_montos(s.id_convocatoria,s.id_tipo_solicitud,p_id_monto_inscripcion,p_id_monto_reinscripcion,
   v_pago,v_desc,v_final);
  SELECT COUNT(*),MIN(id_deduccion_autorizada) INTO v_est,v_ded
    FROM Deducciones_autorizadas WHERE id_solicitud=p_solicitud;
  IF v_est=0 THEN
   SELECT seq_deducciones_autorizadas.NEXTVAL INTO p_id FROM dual;
   INSERT INTO Deducciones_autorizadas(id_deduccion_autorizada,estatus_deduccion,monto_final,
    id_solicitud,id_administrador,id_convocatoria,id_tipo_solicitud,id_monto_inscripcion,
    id_monto_reinscripcion,monto_pago,monto_deduccion)
   VALUES(p_id,2,v_final,p_solicitud,p_id_administrador,s.id_convocatoria,s.id_tipo_solicitud,
    p_id_monto_inscripcion,p_id_monto_reinscripcion,v_pago,v_desc);
  ELSE
   p_id:=v_ded;
   UPDATE Deducciones_autorizadas SET estatus_deduccion=2,id_administrador=p_id_administrador,
    id_tipo_solicitud=s.id_tipo_solicitud,id_monto_inscripcion=p_id_monto_inscripcion,
    id_monto_reinscripcion=p_id_monto_reinscripcion,monto_pago=v_pago,monto_deduccion=v_desc,monto_final=v_final
   WHERE id_deduccion_autorizada=p_id AND estatus_deduccion=4;
   IF SQL%ROWCOUNT<>1 THEN RAISE_APPLICATION_ERROR(-20878,'Deduccion no cancelada'); END IF;
  END IF;
  UPDATE Solicitudes SET id_estatus_solicitud=2 WHERE id_solicitud=p_solicitud;
  PKG_SOLICITUDES_CORE.registrar_solicitud(p_solicitud,p_id_administrador,p_comentario);
  PKG_SOLICITUDES_CORE.registrar_deduccion(p_id,p_id_administrador);
 EXCEPTION WHEN OTHERS THEN ROLLBACK TO sp_autorizar; RAISE;
 END;
 PROCEDURE cancelar_deduccion(p_id_administrador VARCHAR2,p_deduccion NUMBER,p_motivo VARCHAR2) IS
  d Deducciones_autorizadas%ROWTYPE;s Solicitudes%ROWTYPE;
 BEGIN
  SAVEPOINT sp_cancelar;
  PKG_SOLICITUDES_CORE.validar_administrador(p_id_administrador);
  -- El motivo de cancelacion es opcional: se registra en el historial solo
  -- cuando el administrador lo captura. El rechazo sigue exigiendolo.
  -- Orden de bloqueos consistente: primero solicitud y despues deduccion.
  SELECT * INTO s FROM Solicitudes WHERE id_solicitud=(SELECT id_solicitud FROM Deducciones_autorizadas
   WHERE id_deduccion_autorizada=p_deduccion) FOR UPDATE;
  SELECT * INTO d FROM Deducciones_autorizadas WHERE id_deduccion_autorizada=p_deduccion FOR UPDATE;
  comprobar_plazo(s.id_convocatoria,'APLICAR');
  IF d.estatus_deduccion<>2 OR s.id_estatus_solicitud<>2 THEN
   RAISE_APPLICATION_ERROR(-20880,'Solo se cancela una deduccion autorizada');
  END IF;
  -- No se reemplaza id_administrador: esa columna conserva a quien autorizo
  -- y el administrador que cancela queda en Historial_Deducciones.
  UPDATE Deducciones_autorizadas SET estatus_deduccion=4
   WHERE id_deduccion_autorizada=p_deduccion;
  UPDATE Solicitudes SET id_estatus_solicitud=4 WHERE id_solicitud=d.id_solicitud;
  PKG_SOLICITUDES_CORE.registrar_solicitud(d.id_solicitud,p_id_administrador,p_motivo);
  PKG_SOLICITUDES_CORE.registrar_deduccion(p_deduccion,p_id_administrador);
 EXCEPTION WHEN OTHERS THEN ROLLBACK TO sp_cancelar; RAISE;
 END;
 PROCEDURE aplicar_deduccion(p_id_administrador VARCHAR2,p_deduccion NUMBER) IS
  d Deducciones_autorizadas%ROWTYPE;s Solicitudes%ROWTYPE;
  v_pago NUMBER;v_desc NUMBER;v_final NUMBER;
 BEGIN
  SAVEPOINT sp_aplicar;
  PKG_SOLICITUDES_CORE.validar_administrador(p_id_administrador);
  -- Orden de bloqueos consistente: primero solicitud y despues deduccion.
  SELECT * INTO s FROM Solicitudes WHERE id_solicitud=(SELECT id_solicitud FROM Deducciones_autorizadas
   WHERE id_deduccion_autorizada=p_deduccion) FOR UPDATE;
  SELECT * INTO d FROM Deducciones_autorizadas WHERE id_deduccion_autorizada=p_deduccion FOR UPDATE;
  comprobar_plazo(s.id_convocatoria,'APLICAR');
  IF d.estatus_deduccion<>2 OR s.id_estatus_solicitud<>2 THEN
   RAISE_APPLICATION_ERROR(-20881,'Solo se aplica una deduccion autorizada');
  END IF;
  PKG_SOLICITUDES_CORE.obtener_montos(s.id_convocatoria,s.id_tipo_solicitud,d.id_monto_inscripcion,d.id_monto_reinscripcion,
   v_pago,v_desc,v_final);
  -- Aplicar no cambia al administrador que autorizo: la aplicacion queda
  -- registrada en Historial_Deducciones con el administrador que la ejecuta.
  UPDATE Deducciones_autorizadas SET estatus_deduccion=5,
   monto_pago=v_pago,monto_deduccion=v_desc,monto_final=v_final WHERE id_deduccion_autorizada=p_deduccion;
  UPDATE Solicitudes SET id_estatus_solicitud=5 WHERE id_solicitud=d.id_solicitud;
  PKG_SOLICITUDES_CORE.registrar_solicitud(d.id_solicitud,p_id_administrador,'Deduccion aplicada');
  PKG_SOLICITUDES_CORE.registrar_deduccion(p_deduccion,p_id_administrador);
 EXCEPTION WHEN OTHERS THEN ROLLBACK TO sp_aplicar; RAISE;
 END;
 ----------------------
 -- >>> MÉTODO DE REFERENCIA QUE QUEDA ENCIMA (NO BORRAR, SOLO UBICAR) <<<
 -- PROCEDURE aplicar_deduccion(p_id_administrador VARCHAR2,p_deduccion NUMBER) IS
 --   ...
 -- EXCEPTION WHEN OTHERS THEN ROLLBACK TO sp_aplicar; RAISE;
 -- END;

 -- Equipo 4: valida duracion maxima de 1 anio (365 dias) y que todas las fechas
 -- coincidan con el rango exacto del periodo y anio academico:
 --   Periodo 1 (Agosto - Diciembre): 01/08/anio a 31/12/anio
 --   Periodo 2 (Enero - Junio)     : 01/01/anio a 30/06/anio
 PROCEDURE validar_rango_periodo_conv(
   p_periodo NUMBER,
   p_anio NUMBER,
   p_inicio DATE,
   p_fin DATE,
   p_limite_autorizacion DATE,
   p_limite_aplicacion DATE,
   p_codigo_error NUMBER
 ) IS
   v_min DATE;
   v_max DATE;
 BEGIN
   IF (TRUNC(p_limite_aplicacion) - TRUNC(p_inicio)) > 365 THEN
     RAISE_APPLICATION_ERROR(p_codigo_error, 'La convocatoria no puede durar mas de un anio');
   END IF;
   IF p_periodo = 1 THEN
     v_min := TO_DATE(TO_CHAR(p_anio) || '-08-01', 'YYYY-MM-DD');
     v_max := TO_DATE(TO_CHAR(p_anio) || '-12-31', 'YYYY-MM-DD');
   ELSIF p_periodo = 2 THEN
     v_min := TO_DATE(TO_CHAR(p_anio) || '-01-01', 'YYYY-MM-DD');
     v_max := TO_DATE(TO_CHAR(p_anio) || '-06-30', 'YYYY-MM-DD');
   ELSE
     RAISE_APPLICATION_ERROR(p_codigo_error, 'Periodo academico invalido');
   END IF;
   IF TRUNC(p_inicio) < v_min OR TRUNC(p_inicio) > v_max
      OR TRUNC(p_fin) < v_min OR TRUNC(p_fin) > v_max
      OR TRUNC(p_limite_autorizacion) < v_min OR TRUNC(p_limite_autorizacion) > v_max
      OR TRUNC(p_limite_aplicacion) < v_min OR TRUNC(p_limite_aplicacion) > v_max THEN
     IF p_periodo = 2 THEN
       RAISE_APPLICATION_ERROR(
         p_codigo_error,
         'Las fechas del periodo Enero-Junio ' || p_anio ||
         ' deben estar entre el 01/01/' || p_anio || ' y el 30/06/' || p_anio
       );
     ELSE
       RAISE_APPLICATION_ERROR(
         p_codigo_error,
         'Las fechas del periodo Agosto-Diciembre ' || p_anio ||
         ' deben estar entre el 01/08/' || p_anio || ' y el 31/12/' || p_anio
       );
     END IF;
   END IF;
 END;

 PROCEDURE actualizar_fechas_convocatoria(p_id_administrador VARCHAR2,p_convocatoria NUMBER,
   p_inicio DATE,p_fin DATE,p_limite_autorizacion DATE,p_limite_aplicacion DATE) IS
  c Convocatorias%ROWTYPE;v_n NUMBER;
 BEGIN
  SAVEPOINT sp_fechas;
  PKG_SOLICITUDES_CORE.validar_administrador(p_id_administrador);
  SELECT * INTO c FROM Convocatorias WHERE id_convocatoria=p_convocatoria FOR UPDATE;
  IF TRUNC(SYSDATE)>TRUNC(c.fecha_limite_aplicacion) THEN
   RAISE_APPLICATION_ERROR(-20882,'Convocatoria cerrada definitivamente');
  END IF;
  IF p_inicio IS NULL OR p_fin IS NULL OR p_limite_autorizacion IS NULL OR p_limite_aplicacion IS NULL
     OR TRUNC(p_inicio)>TRUNC(p_fin) OR TRUNC(p_fin)>TRUNC(p_limite_autorizacion)
     OR TRUNC(p_limite_autorizacion)>TRUNC(p_limite_aplicacion) THEN
   RAISE_APPLICATION_ERROR(-20883,'Orden de fechas invalido');
  END IF;
  validar_rango_periodo_conv(
    c.id_periodo, c.anio, p_inicio, p_fin, p_limite_autorizacion, p_limite_aplicacion, -20883
  );
  -- No desplazar fechas para excluir movimientos ya realizados.
  SELECT COUNT(*) INTO v_n FROM Solicitudes WHERE id_convocatoria=p_convocatoria
   AND TRUNC(fecha_solicitud) NOT BETWEEN TRUNC(p_inicio) AND TRUNC(p_fin);
  IF v_n>0 THEN RAISE_APPLICATION_ERROR(-20884,'Fechas excluyen solicitudes ya enviadas'); END IF;
  SELECT COUNT(*) INTO v_n FROM Historial_Solicitudes h JOIN Solicitudes s ON s.id_solicitud=h.id_solicitud
   WHERE s.id_convocatoria=p_convocatoria
    AND ((h.id_estatus IN (1,6) AND TRUNC(h.fecha_registro)>TRUNC(p_fin))
      OR (h.id_estatus IN (2,3) AND TRUNC(h.fecha_registro)>TRUNC(p_limite_autorizacion))
      OR (h.id_estatus IN (4,5) AND TRUNC(h.fecha_registro)>TRUNC(p_limite_aplicacion)));
  IF v_n>0 THEN RAISE_APPLICATION_ERROR(-20885,'Fechas excluyen movimientos historicos'); END IF;
  UPDATE Convocatorias SET fecha_inicio_solicitudes=p_inicio,fecha_fin_solicitudes=p_fin,
   fecha_limite_autorizacion=p_limite_autorizacion,fecha_limite_aplicacion=p_limite_aplicacion
   WHERE id_convocatoria=p_convocatoria;
  INSERT INTO Historial_Convocatorias(id_historial_convocatoria,id_convocatoria,id_administrador,
   inicio_anterior,fin_anterior,autorizacion_anterior,aplicacion_anterior,
   inicio_nuevo,fin_nuevo,autorizacion_nueva,aplicacion_nueva)
  VALUES(seq_historial_convocatorias.NEXTVAL,p_convocatoria,p_id_administrador,
   c.fecha_inicio_solicitudes,c.fecha_fin_solicitudes,c.fecha_limite_autorizacion,c.fecha_limite_aplicacion,
   p_inicio,p_fin,p_limite_autorizacion,p_limite_aplicacion);
 EXCEPTION WHEN OTHERS THEN ROLLBACK TO sp_fechas; RAISE;
 END;

 FUNCTION monto_oficial_valido(p_monto NUMBER) RETURN BOOLEAN IS
 BEGIN
  RETURN p_monto IS NOT NULL AND p_monto>=0 AND p_monto<100000000 AND p_monto=ROUND(p_monto,2);
 END;

-- actualizar_monto_oficial: cambia el monto oficial de un tipo de solicitud
 -- dentro de una convocatoria.
 -- Equipo 4 (historial de montos):
 --   1. Lee el monto actual con SELECT ... FOR UPDATE y lo guarda en
 --      v_monto_anterior. FOR UPDATE bloquea la fila para que dos
 --      administradores no la cambien al mismo tiempo.
 --   2. Si el tipo no esta configurado en la convocatoria lanza -20887.
 --   3. Actualiza el monto y, solo si realmente cambio
 --      (v_monto_anterior <> p_monto), inserta el registro en
 --      Historial_Montos_Convocatoria. Guardar el mismo monto no genera historial.
 --   4. Ante cualquier error regresa a sp_monto: el monto y su historial se
 --      guardan juntos o no se guarda ninguno.
 PROCEDURE actualizar_monto_oficial(p_id_administrador VARCHAR2,p_convocatoria NUMBER,p_tipo NUMBER,p_monto NUMBER) IS
  v_monto_anterior Convocatorias_TipoSolicitudes.monto_deduccion%TYPE;
 BEGIN
  SAVEPOINT sp_monto;
  PKG_SOLICITUDES_CORE.validar_administrador(p_id_administrador);
  comprobar_plazo(p_convocatoria,'AUTORIZAR');
  IF NOT monto_oficial_valido(p_monto) THEN RAISE_APPLICATION_ERROR(-20886,'Monto invalido'); END IF;
  BEGIN
   SELECT monto_deduccion INTO v_monto_anterior
     FROM Convocatorias_TipoSolicitudes
    WHERE id_convocatoria = p_convocatoria
      AND id_tipo_solicitud = p_tipo
    FOR UPDATE;
  EXCEPTION
   WHEN NO_DATA_FOUND THEN
    RAISE_APPLICATION_ERROR(-20887,'Tipo no configurado en convocatoria');
  END;
  UPDATE Convocatorias_TipoSolicitudes
     SET monto_deduccion = p_monto,
         fecha_asignacion_montos = SYSDATE
   WHERE id_convocatoria = p_convocatoria
     AND id_tipo_solicitud = p_tipo;
  IF v_monto_anterior <> p_monto THEN
   INSERT INTO Historial_Montos_Convocatoria(
     id_historial_monto,id_convocatoria,id_tipo_solicitud,
     id_administrador,monto_anterior,monto_nuevo)
   VALUES(
     seq_historial_montos_conv.NEXTVAL,p_convocatoria,p_tipo,
     p_id_administrador,v_monto_anterior,p_monto);
  END IF;
 EXCEPTION WHEN OTHERS THEN ROLLBACK TO sp_monto; RAISE;
 END;
------------------------
 -- >>> MÉTODO DE REFERENCIA QUE QUEDA ENCIMA (NO BORRAR, SOLO UBICAR) <<<
 -- PROCEDURE actualizar_monto_oficial(p_id_administrador VARCHAR2,p_convocatoria NUMBER,p_tipo NUMBER,p_monto NUMBER) IS
 --   ...
 -- EXCEPTION WHEN OTHERS THEN ROLLBACK TO sp_monto; RAISE;
 -- END;

 PROCEDURE crear_convocatoria(p_id_administrador VARCHAR2,p_periodo NUMBER,p_anio NUMBER,
    p_inicio DATE,p_fin DATE,p_limite_autorizacion DATE,p_limite_aplicacion DATE,
    p_monto_trabajador NUMBER,p_monto_homologado NUMBER,p_id OUT NUMBER) IS
    v_n NUMBER;
  BEGIN
    SAVEPOINT sp_crear_conv_e4;
    PKG_SOLICITUDES_CORE.validar_administrador(p_id_administrador);
    IF p_periodo IS NULL OR p_anio IS NULL OR p_anio<>TRUNC(p_anio)
       OR p_anio NOT BETWEEN 2000 AND 2200 THEN
      RAISE_APPLICATION_ERROR(-20910,'Periodo o anio invalido');
    END IF;
    SELECT COUNT(*) INTO v_n FROM Periodos WHERE id_periodo=p_periodo;
    IF v_n<>1 THEN RAISE_APPLICATION_ERROR(-20910,'Periodo no registrado'); END IF;
    IF p_inicio IS NULL OR p_fin IS NULL OR p_limite_autorizacion IS NULL
       OR p_limite_aplicacion IS NULL OR
       TRUNC(p_inicio)>TRUNC(p_fin) OR
       TRUNC(p_fin)>TRUNC(p_limite_autorizacion) OR
       TRUNC(p_limite_autorizacion)>TRUNC(p_limite_aplicacion) THEN
      RAISE_APPLICATION_ERROR(-20911,'Fechas de convocatoria invalidas');
    END IF;
    validar_rango_periodo_conv(
      p_periodo, p_anio, p_inicio, p_fin, p_limite_autorizacion, p_limite_aplicacion, -20911
    );
    -- No crear convocatorias cuya configuracion de montos ya este cerrada.
    IF TRUNC(p_limite_autorizacion)<TRUNC(SYSDATE) THEN
      RAISE_APPLICATION_ERROR(-20912,'Plazo de autorizacion ya vencido');
    END IF;
    IF NOT monto_oficial_valido(p_monto_trabajador) OR NOT monto_oficial_valido(p_monto_homologado) THEN
      RAISE_APPLICATION_ERROR(-20913,'Montos de deduccion invalidos');
    END IF;
    SELECT COUNT(*) INTO v_n FROM Tipo_Solicitudes WHERE id_tipo_solicitud IN (1,2);
    IF v_n<>2 THEN RAISE_APPLICATION_ERROR(-20914,'Catalogo de tipos incompleto'); END IF;
    -- Validaciones preventivas; restricciones y trigger siguen protegiendo
    -- frente a operaciones concurrentes.
    SELECT COUNT(*) INTO v_n FROM Convocatorias
     WHERE id_periodo=p_periodo AND anio=p_anio;
    IF v_n>0 THEN RAISE_APPLICATION_ERROR(-20916,'Ya existe convocatoria para ese periodo y anio'); END IF;
    -- Regla de solapamiento inclusivo equivalente a trg_convocatorias_intervalo.
    SELECT COUNT(*) INTO v_n FROM Convocatorias
     WHERE TRUNC(p_inicio)<=TRUNC(fecha_limite_aplicacion)
       AND TRUNC(p_limite_aplicacion)>=TRUNC(fecha_inicio_solicitudes);
    IF v_n>0 THEN RAISE_APPLICATION_ERROR(-20917,'Se superpone con otra convocatoria'); END IF;
    INSERT INTO Convocatorias(fecha_inicio_solicitudes,fecha_fin_solicitudes,
      fecha_limite_autorizacion,fecha_limite_aplicacion,id_periodo,anio)
    VALUES(p_inicio,p_fin,p_limite_autorizacion,p_limite_aplicacion,p_periodo,p_anio)
    RETURNING id_convocatoria INTO p_id;
    INSERT INTO Convocatorias_TipoSolicitudes(id_convocatoria,id_tipo_solicitud,monto_deduccion)
      VALUES(p_id,1,p_monto_trabajador);
    INSERT INTO Convocatorias_TipoSolicitudes(id_convocatoria,id_tipo_solicitud,monto_deduccion)
      VALUES(p_id,2,p_monto_homologado);
  EXCEPTION WHEN OTHERS THEN
    ROLLBACK TO sp_crear_conv_e4;
    RAISE;
  END;

  PROCEDURE consultar_montos_convocatoria(p_id_administrador VARCHAR2,p_convocatoria NUMBER,
    p_resultado OUT SYS_REFCURSOR) IS
    v_n NUMBER;
  BEGIN
    PKG_SOLICITUDES_CORE.validar_administrador(p_id_administrador);
    SELECT COUNT(*) INTO v_n FROM Convocatorias WHERE id_convocatoria=p_convocatoria;
    IF v_n<>1 THEN RAISE_APPLICATION_ERROR(-20915,'Convocatoria no registrada'); END IF;
    OPEN p_resultado FOR
      SELECT ct.id_convocatoria,ct.id_tipo_solicitud,t.nombre,
             ct.monto_deduccion,ct.fecha_asignacion_montos
      FROM Convocatorias_TipoSolicitudes ct
      JOIN Tipo_Solicitudes t ON t.id_tipo_solicitud=ct.id_tipo_solicitud
      WHERE ct.id_convocatoria=p_convocatoria
      ORDER BY ct.id_tipo_solicitud;
  END;

  PROCEDURE listar_historial_convocatoria(p_id_administrador VARCHAR2,p_convocatoria NUMBER,
    p_resultado OUT SYS_REFCURSOR) IS
    v_n NUMBER;
  BEGIN
    PKG_SOLICITUDES_CORE.validar_administrador(p_id_administrador);
    SELECT COUNT(*) INTO v_n FROM Convocatorias WHERE id_convocatoria=p_convocatoria;
    IF v_n<>1 THEN RAISE_APPLICATION_ERROR(-20915,'Convocatoria no registrada'); END IF;
    OPEN p_resultado FOR
      SELECT h.id_historial_convocatoria,h.id_convocatoria,h.id_administrador,
        h.fecha_registro,h.inicio_anterior,h.fin_anterior,
        h.autorizacion_anterior,h.aplicacion_anterior,
        h.inicio_nuevo,h.fin_nuevo,h.autorizacion_nueva,h.aplicacion_nueva
      FROM Historial_Convocatorias h
      WHERE h.id_convocatoria=p_convocatoria
      ORDER BY h.fecha_registro DESC,h.id_historial_convocatoria DESC;
  END;

  PROCEDURE eliminar_convocatoria(p_id_administrador VARCHAR2,p_convocatoria NUMBER) IS
    v_id NUMBER;
    v_total NUMBER;
  BEGIN
    SAVEPOINT sp_eliminar_conv_e4;
    PKG_SOLICITUDES_CORE.validar_administrador(p_id_administrador);
    BEGIN
      SELECT id_convocatoria INTO v_id
        FROM Convocatorias
       WHERE id_convocatoria=p_convocatoria
       FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20915,'Convocatoria no registrada');
    END;

    SELECT COUNT(*) INTO v_total FROM Solicitudes
     WHERE id_convocatoria=p_convocatoria;
    IF v_total>0 THEN
      RAISE_APPLICATION_ERROR(-20918,'La convocatoria tiene solicitudes registradas');
    END IF;

    -- La unica regla que bloquea la eliminacion son las solicitudes. Si la
    -- convocatoria nunca se uso, sus registros de historial y sus montos se
    -- retiran junto con ella. Los triggers de inmutabilidad y plazo aceptan
    -- estas bajas mientras la convocatoria este marcada como "en baja".
    g_baja_convocatoria := p_convocatoria;
    DELETE FROM Historial_Convocatorias
     WHERE id_convocatoria=p_convocatoria;
    -- Equipo 4: retirar historial de montos antes de borrar Convocatorias_TipoSolicitudes (FK fk_hmc_cts).
    DELETE FROM Historial_Montos_Convocatoria
     WHERE id_convocatoria=p_convocatoria;
    DELETE FROM Convocatorias_TipoSolicitudes
     WHERE id_convocatoria=p_convocatoria;
    DELETE FROM Convocatorias
     WHERE id_convocatoria=p_convocatoria;
    g_baja_convocatoria := NULL;
  EXCEPTION
    WHEN OTHERS THEN
      g_baja_convocatoria := NULL;
      ROLLBACK TO sp_eliminar_conv_e4;
      RAISE;
  END;

  PROCEDURE actualizar_convocatoria(p_id_administrador VARCHAR2,p_convocatoria NUMBER,
    p_inicio DATE,p_fin DATE,p_limite_autorizacion DATE,p_limite_aplicacion DATE,
    p_monto_trabajador NUMBER,p_monto_homologado NUMBER,
    p_fechas_mod OUT NUMBER,p_trabajador_mod OUT NUMBER,p_homologado_mod OUT NUMBER) IS
    c Convocatorias%ROWTYPE;
    v_trab_actual NUMBER;
    v_hom_actual NUMBER;
  BEGIN
    SAVEPOINT sp_act_conv_e4;
    PKG_SOLICITUDES_CORE.validar_administrador(p_id_administrador);
    BEGIN
      SELECT * INTO c FROM Convocatorias WHERE id_convocatoria=p_convocatoria FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20915,'Convocatoria no registrada');
    END;
    BEGIN
      SELECT monto_deduccion INTO v_trab_actual
        FROM Convocatorias_TipoSolicitudes
       WHERE id_convocatoria=p_convocatoria AND id_tipo_solicitud=1 FOR UPDATE;
      SELECT monto_deduccion INTO v_hom_actual
        FROM Convocatorias_TipoSolicitudes
       WHERE id_convocatoria=p_convocatoria AND id_tipo_solicitud=2 FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20887,'Tipo no configurado en convocatoria');
    END;
    IF p_inicio IS NULL OR p_fin IS NULL OR p_limite_autorizacion IS NULL OR p_limite_aplicacion IS NULL THEN
      RAISE_APPLICATION_ERROR(-20883,'Orden de fechas invalido');
    END IF;
    IF p_monto_trabajador IS NULL OR p_monto_homologado IS NULL THEN
      RAISE_APPLICATION_ERROR(-20886,'Monto invalido');
    END IF;
    p_fechas_mod:=0;
    p_trabajador_mod:=0;
    p_homologado_mod:=0;
    IF TRUNC(p_inicio)<>TRUNC(c.fecha_inicio_solicitudes)
       OR TRUNC(p_fin)<>TRUNC(c.fecha_fin_solicitudes)
       OR TRUNC(p_limite_autorizacion)<>TRUNC(c.fecha_limite_autorizacion)
       OR TRUNC(p_limite_aplicacion)<>TRUNC(c.fecha_limite_aplicacion) THEN
      actualizar_fechas_convocatoria(p_id_administrador,p_convocatoria,
        p_inicio,p_fin,p_limite_autorizacion,p_limite_aplicacion);
      p_fechas_mod:=1;
    END IF;
    IF v_trab_actual<>p_monto_trabajador THEN
      actualizar_monto_oficial(p_id_administrador,p_convocatoria,1,p_monto_trabajador);
      p_trabajador_mod:=1;
    END IF;
    IF v_hom_actual<>p_monto_homologado THEN
      actualizar_monto_oficial(p_id_administrador,p_convocatoria,2,p_monto_homologado);
      p_homologado_mod:=1;
    END IF;
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK TO sp_act_conv_e4;
      RAISE;
END;
-- listar_historial_montos (Equipo 4): devuelve en p_resultado el historial
  -- de cambios de montos oficiales de una convocatoria.
  --   - Valida que quien consulta sea administrador.
  --   - Si la convocatoria no existe lanza -20915.
  --   - Une Tipo_Solicitudes (nombre del tipo) y Administradores (nombre
  --     completo) y ordena del cambio mas reciente al mas antiguo.
  -- Lo usa ConvocatoriaGestionRepository.listarHistorialMontos.
  PROCEDURE listar_historial_montos(p_id_administrador VARCHAR2,p_convocatoria NUMBER,
    p_resultado OUT SYS_REFCURSOR) IS
    v_n NUMBER;
  BEGIN
    PKG_SOLICITUDES_CORE.validar_administrador(p_id_administrador);
    SELECT COUNT(*) INTO v_n FROM Convocatorias WHERE id_convocatoria=p_convocatoria;
    IF v_n<>1 THEN RAISE_APPLICATION_ERROR(-20915,'Convocatoria no registrada'); END IF;
    OPEN p_resultado FOR
      SELECT h.id_historial_monto,h.id_convocatoria,h.id_tipo_solicitud,
             t.nombre AS tipo_solicitud_nombre,h.id_administrador,
             TRIM(adm.nombre||' '||adm.primer_apellido||
               CASE WHEN adm.segundo_apellido IS NOT NULL THEN ' '||adm.segundo_apellido ELSE '' END) AS administrador_nombre,
             h.fecha_registro,h.monto_anterior,h.monto_nuevo
      FROM Historial_Montos_Convocatoria h
      JOIN Tipo_Solicitudes t ON t.id_tipo_solicitud=h.id_tipo_solicitud
      LEFT JOIN Administradores adm ON adm.id_administrador=h.id_administrador
      WHERE h.id_convocatoria=p_convocatoria
      ORDER BY h.fecha_registro DESC,h.id_historial_monto DESC;
  END;
END PKG_ADMINISTRADOR;
/

-- ============================================================================
-- TRIGGERS QUE CONSULTAN PKG_ADMINISTRADOR
-- Se crean aqui (no en 02) porque la funcion existe con el paquete.
-- ============================================================================
-- El historial sigue siendo inmutable, salvo cuando la baja de la propia
-- convocatoria esta en curso (sin solicitudes registradas).
CREATE OR REPLACE TRIGGER trg_hist_convocatorias_inmutable
BEFORE UPDATE OR DELETE ON Historial_Convocatorias
FOR EACH ROW
BEGIN
  IF UPDATING OR NOT PKG_ADMINISTRADOR.convocatoria_en_baja(:OLD.id_convocatoria) THEN
    RAISE_APPLICATION_ERROR(-20072,'Historial de convocatorias inmutable');
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_hist_montos_inmutable
BEFORE UPDATE OR DELETE ON Historial_Montos_Convocatoria
FOR EACH ROW
BEGIN
  IF UPDATING OR NOT PKG_ADMINISTRADOR.convocatoria_en_baja(:OLD.id_convocatoria) THEN
    RAISE_APPLICATION_ERROR(-20076,'Historial de montos inmutable');
  END IF;
END;
/

-- Protege la modificacion directa de montos oficiales despues del plazo;
-- permite retirarlos cuando se elimina la convocatoria completa.
CREATE OR REPLACE TRIGGER trg_cts_plazo
BEFORE INSERT OR UPDATE OR DELETE ON Convocatorias_TipoSolicitudes
FOR EACH ROW
DECLARE
  v_limite DATE;
  v_convocatoria NUMBER;
BEGIN
  IF UPDATING AND (:NEW.id_convocatoria IS NULL OR :NEW.id_tipo_solicitud IS NULL
     OR :NEW.id_convocatoria<>:OLD.id_convocatoria OR :NEW.id_tipo_solicitud<>:OLD.id_tipo_solicitud) THEN
    RAISE_APPLICATION_ERROR(-20077,'La clave de configuracion de montos es inmutable');
  END IF;
  IF DELETING THEN
    v_convocatoria := :OLD.id_convocatoria;
    IF PKG_ADMINISTRADOR.convocatoria_en_baja(v_convocatoria) THEN
      RETURN;
    END IF;
  ELSE
    v_convocatoria := :NEW.id_convocatoria;
  END IF;
  SELECT fecha_limite_autorizacion INTO v_limite FROM Convocatorias
   WHERE id_convocatoria=v_convocatoria;
  IF TRUNC(SYSDATE)>TRUNC(v_limite) THEN
    RAISE_APPLICATION_ERROR(-20073,'Plazo de configuracion de deducciones cerrado');
  END IF;
END;
/

-- ============================================================================
-- COMPROBACION Y PERMISOS (solo los tres paquetes publicos)
-- ============================================================================
PROMPT ===== COMPROBAR COMPILACION =====
DECLARE n NUMBER;
BEGIN
 SELECT COUNT(*) INTO n FROM USER_OBJECTS
  WHERE OBJECT_NAME IN ('PKG_SOLICITUDES_CORE','PKG_ESTUDIANTE','PKG_ASPIRANTE','PKG_ADMINISTRADOR')
    AND STATUS<>'VALID';
 IF n>0 THEN RAISE_APPLICATION_ERROR(-20830,'Objetos INVALID: consultar USER_ERRORS'); END IF;
 SELECT COUNT(*) INTO n FROM USER_ERRORS
  WHERE NAME IN ('PKG_SOLICITUDES_CORE','PKG_ESTUDIANTE','PKG_ASPIRANTE','PKG_ADMINISTRADOR');
 IF n>0 THEN RAISE_APPLICATION_ERROR(-20831,'Errores de compilacion: consultar USER_ERRORS'); END IF;
 DBMS_OUTPUT.PUT_LINE('OK: cuatro paquetes compilados');
END;
/
PROMPT ===== CONCEDER EXECUTE SOLO A SAR_BACKEND =====
GRANT EXECUTE ON PKG_ESTUDIANTE TO &&ORACLE_BACKEND_USER;
GRANT EXECUTE ON PKG_ADMINISTRADOR TO &&ORACLE_BACKEND_USER;
GRANT EXECUTE ON PKG_ASPIRANTE TO &&ORACLE_BACKEND_USER;
COLUMN GRANTEE FORMAT A30
COLUMN TABLE_NAME FORMAT A30
COLUMN PRIVILEGE FORMAT A12
SELECT GRANTEE,TABLE_NAME,PRIVILEGE FROM USER_TAB_PRIVS_MADE
 WHERE TABLE_NAME IN ('PKG_ESTUDIANTE','PKG_ADMINISTRADOR','PKG_ASPIRANTE','PKG_SOLICITUDES_CORE')
 ORDER BY GRANTEE,TABLE_NAME;
PROMPT ===== PAQUETES BASE Y PERMISOS CONFIGURADOS =====

-- ============================================================================
-- PAQUETE PUBLICO DEL FORMULARIO DINAMICO
-- ============================================================================
CREATE OR REPLACE PACKAGE PKG_FORMULARIO AUTHID DEFINER AS
-- Exactamente uno de los dos origenes debe venir informado:
--   estudiante: p_control            (p_ficha, p_periodo y p_anio nulos)
--   aspirante : p_ficha,p_periodo,p_anio (p_control nulo)
PROCEDURE convocatorias_abiertas(p_control IN VARCHAR2,p_ficha IN VARCHAR2,
  p_periodo IN NUMBER,p_anio IN NUMBER,p_resultado OUT SYS_REFCURSOR);
PROCEDURE obtener_formulario(p_convocatoria IN NUMBER,p_tipo IN NUMBER,
  p_formulario OUT SYS_REFCURSOR,p_preguntas OUT SYS_REFCURSOR,p_opciones OUT SYS_REFCURSOR);
PROCEDURE mis_respuestas(p_control IN VARCHAR2,p_ficha IN VARCHAR2,
  p_periodo IN NUMBER,p_anio IN NUMBER,p_solicitud IN NUMBER,
  p_datos OUT SYS_REFCURSOR,p_respuestas OUT SYS_REFCURSOR);
-- El cliente (backend) controla COMMIT/ROLLBACK.
PROCEDURE crear_solicitud(p_control IN VARCHAR2,p_ficha IN VARCHAR2,
  p_periodo IN NUMBER,p_anio IN NUMBER,p_convocatoria IN NUMBER,p_tipo IN NUMBER,
  p_formulario IN NUMBER,p_respuestas IN CLOB,p_id OUT NUMBER);
END PKG_FORMULARIO;
/
CREATE OR REPLACE PACKAGE BODY PKG_FORMULARIO AS
PROCEDURE validar_origen(p_control VARCHAR2,p_ficha VARCHAR2,p_periodo NUMBER,p_anio NUMBER) IS
BEGIN
 IF (p_control IS NULL AND p_ficha IS NULL) OR (p_control IS NOT NULL AND p_ficha IS NOT NULL) THEN
  RAISE_APPLICATION_ERROR(-20942,'Origen de solicitante invalido');
 END IF;
 IF p_control IS NOT NULL THEN
  PKG_SOLICITUDES_CORE.validar_estudiante(p_control);
 ELSE
  PKG_SOLICITUDES_CORE.validar_aspirante_identidad(p_ficha,p_periodo,p_anio);
 END IF;
END;

PROCEDURE convocatorias_abiertas(p_control IN VARCHAR2,p_ficha IN VARCHAR2,
  p_periodo IN NUMBER,p_anio IN NUMBER,p_resultado OUT SYS_REFCURSOR) IS
BEGIN
 validar_origen(p_control,p_ficha,p_periodo,p_anio);
 OPEN p_resultado FOR
  SELECT c.id_convocatoria,c.id_periodo,c.anio,
         c.fecha_inicio_solicitudes,c.fecha_fin_solicitudes,
         ct.id_tipo_solicitud,t.nombre AS nombre_tipo,f.id_formulario,
         s.id_solicitud,s.id_estatus_solicitud
    FROM Convocatorias c
    JOIN Convocatorias_TipoSolicitudes ct ON ct.id_convocatoria=c.id_convocatoria
    JOIN Tipo_Solicitudes t ON t.id_tipo_solicitud=ct.id_tipo_solicitud
    JOIN Formularios f ON f.id_tipo_solicitud=ct.id_tipo_solicitud
    LEFT JOIN Solicitudes s ON s.id_convocatoria=c.id_convocatoria
         AND ((p_control IS NOT NULL AND s.num_control=p_control AND s.ficha IS NULL)
           OR (p_ficha IS NOT NULL AND s.num_control IS NULL AND s.ficha=p_ficha
               AND s.periodo=p_periodo AND s.anio=p_anio))
   WHERE TRUNC(SYSDATE) BETWEEN TRUNC(c.fecha_inicio_solicitudes) AND TRUNC(c.fecha_fin_solicitudes)
     AND (p_control IS NOT NULL OR (c.id_periodo=p_periodo AND c.anio=p_anio))
   ORDER BY c.id_convocatoria,ct.id_tipo_solicitud;
END;

PROCEDURE obtener_formulario(p_convocatoria IN NUMBER,p_tipo IN NUMBER,
  p_formulario OUT SYS_REFCURSOR,p_preguntas OUT SYS_REFCURSOR,p_opciones OUT SYS_REFCURSOR) IS
 v_form NUMBER;
BEGIN
 BEGIN
  SELECT id_formulario INTO v_form FROM Formularios WHERE id_tipo_solicitud=p_tipo;
 EXCEPTION WHEN NO_DATA_FOUND THEN
  RAISE_APPLICATION_ERROR(-20940,'Formulario no disponible para el tipo de solicitud');
 END;
 PKG_SOLICITUDES_CORE.validar_convocatoria_formulario(p_convocatoria,p_tipo,v_form);
 OPEN p_formulario FOR
  SELECT f.id_formulario,f.nombre,f.descripcion,f.instrucciones,f.id_tipo_solicitud
    FROM Formularios f WHERE f.id_formulario=v_form;
 OPEN p_preguntas FOR
  SELECT p.id_pregunta,p.texto_pregunta,p.obligatoria,
         p.tipo_pregunta AS id_tipo_pregunta,tp.nombre AS tipo_nombre,fp.orden
    FROM Formulario_Preguntas fp
    JOIN Preguntas p ON p.id_pregunta=fp.id_pregunta
    JOIN Tipo_Preguntas tp ON tp.id_tipo_pregunta=p.tipo_pregunta
   WHERE fp.id_formulario=v_form
   ORDER BY fp.orden;
 OPEN p_opciones FOR
  SELECT o.id_opcion,o.id_pregunta,o.texto_opcion,o.orden,o.requiere_especificacion
    FROM Opciones o
    JOIN Formulario_Preguntas fp ON fp.id_pregunta=o.id_pregunta
   WHERE fp.id_formulario=v_form
   ORDER BY o.id_pregunta,o.orden;
END;

PROCEDURE mis_respuestas(p_control IN VARCHAR2,p_ficha IN VARCHAR2,
  p_periodo IN NUMBER,p_anio IN NUMBER,p_solicitud IN NUMBER,
  p_datos OUT SYS_REFCURSOR,p_respuestas OUT SYS_REFCURSOR) IS
 v_id NUMBER;
BEGIN
 validar_origen(p_control,p_ficha,p_periodo,p_anio);
 BEGIN
  SELECT s.id_solicitud INTO v_id FROM Solicitudes s
   WHERE s.id_solicitud=p_solicitud
     AND ((p_control IS NOT NULL AND s.num_control=p_control AND s.ficha IS NULL)
       OR (p_ficha IS NOT NULL AND s.num_control IS NULL AND s.ficha=p_ficha
           AND s.periodo=p_periodo AND s.anio=p_anio));
 EXCEPTION WHEN NO_DATA_FOUND THEN
  RAISE_APPLICATION_ERROR(-20941,'Solicitud no encontrada');
 END;
 OPEN p_datos FOR
  SELECT s.id_solicitud,s.id_convocatoria,s.id_tipo_solicitud,s.id_formulario,
         s.id_estatus_solicitud,s.fecha_solicitud,s.fecha_actualizacion,
         (SELECT h.comentario FROM Historial_Solicitudes h
           WHERE h.id_solicitud=s.id_solicitud AND h.comentario IS NOT NULL
           ORDER BY h.fecha_registro DESC,h.id_historial DESC
           FETCH FIRST 1 ROW ONLY) AS ultimo_comentario
    FROM Solicitudes s WHERE s.id_solicitud=v_id;
 OPEN p_respuestas FOR
  SELECT r.id_pregunta,r.id_opcion,r.texto_respuesta
    FROM Respuestas r WHERE r.id_solicitud=v_id
   ORDER BY r.id_pregunta;
END;

PROCEDURE crear_solicitud(p_control IN VARCHAR2,p_ficha IN VARCHAR2,
  p_periodo IN NUMBER,p_anio IN NUMBER,p_convocatoria IN NUMBER,p_tipo IN NUMBER,
  p_formulario IN NUMBER,p_respuestas IN CLOB,p_id OUT NUMBER) IS
 n NUMBER;
BEGIN
 SAVEPOINT sp_formulario_crear;
 PKG_SOLICITUDES_CORE.crear(p_control,p_ficha,p_periodo,p_anio,
   p_convocatoria,p_tipo,p_formulario,p_respuestas,p_id);
 SELECT COUNT(*) INTO n FROM Historial_Solicitudes WHERE id_solicitud=p_id;
 IF n=0 THEN
  PKG_SOLICITUDES_CORE.registrar_solicitud(p_id);
 END IF;
EXCEPTION WHEN OTHERS THEN
 ROLLBACK TO sp_formulario_crear;
 RAISE;
END;
END PKG_FORMULARIO;
/

PROMPT ===== COMPROBAR COMPILACION DE PKG_FORMULARIO =====
DECLARE n NUMBER;
BEGIN
SELECT COUNT(*) INTO n FROM USER_OBJECTS
 WHERE OBJECT_NAME='PKG_FORMULARIO' AND STATUS<>'VALID';
IF n>0 THEN RAISE_APPLICATION_ERROR(-20943,'PKG_FORMULARIO INVALID: consultar USER_ERRORS'); END IF;
SELECT COUNT(*) INTO n FROM USER_ERRORS WHERE NAME='PKG_FORMULARIO';
IF n>0 THEN RAISE_APPLICATION_ERROR(-20943,'Errores de compilacion: consultar USER_ERRORS'); END IF;
DBMS_OUTPUT.PUT_LINE('OK: PKG_FORMULARIO compilado');
END;
/
GRANT EXECUTE ON PKG_FORMULARIO TO &&ORACLE_BACKEND_USER;
SELECT GRANTEE,TABLE_NAME,PRIVILEGE FROM USER_TAB_PRIVS_MADE
WHERE TABLE_NAME='PKG_FORMULARIO' ORDER BY GRANTEE;
PROMPT ===== CINCO PAQUETES Y PERMISOS CONFIGURADOS =====
EXIT SUCCESS
