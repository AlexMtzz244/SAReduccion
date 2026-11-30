-- Crea cuentas Oracle para los perfiles de estudiante y administrador del seed.
-- Ejecutar como SYSDBA en XEPDB1, despues de 06-seed-desarrollo.sql.
-- Las cuentas existentes conservan contraseña y estado; solo se asegura el rol.
-- Los aspirantes autentican con ficha y CURP y no requieren una cuenta Oracle.

SET ECHO OFF
SET VERIFY OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
WHENEVER OSERROR EXIT FAILURE
WHENEVER SQLERROR EXIT SQL.SQLCODE

PROMPT ===== 07: CUENTAS ORACLE PARA PERFILES DE PRUEBA =====

DECLARE
  c_role_student CONSTANT VARCHAR2(30) := 'ROL_SAR_ESTUDIANTE_SIM';
  c_role_admin CONSTANT VARCHAR2(30) := 'ROL_SAR_ADMIN_SIM';
  v_student_profiles NUMBER;
  v_admin_profiles NUMBER;
  v_created_students NUMBER := 0;
  v_existing_students NUMBER := 0;
  v_created_admins NUMBER := 0;
  v_existing_admins NUMBER := 0;
  v_count NUMBER;
  v_created BOOLEAN;

  PROCEDURE ensure_account(
    p_username IN VARCHAR2,
    p_password IN VARCHAR2,
    p_role IN VARCHAR2,
    p_other_role IN VARCHAR2,
    p_created OUT BOOLEAN
  ) IS
    v_count NUMBER;
  BEGIN
    IF NOT REGEXP_LIKE(p_username, '^[A-Z][A-Z0-9_$#]{0,29}$') THEN
      RAISE_APPLICATION_ERROR(-20701, 'Identificador Oracle de seed no valido.');
    END IF;
    IF NOT REGEXP_LIKE(p_password, '^[A-Za-z0-9_!%+=.-]{8,128}$') THEN
      RAISE_APPLICATION_ERROR(-20702, 'Contrasena de seed no compatible con SQL*Plus.');
    END IF;

    SELECT COUNT(*) INTO v_count
      FROM DBA_ROLES
     WHERE ROLE = p_role;
    IF v_count <> 1 THEN
      RAISE_APPLICATION_ERROR(-20703, 'No existe el rol esperado para el seed.');
    END IF;

    SELECT COUNT(*) INTO v_count
      FROM DBA_SYS_PRIVS
     WHERE GRANTEE = p_role
       AND PRIVILEGE = 'CREATE SESSION';
    IF v_count <> 1 THEN
      RAISE_APPLICATION_ERROR(-20704, 'El rol de seed no permite CREATE SESSION.');
    END IF;

    SELECT COUNT(*) INTO v_count
      FROM DBA_USERS
     WHERE USERNAME = p_username;
    IF v_count = 0 THEN
      EXECUTE IMMEDIATE
        'CREATE USER "' || p_username || '" IDENTIFIED BY "' || p_password || '"';
      p_created := TRUE;
    ELSE
      p_created := FALSE;
      SELECT COUNT(*) INTO v_count
        FROM DBA_ROLE_PRIVS
       WHERE GRANTEE = p_username
         AND GRANTED_ROLE = p_other_role;
      IF v_count > 0 THEN
        RAISE_APPLICATION_ERROR(-20705, 'La cuenta ya tiene el rol de otro perfil.');
      END IF;
    END IF;

    EXECUTE IMMEDIATE 'GRANT ' || p_role || ' TO "' || p_username || '"';
    EXECUTE IMMEDIATE
      'ALTER USER "' || p_username || '" DEFAULT ROLE ' || p_role;
  END ensure_account;

BEGIN
  IF SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'SYS'
     OR SYS_CONTEXT('USERENV', 'CON_NAME') <> 'XEPDB1' THEN
    RAISE_APPLICATION_ERROR(-20706, 'Ejecutar como SYSDBA dentro de XEPDB1.');
  END IF;

  SELECT COUNT(*) INTO v_count
    FROM DBA_USERS
   WHERE USERNAME = '&&ORACLE_APP_USER';
  IF v_count <> 1 THEN
    RAISE_APPLICATION_ERROR(-20707, 'No existe el esquema de aplicacion.');
  END IF;

  SELECT COUNT(*) INTO v_student_profiles
    FROM &&ORACLE_APP_USER..Estudiantes;
  SELECT COUNT(*) INTO v_admin_profiles
    FROM &&ORACLE_APP_USER..Administradores;
  IF v_student_profiles = 0 OR v_admin_profiles = 0 THEN
    RAISE_APPLICATION_ERROR(-20708, 'El seed no contiene estudiantes y administradores.');
  END IF;

  FOR r IN (
    SELECT UPPER(numero_control) AS numero_control
      FROM &&ORACLE_APP_USER..Estudiantes
     ORDER BY numero_control
  ) LOOP
    ensure_account(
      'ALU_' || r.numero_control,
      '&&ORACLE_ALUMNO_PASSWORD',
      c_role_student,
      c_role_admin,
      v_created
    );
    IF v_created THEN
      v_created_students := v_created_students + 1;
    ELSE
      v_existing_students := v_existing_students + 1;
    END IF;
  END LOOP;

  FOR r IN (
    SELECT UPPER(id_administrador) AS id_administrador
      FROM &&ORACLE_APP_USER..Administradores
     ORDER BY id_administrador
  ) LOOP
    ensure_account(
      r.id_administrador,
      '&&ORACLE_ADMIN_PASSWORD',
      c_role_admin,
      c_role_student,
      v_created
    );
    IF v_created THEN
      v_created_admins := v_created_admins + 1;
    ELSE
      v_existing_admins := v_existing_admins + 1;
    END IF;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE(
    'Estudiantes: ' || v_created_students || ' creadas, '
    || v_existing_students || ' existentes.'
  );
  DBMS_OUTPUT.PUT_LINE(
    'Administradores: ' || v_created_admins || ' creadas, '
    || v_existing_admins || ' existentes.'
  );
END;
/

PROMPT Cuentas de prueba y roles verificados.
EXIT SUCCESS
