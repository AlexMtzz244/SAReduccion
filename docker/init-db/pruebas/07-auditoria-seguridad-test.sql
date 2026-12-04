-- ============================================================================
-- Pruebas de PKG_SEGURIDAD (Equipo 1). Ejecutar como SA_REDUCCION:
--   docker exec sareduccion-oracle bash /opt/sareduccion/init-db/aplicar-05-auditoria.sh --probar
-- No deja datos: borra los registros que inserta (correlation_id 'TEST-E1-%').
-- ============================================================================
SET VERIFY OFF
SET SQLBLANKLINES ON
SET SERVEROUTPUT ON
WHENEVER OSERROR EXIT FAILURE
WHENEVER SQLERROR EXIT SQL.SQLCODE
PROMPT ===== PRUEBAS PKG_SEGURIDAD =====
DECLARE
 n NUMBER;
 v_perfil SEG_AUDITORIA_ACCESOS.tipo_perfil%TYPE;
 v_correo VARCHAR2(254);
 PROCEDURE ok(p_condicion BOOLEAN, p_nombre VARCHAR2) IS
 BEGIN
  IF p_condicion IS NULL OR NOT p_condicion THEN
   RAISE_APPLICATION_ERROR(-20859,'Prueba fallida: '||p_nombre);
  END IF;
  DBMS_OUTPUT.PUT_LINE('OK: '||p_nombre);
 END;
BEGIN
 DELETE FROM SEG_AUDITORIA_ACCESOS WHERE correlation_id LIKE 'TEST-E1-%';
 COMMIT;

 -- 1. Transaccion autonoma: el evento sobrevive al ROLLBACK de quien lo invoca.
 PKG_SEGURIDAD.registrar_evento('21281181','estudiante','10.0.0.5','LOGIN_FALLIDO','Prueba','TEST-E1-1');
 ROLLBACK;
 SELECT COUNT(*) INTO n FROM SEG_AUDITORIA_ACCESOS WHERE correlation_id='TEST-E1-1' AND direccion_ip='10.0.0.5';
 ok(n=1,'el registro con IPv4 persiste tras ROLLBACK (transaccion autonoma)');

 -- 2. Normalizacion de perfil.
 SELECT tipo_perfil INTO v_perfil FROM SEG_AUDITORIA_ACCESOS WHERE correlation_id='TEST-E1-1';
 ok(v_perfil='ESTUDIANTE','el perfil se normaliza a mayusculas');
 PKG_SEGURIDAD.registrar_evento(NULL,'otro',NULL,'INTENTO_BLOQUEADO',NULL,'TEST-E1-2');
 SELECT tipo_perfil INTO v_perfil FROM SEG_AUDITORIA_ACCESOS WHERE correlation_id='TEST-E1-2';
 ok(v_perfil='DESCONOCIDO','un perfil no reconocido se guarda como DESCONOCIDO');

 -- 3. Valores largos se truncan en lugar de fallar.
 PKG_SEGURIDAD.registrar_evento(RPAD('X',200,'X'),'ADMINISTRADOR','::ffff:192.0.2.128','LOGOUT',
   RPAD('D',1000,'D'),'TEST-E1-3');
 SELECT COUNT(*) INTO n FROM SEG_AUDITORIA_ACCESOS
  WHERE correlation_id='TEST-E1-3' AND LENGTH(identificador_usuario)=64 AND LENGTH(detalle)=400
    AND direccion_ip='::ffff:192.0.2.128';
 ok(n=1,'identificador y detalle se truncan y se conserva la IPv6');

 FOR r IN (SELECT RPAD('1',100,'1') ip FROM dual
           UNION ALL SELECT '256.0.0.1' FROM dual
           UNION ALL SELECT '2001::db8::1' FROM dual) LOOP
  PKG_SEGURIDAD.registrar_evento('X','ESTUDIANTE',r.ip,'LOGOUT',NULL,'TEST-E1-3-IP');
 END LOOP;
 SELECT COUNT(*) INTO n FROM SEG_AUDITORIA_ACCESOS
  WHERE correlation_id='TEST-E1-3-IP' AND direccion_ip IS NULL;
 ok(n=3,'las IP invalidas se guardan como NULL');

 -- 4. Un evento fuera del catalogo se rechaza.
 BEGIN
  PKG_SEGURIDAD.registrar_evento('X','ESTUDIANTE',NULL,'EVENTO_INVENTADO',NULL,'TEST-E1-4');
  ok(FALSE,'un evento no valido debe rechazarse');
 EXCEPTION WHEN OTHERS THEN
  ok(SQLCODE=-20851,'un evento no valido se rechaza con ORA-20851');
 END;

 -- 5. Correo de aspirante inexistente.
 v_correo := PKG_SEGURIDAD.correo_aspirante('NO-EXISTE',1,2000);
 ok(v_correo IS NULL,'correo_aspirante devuelve NULL si no existe el aspirante');

 -- 6. Depuracion exige retencion minima de 30 dias.
 BEGIN
  PRC_SEG_DEPURAR_AUDITORIA(29);
  ok(FALSE,'una retencion menor a 30 dias debe rechazarse');
 EXCEPTION WHEN OTHERS THEN
  ok(SQLCODE=-20852,'una retencion menor a 30 dias se rechaza con ORA-20852');
 END;

 -- 7. Job programado de depuracion diario existe y esta habilitado.
 SELECT COUNT(*) INTO n FROM USER_SCHEDULER_JOBS
  WHERE JOB_NAME = 'JOB_SEG_DEPURAR_AUDITORIA' AND ENABLED = 'TRUE';
 ok(n=1,'JOB_SEG_DEPURAR_AUDITORIA existe y esta habilitado');

 DELETE FROM SEG_AUDITORIA_ACCESOS WHERE correlation_id LIKE 'TEST-E1-%';
 COMMIT;
 DBMS_OUTPUT.PUT_LINE('PRUEBAS PKG_SEGURIDAD: TODAS CORRECTAS');
END;
/
EXIT SUCCESS
