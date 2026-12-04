-- ============================================================================
-- Pruebas automatizadas de reglas de negocio PL/SQL (SAReduccion)
-- Ejecutar como SA_REDUCCION en XEPDB1:
--   sqlplus -L -s SA_REDUCCION/<pw>@//localhost:1521/XEPDB1 @reglas-negocio-test.sql
-- No deja datos residuales: crea un estudiante temporal dentro de la misma
-- transaccion y ejecuta ROLLBACK al finalizar (y ante cualquier SQLERROR).
-- ============================================================================
SET VERIFY OFF
SET SQLBLANKLINES ON
SET SERVEROUTPUT ON SIZE UNLIMITED
WHENEVER OSERROR EXIT FAILURE
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
PROMPT ===== PRUEBAS REGLAS DE NEGOCIO PL/SQL =====

DECLARE
  v_conv NUMBER;
  v_mr NUMBER;
  v_mi NUMBER;
  v_p1 NUMBER; v_p2 NUMBER; v_p3 NUMBER;
  v_p5 NUMBER; v_p6 NUMBER; v_p7 NUMBER; v_p8 NUMBER;
  v_p9 NUMBER; v_p10 NUMBER; v_p11 NUMBER; v_p12 NUMBER;
  v_p13 NUMBER; v_p14 NUMBER; v_p15 NUMBER;
  v_p17 NUMBER; v_p18 NUMBER; v_p19 NUMBER; v_p20 NUMBER;
  v_p21 NUMBER; v_p22 NUMBER; v_p23 NUMBER;
  v_o1 NUMBER; v_o2 NUMBER; v_o3 NUMBER; v_o5 NUMBER;
  v_oact NUMBER; v_oant NUMBER; v_odoc NUMBER; v_otip NUMBER; v_odat NUMBER; v_odec NUMBER;
  v_ohvig NUMBER; v_ohant NUMBER; v_ohact NUMBER; v_ohtip NUMBER; v_ohdat NUMBER; v_ohdec NUMBER;
  v_sol NUMBER;
  v_sol_dup NUMBER;
  v_sol_aspirante NUMBER;
  v_ded NUMBER;
  v_hist NUMBER;
  v_est NUMBER;
  v_monto_pago NUMBER;
  v_monto_orig NUMBER;
  v_monto_nuevo NUMBER := 777.00;
  v_final NUMBER;
  v_admin_ded VARCHAR2(10);
  v_ficha VARCHAR2(18);
  v_per NUMBER;
  v_anio NUMBER;
  v_conv_tmp NUMBER;
  v_n NUMBER;
  v_n2 NUMBER;
  v_json_f1 CLOB;
  v_json_f2 CLOB;
  v_json_mixta CLOB;

  PROCEDURE ok(p_cond BOOLEAN, p_nombre VARCHAR2) IS
  BEGIN
    IF p_cond IS NULL OR NOT p_cond THEN
      RAISE_APPLICATION_ERROR(-20990, 'Prueba fallida: ' || p_nombre);
    END IF;
    DBMS_OUTPUT.PUT_LINE('OK: ' || p_nombre);
  END;
BEGIN
  IF SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'SA_REDUCCION' OR
     SYS_CONTEXT('USERENV', 'CON_NAME') <> 'XEPDB1' THEN
    RAISE_APPLICATION_ERROR(-20801, 'Ejecutar como SA_REDUCCION en XEPDB1');
  END IF;

  -- Buscar convocatoria abierta (900002 del seed) y catalogo de preguntas/montos.
  SELECT id_convocatoria INTO v_conv
    FROM Convocatorias
   WHERE TRUNC(SYSDATE) BETWEEN TRUNC(fecha_inicio_solicitudes) AND TRUNC(fecha_fin_solicitudes)
   FETCH FIRST 1 ROW ONLY;

  SELECT MAX(id_monto_inscripcion) INTO v_mi FROM Monto_Inscripciones;
  SELECT MAX(id_monto_reinscripcion) INTO v_mr FROM Monto_Reinscripciones;
  SELECT monto_pago INTO v_monto_pago FROM Monto_Reinscripciones WHERE id_monto_reinscripcion = v_mr;
  SELECT monto_deduccion INTO v_monto_orig
    FROM Convocatorias_TipoSolicitudes
   WHERE id_convocatoria = v_conv AND id_tipo_solicitud = 2;

  SELECT id_pregunta INTO v_p1 FROM Preguntas WHERE texto_pregunta = 'Clave del trabajador';
  SELECT id_pregunta INTO v_p2 FROM Preguntas WHERE texto_pregunta = 'Nombre completo del trabajador';
  SELECT id_pregunta INTO v_p3 FROM Preguntas WHERE texto_pregunta = 'Parentesco con el trabajador';
  SELECT id_pregunta INTO v_p5 FROM Preguntas WHERE texto_pregunta = 'Clave del trabajador homologado';
  SELECT id_pregunta INTO v_p6 FROM Preguntas WHERE texto_pregunta = 'Nombre completo del trabajador homologado';
  SELECT id_pregunta INTO v_p7 FROM Preguntas WHERE texto_pregunta = 'Parentesco con el trabajador homologado';
  SELECT id_pregunta INTO v_p8 FROM Preguntas WHERE texto_pregunta = 'Cuenta con comprobante de homologacion';
  SELECT id_pregunta INTO v_p9 FROM Preguntas WHERE texto_pregunta = 'Área o departamento donde labora el trabajador';
  SELECT id_pregunta INTO v_p10 FROM Preguntas WHERE texto_pregunta = '¿El trabajador se encuentra activo?';
  SELECT id_pregunta INTO v_p11 FROM Preguntas WHERE texto_pregunta = 'Antigüedad del trabajador en la institución';
  SELECT id_pregunta INTO v_p12 FROM Preguntas WHERE texto_pregunta = '¿Cuenta con documento que acredite el parentesco?';
  SELECT id_pregunta INTO v_p13 FROM Preguntas WHERE texto_pregunta = 'Documento que acredita el parentesco';
  SELECT id_pregunta INTO v_p14 FROM Preguntas WHERE texto_pregunta = 'Los datos del trabajador coinciden con el documento de parentesco';
  SELECT id_pregunta INTO v_p15 FROM Preguntas WHERE texto_pregunta = '¿Confirma que la información proporcionada es verdadera?';
  SELECT id_pregunta INTO v_p17 FROM Preguntas WHERE texto_pregunta = 'Institución o dependencia que emitió la homologación';
  SELECT id_pregunta INTO v_p18 FROM Preguntas WHERE texto_pregunta = '¿El documento de homologación se encuentra vigente?';
  SELECT id_pregunta INTO v_p19 FROM Preguntas WHERE texto_pregunta = 'Antigüedad del trabajador homologado en la institución';
  SELECT id_pregunta INTO v_p20 FROM Preguntas WHERE texto_pregunta = '¿El trabajador homologado se encuentra activo?';
  SELECT id_pregunta INTO v_p21 FROM Preguntas WHERE texto_pregunta = 'Documento que acredita el parentesco con el trabajador homologado';
  SELECT id_pregunta INTO v_p22 FROM Preguntas WHERE texto_pregunta = 'Los datos del trabajador homologado coinciden con el documento de parentesco';
  SELECT id_pregunta INTO v_p23 FROM Preguntas WHERE texto_pregunta = '¿Confirma que la información del trabajador homologado es verdadera?';

  SELECT id_opcion INTO v_o1 FROM Opciones WHERE id_pregunta = v_p3 AND orden = 1;
  SELECT id_opcion INTO v_o2 FROM Opciones WHERE id_pregunta = v_p3 AND orden = 2;
  SELECT id_opcion INTO v_o3 FROM Opciones WHERE id_pregunta = v_p7 AND orden = 1;
  SELECT id_opcion INTO v_o5 FROM Opciones WHERE id_pregunta = v_p8 AND orden = 1;
  SELECT id_opcion INTO v_oact FROM Opciones WHERE id_pregunta = v_p10 AND orden = 1;
  SELECT id_opcion INTO v_oant FROM Opciones WHERE id_pregunta = v_p11 AND orden = 3;
  SELECT id_opcion INTO v_odoc FROM Opciones WHERE id_pregunta = v_p12 AND orden = 1;
  SELECT id_opcion INTO v_otip FROM Opciones WHERE id_pregunta = v_p13 AND orden = 1;
  SELECT id_opcion INTO v_odat FROM Opciones WHERE id_pregunta = v_p14 AND orden = 1;
  SELECT id_opcion INTO v_odec FROM Opciones WHERE id_pregunta = v_p15 AND orden = 1;
  SELECT id_opcion INTO v_ohvig FROM Opciones WHERE id_pregunta = v_p18 AND orden = 1;
  SELECT id_opcion INTO v_ohant FROM Opciones WHERE id_pregunta = v_p19 AND orden = 3;
  SELECT id_opcion INTO v_ohact FROM Opciones WHERE id_pregunta = v_p20 AND orden = 1;
  SELECT id_opcion INTO v_ohtip FROM Opciones WHERE id_pregunta = v_p21 AND orden = 1;
  SELECT id_opcion INTO v_ohdat FROM Opciones WHERE id_pregunta = v_p22 AND orden = 1;
  SELECT id_opcion INTO v_ohdec FROM Opciones WHERE id_pregunta = v_p23 AND orden = 1;

  v_json_f1 := '[{"id_pregunta":' || v_p1 || ',"texto_respuesta":"CLV-TEST"},' ||
               '{"id_pregunta":' || v_p2 || ',"texto_respuesta":"Trabajador Test"},' ||
               '{"id_pregunta":' || v_p3 || ',"id_opcion":' || v_o1 || '},' ||
               '{"id_pregunta":' || v_p9 || ',"texto_respuesta":"Servicios Escolares"},' ||
               '{"id_pregunta":' || v_p10 || ',"id_opcion":' || v_oact || '},' ||
               '{"id_pregunta":' || v_p11 || ',"id_opcion":' || v_oant || '},' ||
               '{"id_pregunta":' || v_p12 || ',"id_opcion":' || v_odoc || '},' ||
               '{"id_pregunta":' || v_p13 || ',"id_opcion":' || v_otip || '},' ||
               '{"id_pregunta":' || v_p14 || ',"id_opcion":' || v_odat || '},' ||
               '{"id_pregunta":' || v_p15 || ',"id_opcion":' || v_odec || '}]';

  v_json_f2 := '[{"id_pregunta":' || v_p5 || ',"texto_respuesta":"CLV-H-TEST"},' ||
               '{"id_pregunta":' || v_p6 || ',"texto_respuesta":"Homologado Test"},' ||
               '{"id_pregunta":' || v_p7 || ',"id_opcion":' || v_o3 || '},' ||
               '{"id_pregunta":' || v_p8 || ',"id_opcion":' || v_o5 || '},' ||
               '{"id_pregunta":' || v_p17 || ',"texto_respuesta":"Dependencia Test"},' ||
               '{"id_pregunta":' || v_p18 || ',"id_opcion":' || v_ohvig || '},' ||
               '{"id_pregunta":' || v_p19 || ',"id_opcion":' || v_ohant || '},' ||
               '{"id_pregunta":' || v_p20 || ',"id_opcion":' || v_ohact || '},' ||
               '{"id_pregunta":' || v_p21 || ',"id_opcion":' || v_ohtip || '},' ||
               '{"id_pregunta":' || v_p22 || ',"id_opcion":' || v_ohdat || '},' ||
               '{"id_pregunta":' || v_p23 || ',"id_opcion":' || v_ohdec || '}]';

  -- Igual que v_json_f1, pero el parentesco usa la opcion que exige
  -- especificacion sin enviar texto: el trigger debe rechazar la respuesta.
  v_json_mixta := '[{"id_pregunta":' || v_p1 || ',"texto_respuesta":"CLV"},' ||
               '{"id_pregunta":' || v_p2 || ',"texto_respuesta":"Nom"},' ||
               '{"id_pregunta":' || v_p3 || ',"id_opcion":' || v_o2 || '},' ||
               '{"id_pregunta":' || v_p9 || ',"texto_respuesta":"Servicios Escolares"},' ||
               '{"id_pregunta":' || v_p10 || ',"id_opcion":' || v_oact || '},' ||
               '{"id_pregunta":' || v_p11 || ',"id_opcion":' || v_oant || '},' ||
               '{"id_pregunta":' || v_p12 || ',"id_opcion":' || v_odoc || '},' ||
               '{"id_pregunta":' || v_p13 || ',"id_opcion":' || v_otip || '},' ||
               '{"id_pregunta":' || v_p14 || ',"id_opcion":' || v_odat || '},' ||
               '{"id_pregunta":' || v_p15 || ',"id_opcion":' || v_odec || '}]';

  -- Estudiante temporal (se revertira con el ROLLBACK final).
  INSERT INTO Estudiantes(numero_control, nombre, primer_apellido, segundo_apellido, carrera, semestre)
  VALUES('T9999999', 'Prueba', 'Reglas', 'Negocio', 'Ingenieria en Sistemas', 5);

  BEGIN
    INSERT INTO Solicitudes(num_control,id_convocatoria,id_tipo_solicitud,id_formulario,id_estatus_solicitud)
    VALUES ('T9999999',v_conv,1,1,5);
    ok(FALSE, '1 previo. alta en estado APLICADO debe rechazarse');
  EXCEPTION WHEN OTHERS THEN
    ok(SQLCODE = -20008, '1 previo. alta exige estado PENDIENTE (-20008)');
  END;

  -- 1. Crear solicitud inicial via PKG_FORMULARIO -> estado PENDIENTE e historial inicial.
  PKG_FORMULARIO.crear_solicitud('T9999999', NULL, NULL, NULL, v_conv, 1, 1, v_json_f1, v_sol);
  SELECT id_estatus_solicitud INTO v_est FROM Solicitudes WHERE id_solicitud = v_sol;
  SELECT COUNT(*) INTO v_hist FROM Historial_Solicitudes WHERE id_solicitud = v_sol AND id_estatus = 1;
  ok(v_est = 1 AND v_hist = 1, '1. crear_solicitud registra PENDIENTE con historial inicial');

  -- 2. Unicidad por convocatoria.
  BEGIN
    PKG_FORMULARIO.crear_solicitud('T9999999', NULL, NULL, NULL, v_conv, 1, 1, v_json_f1, v_sol_dup);
    ok(FALSE, '2. segunda solicitud en misma convocatoria debe fallar');
  EXCEPTION WHEN OTHERS THEN
    ok(SQLCODE = -1, '2. rechaza segunda solicitud en misma convocatoria (ORA-00001)');
  END;

  -- 4. Retiro de solicitud PENDIENTE y bloqueo de doble retiro.
  PKG_ESTUDIANTE.retirar_solicitud('T9999999', v_sol);
  SELECT id_estatus_solicitud INTO v_est FROM Solicitudes WHERE id_solicitud = v_sol;
  ok(v_est = 6, '4a. retirar_solicitud cambia estado a RETIRADO (6)');

  BEGIN
    PKG_ESTUDIANTE.retirar_solicitud('T9999999', v_sol);
    ok(FALSE, '4b. segundo retiro debe rechazarse');
  EXCEPTION WHEN OTHERS THEN
    ok(SQLCODE = -20859, '4b. rechaza retiro de solicitud no pendiente (-20859)');
  END;

  -- 3a. El reenvio valida las preguntas obligatorias desde RETIRADO.
  BEGIN
    PKG_ESTUDIANTE.reenviar_solicitud('T9999999', v_sol, 1, 1, '[{"id_pregunta":' || v_p1 || ',"texto_respuesta":"X"}]');
    ok(FALSE, '3a. debe rechazar pregunta obligatoria omitida');
  EXCEPTION WHEN OTHERS THEN
    ok(SQLCODE = -20855, '3a. valida obligatoriedad de preguntas');
  END;

  -- 5. Validaciones de respuesta al reenviar (pregunta ajena y mixta sin especificacion).
  BEGIN
    PKG_ESTUDIANTE.reenviar_solicitud('T9999999', v_sol, 1, 1,
      '[{"id_pregunta":' || v_p5 || ',"texto_respuesta":"Ajena"}]');
    ok(FALSE, '5a. pregunta ajena al formulario debe rechazarse');
  EXCEPTION WHEN OTHERS THEN
    ok(SQLCODE = -20854, '5a. rechaza pregunta ajena al formulario (-20854)');
  END;

  BEGIN
    PKG_ESTUDIANTE.reenviar_solicitud('T9999999', v_sol, 1, 1, v_json_mixta);
    ok(FALSE, '5b. opcion mixta sin especificacion debe rechazarse');
  EXCEPTION WHEN OTHERS THEN
    ok(SQLCODE = -20017, '5b. trigger exige especificacion en opcion mixta (-20017)');
  END;

  BEGIN
    PKG_ESTUDIANTE.reenviar_solicitud('T9999999', v_sol, 1, 1,
      REPLACE(v_json_f1, '"texto_respuesta":"CLV-TEST"', '"texto_respuesta":{"dato":"CLV-TEST"}'));
    ok(FALSE, '5c. texto JSON no escalar debe rechazarse');
  EXCEPTION WHEN OTHERS THEN
    ok(SQLCODE = -40456, '5c. rechaza objeto en texto_respuesta (-40456)');
  END;

  BEGIN
    PKG_ESTUDIANTE.reenviar_solicitud('T9999999', v_sol, 1, 1,
      REPLACE(v_json_f1, 'CLV-TEST', ' \t\n '));
    ok(FALSE, '5d. respuesta abierta en blanco debe rechazarse');
  EXCEPTION WHEN OTHERS THEN
    ok(SQLCODE = -20010, '5d. rechaza espacios, tabuladores y saltos en respuesta (-20010)');
  END;

  -- 6. Reenvio valido cambiando tipo 1 -> 2 conserva el mismo ID y reemplaza respuestas.
  PKG_ESTUDIANTE.reenviar_solicitud('T9999999', v_sol, 2, 2, v_json_f2);
  SELECT id_estatus_solicitud INTO v_est FROM Solicitudes WHERE id_solicitud = v_sol;
  SELECT COUNT(*) INTO v_n FROM Respuestas WHERE id_solicitud = v_sol AND id_pregunta IN (v_p5, v_p6, v_p7, v_p8);
  ok(v_est = 1 AND v_n = 4, '6. reenvio cambia tipo 1->2, conserva ID, regresa a PENDIENTE y reemplaza respuestas');

  -- 7. Rechazo administrativo exige comentario y permite reenvio posterior.
  BEGIN
    PKG_ADMINISTRADOR.rechazar_solicitud('SA01', v_sol, ' ' || CHR(9) || CHR(10));
    ok(FALSE, '7a. rechazo sin comentario debe rechazarse');
  EXCEPTION WHEN OTHERS THEN
    ok(SQLCODE = -20874, '7a. rechazo exige comentario (-20874)');
  END;

  PKG_ADMINISTRADOR.rechazar_solicitud('SA01', v_sol, 'Falta comprobante oficial');
  SELECT id_estatus_solicitud INTO v_est FROM Solicitudes WHERE id_solicitud = v_sol;
  ok(v_est = 3, '7b. rechazar_solicitud cambia a RECHAZADO (3)');

  PKG_ESTUDIANTE.reenviar_solicitud('T9999999', v_sol, 2, 2, v_json_f2);
  SELECT id_estatus_solicitud INTO v_est FROM Solicitudes WHERE id_solicitud = v_sol;
  ok(v_est = 1, '7c. reenvio desde RECHAZADO vuelve a PENDIENTE (1)');

  -- 8. Autorizar deduccion y prohibir retiro por estudiante.
  BEGIN
    PKG_ADMINISTRADOR.autorizar_deduccion('SA01', v_sol, v_mi, NULL, NULL, v_ded);
    ok(FALSE, '8 previo. estudiante con monto de inscripcion debe rechazarse');
  EXCEPTION WHEN OTHERS THEN
    ok(SQLCODE = -20876, '8 previo. estudiante requiere monto de reinscripcion (-20876)');
  END;

  PKG_ADMINISTRADOR.autorizar_deduccion('SA01', v_sol, NULL, v_mr, NULL, v_ded);
  SELECT estatus_deduccion, monto_final, id_administrador
    INTO v_est, v_final, v_admin_ded
    FROM Deducciones_autorizadas
   WHERE id_deduccion_autorizada = v_ded;
  ok(v_est = 2 AND v_final = (v_monto_pago - v_monto_orig) AND v_admin_ded = 'SA01',
    '8a. autorizar_deduccion calcula monto_final y asigna autorizante SA01');

  BEGIN
    PKG_ESTUDIANTE.retirar_solicitud('T9999999', v_sol);
    ok(FALSE, '8b. estudiante no puede retirar solicitud AUTORIZADO');
  EXCEPTION WHEN OTHERS THEN
    ok(SQLCODE = -20859, '8b. estudiante impedido de retirar solicitud AUTORIZADO (-20859)');
  END;

  -- 9. Cancelar deduccion por SA02 conserva a SA01 como autorizante y registra SA02 en historial.
  PKG_ADMINISTRADOR.cancelar_deduccion('SA02', v_ded, 'Revision de vigencia');
  SELECT estatus_deduccion, id_administrador INTO v_est, v_admin_ded
    FROM Deducciones_autorizadas WHERE id_deduccion_autorizada = v_ded;
  SELECT COUNT(*) INTO v_n FROM Historial_Deducciones
   WHERE id_deduccion_autorizada = v_ded AND id_estatus = 4 AND id_administrador = 'SA02';
  ok(v_est = 4 AND v_admin_ded = 'SA01' AND v_n = 1,
    '9. cancelar_deduccion pasa a CANCELADO, conserva SA01 en deduccion y registra SA02 en historial');

  -- 10. Reautorizar, actualizar monto oficial y aplicar (recalculo e inmutabilidad).
  PKG_ADMINISTRADOR.autorizar_deduccion('SA01', v_sol, NULL, v_mr, 'Reautorizada', v_ded);
  FOR r IN (SELECT 500.004 monto FROM dual UNION ALL SELECT 100000000 FROM dual) LOOP
    BEGIN
      PKG_ADMINISTRADOR.actualizar_monto_oficial('SA01', v_conv, 2, r.monto);
      ok(FALSE, '10 previo. monto oficial fuera de escala o rango debe rechazarse');
    EXCEPTION WHEN OTHERS THEN
      ok(SQLCODE = -20886, '10 previo. valida escala y rango del monto oficial (-20886)');
    END;
  END LOOP;

  SAVEPOINT sp_prueba_aplicar_propia;
  PKG_ADMINISTRADOR.actualizar_monto_oficial('SA01', v_conv, 2, v_monto_pago + 1);
  BEGIN
    PKG_ESTUDIANTE.aplicar_deduccion_propia('T9999999', v_sol);
    ok(FALSE, '10 propia. descuento vigente mayor al pago debe rechazarse');
  EXCEPTION WHEN OTHERS THEN
    ok(SQLCODE = -20872, '10 propia. valida el tope con el descuento vigente (-20872)');
  END;
  SELECT id_estatus_solicitud INTO v_est FROM Solicitudes WHERE id_solicitud = v_sol;
  ok(v_est = 2, '10 propia. el descuento invalido conserva la solicitud autorizada');
  ROLLBACK TO sp_prueba_aplicar_propia;

  PKG_ADMINISTRADOR.actualizar_monto_oficial('SA01', v_conv, 2, v_monto_nuevo);
  SAVEPOINT sp_prueba_aplicar_propia;
  PKG_ESTUDIANTE.aplicar_deduccion_propia('T9999999', v_sol);
  SELECT estatus_deduccion, monto_deduccion, monto_final
    INTO v_est, v_monto_orig, v_final
    FROM Deducciones_autorizadas WHERE id_deduccion_autorizada = v_ded;
  ok(v_est = 5 AND v_monto_orig = v_monto_nuevo AND v_final = v_monto_pago - v_monto_nuevo,
    '10 propia. aplica con el saldo recalculado');
  ROLLBACK TO sp_prueba_aplicar_propia;

  PKG_ADMINISTRADOR.aplicar_deduccion('SA02', v_ded);
  SELECT estatus_deduccion, monto_deduccion, monto_final, id_administrador
    INTO v_est, v_monto_orig, v_final, v_admin_ded
    FROM Deducciones_autorizadas WHERE id_deduccion_autorizada = v_ded;
  ok(v_est = 5 AND v_monto_orig = v_monto_nuevo AND v_final = (v_monto_pago - v_monto_nuevo) AND v_admin_ded = 'SA01',
    '10a. aplicar_deduccion recalcula con monto oficial vigente y pasa a APLICADO (5)');

  BEGIN
    PKG_ADMINISTRADOR.cancelar_deduccion('SA02', v_ded, 'Intento sobre aplicada');
    ok(FALSE, '10b. deduccion APLICADO no puede cancelarse');
  EXCEPTION WHEN OTHERS THEN
    ok(SQLCODE = -20880, '10b. deduccion APLICADO es inmutable ante cancelacion (-20880)');
  END;

  -- 11. Inmutabilidad de historiales.
  BEGIN
    UPDATE Historial_Solicitudes SET comentario = 'Alterado' WHERE id_solicitud = v_sol;
    ok(FALSE, '11a. UPDATE en Historial_Solicitudes debe fallar');
  EXCEPTION WHEN OTHERS THEN
    ok(SQLCODE = -20070, '11a. Historial_Solicitudes bloquea UPDATE (-20070)');
  END;
  BEGIN
    DELETE FROM Historial_Deducciones WHERE id_deduccion_autorizada = v_ded;
    ok(FALSE, '11b. DELETE en Historial_Deducciones debe fallar');
  EXCEPTION WHEN OTHERS THEN
    ok(SQLCODE = -20071, '11b. Historial_Deducciones bloquea DELETE (-20071)');
  END;

  BEGIN
    UPDATE Historial_Montos_Convocatoria SET monto_nuevo = monto_anterior
      WHERE id_convocatoria = v_conv AND id_tipo_solicitud = 2;
    ok(FALSE, '11c. UPDATE en Historial_Montos_Convocatoria debe fallar');
  EXCEPTION WHEN OTHERS THEN
    ok(SQLCODE = -20076, '11c. Historial_Montos_Convocatoria bloquea UPDATE (-20076)');
  END;

  -- 12. Convocatorias: orden, rango academico y traslape.
  BEGIN
    PKG_ADMINISTRADOR.crear_convocatoria('SA01', 1, 2099,
      TRUNC(SYSDATE) + 10, TRUNC(SYSDATE) + 5, TRUNC(SYSDATE) + 20, TRUNC(SYSDATE) + 30, 500, 650, v_conv_tmp);
    ok(FALSE, '12a. orden de fechas invalido debe fallar');
  EXCEPTION WHEN OTHERS THEN
    ok(SQLCODE = -20911, '12a. rechaza orden de fechas invalido (-20911)');
  END;
  BEGIN
    PKG_ADMINISTRADOR.crear_convocatoria('SA01', 1, 2099,
      DATE '2099-01-01', DATE '2099-01-10', DATE '2099-01-20', DATE '2099-01-30', 500, 650, v_conv_tmp);
    ok(FALSE, '12b. fechas fuera del periodo deben rechazarse');
  EXCEPTION WHEN OTHERS THEN
    ok(SQLCODE = -20911, '12b. rechaza fechas fuera del periodo (-20911)');
  END;

  -- Simula una convocatoria historica cargada directamente con otra clave academica.
  SAVEPOINT sp_prueba_traslape;
  INSERT INTO Convocatorias(fecha_inicio_solicitudes,fecha_fin_solicitudes,
    fecha_limite_autorizacion,fecha_limite_aplicacion,id_periodo,anio)
  VALUES (DATE '2099-07-25', DATE '2099-08-02', DATE '2099-08-04', DATE '2099-08-06', 2, 2099);
  BEGIN
    PKG_ADMINISTRADOR.crear_convocatoria('SA01', 1, 2099,
      DATE '2099-08-01', DATE '2099-08-10', DATE '2099-08-20', DATE '2099-08-30', 500, 650, v_conv_tmp);
    ok(FALSE, '12c. convocatoria traslapada debe rechazarse');
  EXCEPTION WHEN OTHERS THEN
    ok(SQLCODE = -20917, '12c. rechaza convocatoria con intervalo traslapado (-20917)');
  END;
  ROLLBACK TO sp_prueba_traslape;

  -- 13. Eliminar convocatoria solo sin solicitudes; el historial no bloquea.
  BEGIN
    PKG_ADMINISTRADOR.eliminar_convocatoria('SA01', v_conv);
    ok(FALSE, '13a. no elimina convocatoria con solicitudes');
  EXCEPTION WHEN OTHERS THEN
    ok(SQLCODE = -20918, '13a. rechaza eliminacion con solicitudes (-20918)');
  END;

  PKG_ADMINISTRADOR.crear_convocatoria('SA01', 1, 2199,
    DATE '2199-08-01', DATE '2199-08-10', DATE '2199-08-20', DATE '2199-08-30',
    500, 650, v_conv_tmp);
  PKG_ADMINISTRADOR.eliminar_convocatoria('SA01', v_conv_tmp);
  SELECT COUNT(*) INTO v_n FROM Convocatorias WHERE id_convocatoria = v_conv_tmp;
  ok(v_n = 0, '13b. elimina convocatoria vacia');

  PKG_ADMINISTRADOR.crear_convocatoria('SA01', 2, 2199,
    DATE '2199-02-01', DATE '2199-02-10', DATE '2199-02-20', DATE '2199-03-01',
    500, 650, v_conv_tmp);
  BEGIN
    PKG_ADMINISTRADOR.actualizar_fechas_convocatoria('SA01', v_conv_tmp,
      NULL, DATE '2199-02-10', DATE '2199-02-20', DATE '2199-03-01');
    ok(FALSE, '13c. actualizar_fechas_convocatoria debe rechazar fecha NULL');
  EXCEPTION WHEN OTHERS THEN
    ok(SQLCODE = -20883, '13c. actualizar_fechas_convocatoria rechaza fecha NULL (-20883)');
  END;

  DECLARE
    v_fechas_mod NUMBER;
    v_trab_mod NUMBER;
    v_hom_mod NUMBER;
  BEGIN
    BEGIN
      PKG_ADMINISTRADOR.actualizar_convocatoria('SA01', v_conv_tmp,
        NULL, DATE '2199-02-10', DATE '2199-02-20', DATE '2199-03-01',
        500, 650, v_fechas_mod, v_trab_mod, v_hom_mod);
      ok(FALSE, '13c. actualizar_convocatoria debe rechazar fecha NULL');
    EXCEPTION WHEN OTHERS THEN
      ok(SQLCODE = -20883, '13c. actualizar_convocatoria rechaza fecha NULL (-20883)');
    END;
    BEGIN
      PKG_ADMINISTRADOR.actualizar_convocatoria('SA01', v_conv_tmp,
        DATE '2199-02-01', DATE '2199-02-10', DATE '2199-02-20', DATE '2199-03-01',
        500, NULL, v_fechas_mod, v_trab_mod, v_hom_mod);
      ok(FALSE, '13c. actualizar_convocatoria debe rechazar monto NULL');
    EXCEPTION WHEN OTHERS THEN
      ok(SQLCODE = -20886, '13c. actualizar_convocatoria rechaza monto NULL (-20886)');
    END;
  END;

  PKG_ADMINISTRADOR.actualizar_monto_oficial('SA01', v_conv_tmp, 2, v_monto_nuevo);
  PKG_ADMINISTRADOR.actualizar_fechas_convocatoria('SA01', v_conv_tmp,
    DATE '2199-02-02', DATE '2199-02-11', DATE '2199-02-21', DATE '2199-03-02');
  PKG_ADMINISTRADOR.eliminar_convocatoria('SA01', v_conv_tmp);
  SELECT COUNT(*) INTO v_n FROM Convocatorias WHERE id_convocatoria = v_conv_tmp;
  SELECT COUNT(*) INTO v_n2 FROM Historial_Convocatorias WHERE id_convocatoria = v_conv_tmp;
  SELECT COUNT(*) INTO v_hist FROM Historial_Montos_Convocatoria WHERE id_convocatoria = v_conv_tmp;
  ok(v_n = 0 AND v_n2 = 0 AND v_hist = 0, '13c. elimina convocatoria sin solicitudes y sus historiales');

  -- 13. Aspirante con doble periodo desambiguado a convocatoria abierta.
  PKG_ASPIRANTE.validar_aspirante('F2026A001', 'MOPA080512MDFRNN01', v_ficha, v_per, v_anio);
  ok(v_ficha = 'F2026A001' AND v_per = 2 AND v_anio = 2026,
    '14. validar_aspirante resuelve periodo abierto (2/2026)');

  INSERT INTO Aspirantes(ficha, periodo, anio, nombre, primer_apellido, curp, correo)
  VALUES('T14BASPIRANTE', v_per, v_anio, 'Prueba', 'Reglas', 'RONA080512MDFGVR01', 'prueba14b@gmail.com');

  PKG_FORMULARIO.crear_solicitud(NULL, 'T14BASPIRANTE', v_per, v_anio, v_conv, 1, 1, v_json_f1, v_sol_aspirante);
  BEGIN
    PKG_ADMINISTRADOR.autorizar_deduccion('SA01', v_sol_aspirante, NULL, v_mr, NULL, v_ded);
    ok(FALSE, '14b. aspirante con monto de reinscripcion debe rechazarse');
  EXCEPTION WHEN OTHERS THEN
    ok(SQLCODE = -20876, '14b. aspirante requiere monto de inscripcion (-20876)');
  END;

  ROLLBACK;
  SELECT COUNT(*) INTO v_n FROM Estudiantes WHERE numero_control = 'T9999999';
  ok(v_n = 0, '15. ROLLBACK final deja la base sin datos de prueba');
  DBMS_OUTPUT.PUT_LINE('PRUEBAS REGLAS DE NEGOCIO: TODAS CORRECTAS');
END;
/
EXIT SUCCESS
