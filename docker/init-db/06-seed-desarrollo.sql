-- SAReduccion | 06-seed-desarrollo.sql
-- Oracle 21c / XEPDB1 | datos de DEMOSTRACION, NO datos institucionales reales.
-- Ejecutar como SA_REDUCCION sobre esquema NUEVO, una sola vez.
-- Requiere 02-crear-estructura.sql y los paquetes de 05-crear-paquetes-permisos.sql.
-- Solo convocatorias usan IDs 900001 y 900002.
-- Las demas entidades conservan secuencias del script 02.
-- El 02 ya carga Tipo_Solicitudes (1,2), Formularios (1,2), Periodos,
-- Tipo_Preguntas y catalogos de estados: NO se duplican aqui.
-- Identidades obligatorias: estudiante 21281181, aspirante F2026A001
-- CURP MOPA080512MDFRNN01 (periodo 2, 2026); administrador SA01 para autorizar
-- y SA02 para cancelar y aplicar deducciones.
-- Las contrasenas de las cuentas Oracle se configuran fuera del seed.
-- Convocatoria 1: periodo 1/2026 cerrado; convocatoria 2: periodo 2/2026
-- abierta en la fecha de ejecucion (fechas relativas). Sin superposicion.
-- Todas las solicitudes y deducciones se crean y cambian con los paquetes de
-- 05-crear-paquetes-permisos.sql, nunca con DML directo.
-- La deduccion conserva al administrador que la autorizo (SA01); el que cancela
-- o aplica (SA02) queda unicamente en Historial_Deducciones, nunca en la fila.
SET SERVEROUTPUT ON SIZE UNLIMITED
SET SQLBLANKLINES ON
SET DEFINE OFF
WHENEVER OSERROR EXIT 1 ROLLBACK
WHENEVER SQLERROR EXIT 1 ROLLBACK

PROMPT === Validacion minima de ejecucion unica ===
DECLARE
 v_count NUMBER;
BEGIN
 IF SYS_CONTEXT('USERENV','SESSION_USER') <> 'SA_REDUCCION'
    OR SYS_CONTEXT('USERENV','CON_NAME') <> 'XEPDB1' THEN
  RAISE_APPLICATION_ERROR(-20960,'Conectarse como SA_REDUCCION a XEPDB1');
 END IF;
 -- El seed exige un esquema recien inicializado: aborta si ya existen
 -- convocatorias, solicitudes o estudiantes.
 SELECT COUNT(*) INTO v_count FROM Convocatorias;
 IF v_count > 0 THEN RAISE_APPLICATION_ERROR(-20961,'Seed de una sola ejecucion: ya existen convocatorias'); END IF;
 SELECT COUNT(*) INTO v_count FROM Solicitudes;
 IF v_count > 0 THEN RAISE_APPLICATION_ERROR(-20962,'Seed de una sola ejecucion: ya existen solicitudes'); END IF;
 SELECT COUNT(*) INTO v_count FROM Estudiantes;
 IF v_count > 0 THEN RAISE_APPLICATION_ERROR(-20963,'Seed de una sola ejecucion: ya existen estudiantes'); END IF;
END;
/

-- Las convocatorias se insertan con ID explicito; el resto de tablas obtiene
-- sus identificadores de las secuencias creadas en 02. No se ejecuta
-- ALTER SEQUENCE.

PROMPT === Personas de demostracion ===
INSERT INTO Estudiantes(numero_control,nombre,primer_apellido,segundo_apellido,carrera,semestre,correo)
SELECT '21281181','Sofia','López','Hernández','Ingenieria en Sistemas Computacionales',5,'212811810@toluca.tecnm.mx' FROM dual
WHERE NOT EXISTS (SELECT 1 FROM Estudiantes WHERE numero_control = '21281181');
INSERT INTO Estudiantes(numero_control,nombre,primer_apellido,segundo_apellido,carrera,semestre,correo)
SELECT 'C21281182','Juan','Hernandez','Cruz','Ingenieria Industrial',6,'C212811820@toluca.tecnm.mx' FROM dual
WHERE NOT EXISTS (SELECT 1 FROM Estudiantes WHERE numero_control = 'C21281182');
INSERT INTO Estudiantes(numero_control,nombre,primer_apellido,segundo_apellido,carrera,semestre,correo)
SELECT 'B21281183','Valeria','Lopez','Mendoza','Ingenieria en Tecnologias de la Informacion',4,'B212811830@toluca.tecnm.mx' FROM dual
WHERE NOT EXISTS (SELECT 1 FROM Estudiantes WHERE numero_control = 'B21281183');
INSERT INTO Estudiantes(numero_control,nombre,primer_apellido,segundo_apellido,carrera,semestre,correo)
SELECT 'BC21281184','Carlos Eduardo','Ramirez','Torres','Ingenieria Electromecanica',8,'BC212811840@toluca.tecnm.mx' FROM dual
WHERE NOT EXISTS (SELECT 1 FROM Estudiantes WHERE numero_control = 'BC21281184');
INSERT INTO Estudiantes(numero_control,nombre,primer_apellido,segundo_apellido,carrera,semestre,correo)
SELECT '21281185','Fernanda','Castillo','Vega','Ingenieria Quimica',3,'212811850@toluca.tecnm.mx' FROM dual
WHERE NOT EXISTS (SELECT 1 FROM Estudiantes WHERE numero_control = '21281185');
INSERT INTO Estudiantes(numero_control,nombre,primer_apellido,segundo_apellido,carrera,semestre,correo)
SELECT '21281186','Miguel Angel','Navarro','Ruiz','Ingenieria Quimica',7,'212811860@toluca.tecnm.mx' FROM dual
WHERE NOT EXISTS (SELECT 1 FROM Estudiantes WHERE numero_control = '21281186');
INSERT INTO Estudiantes(numero_control,nombre,primer_apellido,segundo_apellido,carrera,semestre,correo)
SELECT '21281187','Daniela','Ortega','Flores','Ingenieria en Logistica',2,'212811870@toluca.tecnm.mx' FROM dual
WHERE NOT EXISTS (SELECT 1 FROM Estudiantes WHERE numero_control = '21281187');
INSERT INTO Estudiantes(numero_control,nombre,primer_apellido,segundo_apellido,carrera,semestre,correo)
SELECT '21281188','Jorge Luis','Sanchez','Reyes','Ingenieria en Gestion Empresarial',9,'212811880@toluca.tecnm.mx' FROM dual
WHERE NOT EXISTS (SELECT 1 FROM Estudiantes WHERE numero_control = '21281188');
INSERT INTO Estudiantes(numero_control,nombre,primer_apellido,segundo_apellido,carrera,semestre,correo)
SELECT '21281189','Mariana Isabel','Cervantes','Silva','Ingenieria Ambiental',5,'212811890@toluca.tecnm.mx' FROM dual
WHERE NOT EXISTS (SELECT 1 FROM Estudiantes WHERE numero_control = '21281189');
INSERT INTO Administradores(id_administrador,nombre,primer_apellido,segundo_apellido)
SELECT 'SA01','Juan','Ramirez','Ortega' FROM dual
WHERE NOT EXISTS (SELECT 1 FROM Administradores WHERE id_administrador = 'SA01');
INSERT INTO Administradores(id_administrador,nombre,primer_apellido,segundo_apellido)
SELECT 'SA02','Mario Alberto','Salgado','Perez' FROM dual
WHERE NOT EXISTS (SELECT 1 FROM Administradores WHERE id_administrador = 'SA02');

-- La MISMA ficha+CURP aparece en dos periodos del mismo anio (permitido).
-- El login aspirante debe elegir el registro 2/2026 por convocatoria abierta.

INSERT INTO Aspirantes(ficha,periodo,anio,nombre,primer_apellido,segundo_apellido,semestre,curp,correo)
SELECT 'F2026A001',2,2026,'Fernando','Morales','Pineda',1,'MOPA080512MDFRNN01','fernando.morales.demo@gmail.com' FROM dual
WHERE NOT EXISTS (SELECT 1 FROM Aspirantes WHERE ficha = 'F2026A001' AND periodo = 2 AND anio = 2026);
INSERT INTO Aspirantes(ficha,periodo,anio,nombre,primer_apellido,segundo_apellido,semestre,curp,correo)
SELECT 'F2026A001',1,2026,'Fernando','Morales','Pineda',1,'MOPA080512MDFRNN01','fernando.morales.demo@gmail.com' FROM dual
WHERE NOT EXISTS (SELECT 1 FROM Aspirantes WHERE ficha = 'F2026A001' AND periodo = 1 AND anio = 2026);
INSERT INTO Aspirantes(ficha,periodo,anio,nombre,primer_apellido,segundo_apellido,semestre,curp,correo)
SELECT 'F2026A002',2,2026,'Emilio','Rojas','Lozano',1,'ROLE080921HDFJZM02','emilio.rojas.demo@hotmail.com' FROM dual
WHERE NOT EXISTS (SELECT 1 FROM Aspirantes WHERE ficha = 'F2026A002' AND periodo = 2 AND anio = 2026);
INSERT INTO Aspirantes(ficha,periodo,anio,nombre,primer_apellido,segundo_apellido,semestre,curp,correo)
SELECT 'F2026A003',2,2026,'Paola','Vargas','Soto',1,'VASP080305MDFRTT03','paola.vargas.demo@outlook.com' FROM dual
WHERE NOT EXISTS (SELECT 1 FROM Aspirantes WHERE ficha = 'F2026A003' AND periodo = 2 AND anio = 2026);
INSERT INTO Aspirantes(ficha,periodo,anio,nombre,primer_apellido,segundo_apellido,semestre,curp,correo)
SELECT 'F2026B004',2,2026,'Diego','Fuentes','Lara',1,'FULD080617HDFRRG04','diego.fuentes.demo@live.com' FROM dual
WHERE NOT EXISTS (SELECT 1 FROM Aspirantes WHERE ficha = 'F2026B004' AND periodo = 2 AND anio = 2026);
INSERT INTO Aspirantes(ficha,periodo,anio,nombre,primer_apellido,segundo_apellido,semestre,curp,correo)
SELECT 'F2026B005',2,2026,'Lucia','Mendoza','Gil',1,'MEGL080827MDFNLC05','lucia.mendoza.demo@yahoo.com.mx' FROM dual
WHERE NOT EXISTS (SELECT 1 FROM Aspirantes WHERE ficha = 'F2026B005' AND periodo = 2 AND anio = 2026);
INSERT INTO Aspirantes(ficha,periodo,anio,nombre,primer_apellido,segundo_apellido,semestre,curp,correo)
SELECT 'F2026B006',2,2026,'Mateo','Serrano','Reyes',1,'SERM080106HDFRYY06','mateo.serrano.demo@yahoo.com' FROM dual
WHERE NOT EXISTS (SELECT 1 FROM Aspirantes WHERE ficha = 'F2026B006' AND periodo = 2 AND anio = 2026);
INSERT INTO Aspirantes(ficha,periodo,anio,nombre,primer_apellido,segundo_apellido,semestre,curp,correo)
SELECT 'F2026B007',2,2026,'Renata','Aguilar','Vega',1,'AUVR080214MDFGGT07','renata.aguilar.demo@icloud.com' FROM dual
WHERE NOT EXISTS (SELECT 1 FROM Aspirantes WHERE ficha = 'F2026B007' AND periodo = 2 AND anio = 2026);
INSERT INTO Aspirantes(ficha,periodo,anio,nombre,primer_apellido,segundo_apellido,semestre,curp,correo)
SELECT 'F2026B008',2,2026,'Hector','Campos','Nava',1,'CANH080725HDFMVT08','hector.campos.demo@gmail.com' FROM dual
WHERE NOT EXISTS (SELECT 1 FROM Aspirantes WHERE ficha = 'F2026B008' AND periodo = 2 AND anio = 2026);

PROMPT === Convocatorias, cuotas y deducciones oficiales ===
-- Periodo 1/2026 cerrado hace 10 dias (sin solicitudes historicas fabricadas).
INSERT INTO Convocatorias(id_convocatoria,fecha_inicio_solicitudes,fecha_fin_solicitudes,
 fecha_limite_autorizacion,fecha_limite_aplicacion,id_periodo,anio)
VALUES(900001,TRUNC(SYSDATE)-120,TRUNC(SYSDATE)-90,
 TRUNC(SYSDATE)-60,TRUNC(SYSDATE)-10,1,2026);
-- Periodo 2/2026 abierto hoy; periodo y anio son academicos, no SYSDATE.
INSERT INTO Convocatorias(id_convocatoria,fecha_inicio_solicitudes,fecha_fin_solicitudes,
 fecha_limite_autorizacion,fecha_limite_aplicacion,id_periodo,anio)
VALUES(900002,TRUNC(SYSDATE)-7,TRUNC(SYSDATE)+14,
 TRUNC(SYSDATE)+30,TRUNC(SYSDATE)+45,2,2026);
-- Las referencias a convocatorias se resuelven por periodo/anio; no dependen de las secuencias.
-- Los montos SOLO se configuran para la convocatoria abierta; la cerrada es inmutable.
INSERT INTO Convocatorias_TipoSolicitudes(id_convocatoria,id_tipo_solicitud,monto_deduccion)
SELECT id_convocatoria,1,500 FROM Convocatorias WHERE id_periodo=2 AND anio=2026;
INSERT INTO Convocatorias_TipoSolicitudes(id_convocatoria,id_tipo_solicitud,monto_deduccion)
SELECT id_convocatoria,2,650 FROM Convocatorias WHERE id_periodo=2 AND anio=2026;
INSERT INTO Monto_Inscripciones(id_monto_inscripcion,monto_pago)
VALUES(seq_monto_inscripciones.NEXTVAL,1750);
INSERT INTO Monto_Inscripciones(id_monto_inscripcion,monto_pago)
VALUES(seq_monto_inscripciones.NEXTVAL,1900);
INSERT INTO Monto_Reinscripciones(id_monto_reinscripcion,monto_pago)
VALUES(seq_monto_reinscripciones.NEXTVAL,1450);
INSERT INTO Monto_Reinscripciones(id_monto_reinscripcion,monto_pago)
VALUES(seq_monto_reinscripciones.NEXTVAL,1600);

PROMPT === Preguntas y opciones con IDs generados por secuencia ===
-- Doce preguntas por formulario. Las cuatro primeras conservan el orden
-- original (clave, nombre, parentesco y observaciones); despues se agregan
-- adscripcion, elegibilidad, documentacion del parentesco y declaraciones.
DECLARE
 p1 NUMBER;p2 NUMBER;p3 NUMBER;p4 NUMBER;
 p5 NUMBER;p6 NUMBER;p7 NUMBER;p8 NUMBER;
 p9 NUMBER;p10 NUMBER;p11 NUMBER;p12 NUMBER;p13 NUMBER;p14 NUMBER;p15 NUMBER;p16 NUMBER;
 p17 NUMBER;p18 NUMBER;p19 NUMBER;p20 NUMBER;p21 NUMBER;p22 NUMBER;p23 NUMBER;p24 NUMBER;
 o1 NUMBER;o2 NUMBER;o3 NUMBER;o4 NUMBER;o5 NUMBER;o6 NUMBER;
BEGIN
 INSERT INTO Preguntas(id_pregunta,texto_pregunta,obligatoria,tipo_pregunta)
 VALUES(seq_preguntas.NEXTVAL,'Clave del trabajador','S',1) RETURNING id_pregunta INTO p1;
 INSERT INTO Preguntas(id_pregunta,texto_pregunta,obligatoria,tipo_pregunta)
 VALUES(seq_preguntas.NEXTVAL,'Nombre completo del trabajador','S',1) RETURNING id_pregunta INTO p2;
 INSERT INTO Preguntas(id_pregunta,texto_pregunta,obligatoria,tipo_pregunta)
 VALUES(seq_preguntas.NEXTVAL,'Parentesco con el trabajador','S',3) RETURNING id_pregunta INTO p3;
 INSERT INTO Preguntas(id_pregunta,texto_pregunta,obligatoria,tipo_pregunta)
 VALUES(seq_preguntas.NEXTVAL,'Observaciones adicionales (opcional)','N',1) RETURNING id_pregunta INTO p4;
 INSERT INTO Preguntas(id_pregunta,texto_pregunta,obligatoria,tipo_pregunta)
 VALUES(seq_preguntas.NEXTVAL,'Clave del trabajador homologado','S',1) RETURNING id_pregunta INTO p5;
 INSERT INTO Preguntas(id_pregunta,texto_pregunta,obligatoria,tipo_pregunta)
 VALUES(seq_preguntas.NEXTVAL,'Nombre completo del trabajador homologado','S',1) RETURNING id_pregunta INTO p6;
 INSERT INTO Preguntas(id_pregunta,texto_pregunta,obligatoria,tipo_pregunta)
 VALUES(seq_preguntas.NEXTVAL,'Parentesco con el trabajador homologado','S',3) RETURNING id_pregunta INTO p7;
 INSERT INTO Preguntas(id_pregunta,texto_pregunta,obligatoria,tipo_pregunta)
 VALUES(seq_preguntas.NEXTVAL,'Cuenta con comprobante de homologacion','S',2) RETURNING id_pregunta INTO p8;
 INSERT INTO Preguntas(id_pregunta,texto_pregunta,obligatoria,tipo_pregunta)
 VALUES(seq_preguntas.NEXTVAL,'Área o departamento donde labora el trabajador','S',1) RETURNING id_pregunta INTO p9;
 INSERT INTO Preguntas(id_pregunta,texto_pregunta,obligatoria,tipo_pregunta)
 VALUES(seq_preguntas.NEXTVAL,'¿El trabajador se encuentra activo?','S',2) RETURNING id_pregunta INTO p10;
 INSERT INTO Preguntas(id_pregunta,texto_pregunta,obligatoria,tipo_pregunta)
 VALUES(seq_preguntas.NEXTVAL,'Antigüedad del trabajador en la institución','S',2) RETURNING id_pregunta INTO p11;
 INSERT INTO Preguntas(id_pregunta,texto_pregunta,obligatoria,tipo_pregunta)
 VALUES(seq_preguntas.NEXTVAL,'¿Cuenta con documento que acredite el parentesco?','S',2) RETURNING id_pregunta INTO p12;
 INSERT INTO Preguntas(id_pregunta,texto_pregunta,obligatoria,tipo_pregunta)
 VALUES(seq_preguntas.NEXTVAL,'Documento que acredita el parentesco','S',3) RETURNING id_pregunta INTO p13;
 INSERT INTO Preguntas(id_pregunta,texto_pregunta,obligatoria,tipo_pregunta)
 VALUES(seq_preguntas.NEXTVAL,'Los datos del trabajador coinciden con el documento de parentesco','S',2) RETURNING id_pregunta INTO p14;
 INSERT INTO Preguntas(id_pregunta,texto_pregunta,obligatoria,tipo_pregunta)
 VALUES(seq_preguntas.NEXTVAL,'¿Confirma que la información proporcionada es verdadera?','S',2) RETURNING id_pregunta INTO p15;
 INSERT INTO Preguntas(id_pregunta,texto_pregunta,obligatoria,tipo_pregunta)
 VALUES(seq_preguntas.NEXTVAL,'Situación particular que deba conocer la institución (opcional)','N',1) RETURNING id_pregunta INTO p16;
 INSERT INTO Preguntas(id_pregunta,texto_pregunta,obligatoria,tipo_pregunta)
 VALUES(seq_preguntas.NEXTVAL,'Institución o dependencia que emitió la homologación','S',1) RETURNING id_pregunta INTO p17;
 INSERT INTO Preguntas(id_pregunta,texto_pregunta,obligatoria,tipo_pregunta)
 VALUES(seq_preguntas.NEXTVAL,'¿El documento de homologación se encuentra vigente?','S',2) RETURNING id_pregunta INTO p18;
 INSERT INTO Preguntas(id_pregunta,texto_pregunta,obligatoria,tipo_pregunta)
 VALUES(seq_preguntas.NEXTVAL,'Antigüedad del trabajador homologado en la institución','S',2) RETURNING id_pregunta INTO p19;
 INSERT INTO Preguntas(id_pregunta,texto_pregunta,obligatoria,tipo_pregunta)
 VALUES(seq_preguntas.NEXTVAL,'¿El trabajador homologado se encuentra activo?','S',2) RETURNING id_pregunta INTO p20;
 INSERT INTO Preguntas(id_pregunta,texto_pregunta,obligatoria,tipo_pregunta)
 VALUES(seq_preguntas.NEXTVAL,'Documento que acredita el parentesco con el trabajador homologado','S',3) RETURNING id_pregunta INTO p21;
 INSERT INTO Preguntas(id_pregunta,texto_pregunta,obligatoria,tipo_pregunta)
 VALUES(seq_preguntas.NEXTVAL,'Los datos del trabajador homologado coinciden con el documento de parentesco','S',2) RETURNING id_pregunta INTO p22;
 INSERT INTO Preguntas(id_pregunta,texto_pregunta,obligatoria,tipo_pregunta)
 VALUES(seq_preguntas.NEXTVAL,'¿Confirma que la información del trabajador homologado es verdadera?','S',2) RETURNING id_pregunta INTO p23;
 INSERT INTO Preguntas(id_pregunta,texto_pregunta,obligatoria,tipo_pregunta)
 VALUES(seq_preguntas.NEXTVAL,'Observaciones del trámite de homologación (opcional)','N',1) RETURNING id_pregunta INTO p24;
 INSERT INTO Formulario_Preguntas(id_formulario,id_pregunta,orden) VALUES(1,p1,1);
 INSERT INTO Formulario_Preguntas(id_formulario,id_pregunta,orden) VALUES(1,p2,2);
 INSERT INTO Formulario_Preguntas(id_formulario,id_pregunta,orden) VALUES(1,p3,3);
 INSERT INTO Formulario_Preguntas(id_formulario,id_pregunta,orden) VALUES(1,p4,4);
 INSERT INTO Formulario_Preguntas(id_formulario,id_pregunta,orden) VALUES(1,p9,5);
 INSERT INTO Formulario_Preguntas(id_formulario,id_pregunta,orden) VALUES(1,p10,6);
 INSERT INTO Formulario_Preguntas(id_formulario,id_pregunta,orden) VALUES(1,p11,7);
 INSERT INTO Formulario_Preguntas(id_formulario,id_pregunta,orden) VALUES(1,p12,8);
 INSERT INTO Formulario_Preguntas(id_formulario,id_pregunta,orden) VALUES(1,p13,9);
 INSERT INTO Formulario_Preguntas(id_formulario,id_pregunta,orden) VALUES(1,p14,10);
 INSERT INTO Formulario_Preguntas(id_formulario,id_pregunta,orden) VALUES(1,p15,11);
 INSERT INTO Formulario_Preguntas(id_formulario,id_pregunta,orden) VALUES(1,p16,12);
 INSERT INTO Formulario_Preguntas(id_formulario,id_pregunta,orden) VALUES(2,p5,1);
 INSERT INTO Formulario_Preguntas(id_formulario,id_pregunta,orden) VALUES(2,p6,2);
 INSERT INTO Formulario_Preguntas(id_formulario,id_pregunta,orden) VALUES(2,p7,3);
 INSERT INTO Formulario_Preguntas(id_formulario,id_pregunta,orden) VALUES(2,p8,4);
 INSERT INTO Formulario_Preguntas(id_formulario,id_pregunta,orden) VALUES(2,p17,5);
 INSERT INTO Formulario_Preguntas(id_formulario,id_pregunta,orden) VALUES(2,p18,6);
 INSERT INTO Formulario_Preguntas(id_formulario,id_pregunta,orden) VALUES(2,p19,7);
 INSERT INTO Formulario_Preguntas(id_formulario,id_pregunta,orden) VALUES(2,p20,8);
 INSERT INTO Formulario_Preguntas(id_formulario,id_pregunta,orden) VALUES(2,p21,9);
 INSERT INTO Formulario_Preguntas(id_formulario,id_pregunta,orden) VALUES(2,p22,10);
 INSERT INTO Formulario_Preguntas(id_formulario,id_pregunta,orden) VALUES(2,p23,11);
 INSERT INTO Formulario_Preguntas(id_formulario,id_pregunta,orden) VALUES(2,p24,12);
 INSERT INTO Opciones(id_opcion,texto_opcion,orden,id_pregunta,requiere_especificacion)
 VALUES(seq_opciones.NEXTVAL,'Hijo o hija',1,p3,0) RETURNING id_opcion INTO o1;
 INSERT INTO Opciones(id_opcion,texto_opcion,orden,id_pregunta,requiere_especificacion)
 VALUES(seq_opciones.NEXTVAL,'Otro (especifique)',2,p3,1) RETURNING id_opcion INTO o2;
 INSERT INTO Opciones(id_opcion,texto_opcion,orden,id_pregunta,requiere_especificacion)
 VALUES(seq_opciones.NEXTVAL,'Hijo o hija',1,p7,0) RETURNING id_opcion INTO o3;
 INSERT INTO Opciones(id_opcion,texto_opcion,orden,id_pregunta,requiere_especificacion)
 VALUES(seq_opciones.NEXTVAL,'Otro (especifique)',2,p7,1) RETURNING id_opcion INTO o4;
 INSERT INTO Opciones(id_opcion,texto_opcion,orden,id_pregunta,requiere_especificacion)
 VALUES(seq_opciones.NEXTVAL,'Si',1,p8,0) RETURNING id_opcion INTO o5;
 INSERT INTO Opciones(id_opcion,texto_opcion,orden,id_pregunta,requiere_especificacion)
 VALUES(seq_opciones.NEXTVAL,'No',2,p8,0) RETURNING id_opcion INTO o6;
 INSERT ALL
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('Sí',1,p10,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('No',2,p10,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('No conozco el dato',3,p10,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('Menos de 6 meses',1,p11,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('De 6 meses a 1 año',2,p11,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('De 1 a 5 años',3,p11,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('De 5 a 10 años',4,p11,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('Más de 10 años',5,p11,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('No conozco el dato',6,p11,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('Sí',1,p12,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('No',2,p12,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('Se encuentra en trámite',3,p12,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('Acta de nacimiento',1,p13,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('Acta de matrimonio',2,p13,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('Otro (especifique)',3,p13,1)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('No cuenta con documento',4,p13,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('Sí',1,p14,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('No',2,p14,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('No aplica',3,p14,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('No lo sé',4,p14,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('Sí',1,p15,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('No',2,p15,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('Sí',1,p18,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('No',2,p18,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('Se encuentra en trámite',3,p18,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('Menos de 6 meses',1,p19,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('De 6 meses a 1 año',2,p19,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('De 1 a 5 años',3,p19,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('De 5 a 10 años',4,p19,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('Más de 10 años',5,p19,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('No conozco el dato',6,p19,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('Sí',1,p20,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('No',2,p20,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('No conozco el dato',3,p20,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('Acta de nacimiento',1,p21,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('Acta de matrimonio',2,p21,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('Otro (especifique)',3,p21,1)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('Sí',1,p22,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('No',2,p22,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('No aplica',3,p22,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('No lo sé',4,p22,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('Sí',1,p23,0)
  INTO Opciones(texto_opcion,orden,id_pregunta,requiere_especificacion) VALUES('No',2,p23,0)
 SELECT * FROM dual;
END;
/

PROMPT === Solicitudes creadas y cambiadas mediante paquetes PL/SQL ===
DECLARE
 v_conv NUMBER; v_mi NUMBER;v_mr NUMBER;
 v_p1 NUMBER;v_p2 NUMBER;v_p3 NUMBER;v_p5 NUMBER;v_p6 NUMBER;v_p7 NUMBER;v_p8 NUMBER;
 v_p9 NUMBER;v_p10 NUMBER;v_p11 NUMBER;v_p12 NUMBER;v_p13 NUMBER;v_p14 NUMBER;v_p15 NUMBER;
 v_p17 NUMBER;v_p18 NUMBER;v_p19 NUMBER;v_p20 NUMBER;v_p21 NUMBER;v_p22 NUMBER;v_p23 NUMBER;
 v_o1 NUMBER;v_o2 NUMBER;v_o3 NUMBER;v_o4 NUMBER;v_o5 NUMBER;v_o6 NUMBER;
 v_oact NUMBER;v_oant NUMBER;v_odoc NUMBER;v_otip NUMBER;v_odat NUMBER;v_odec NUMBER;
 v_ohvig NUMBER;v_ohant NUMBER;v_ohact NUMBER;v_ohtip NUMBER;v_ohdat NUMBER;v_ohdec NUMBER;
 j1 CLOB;j1_otro CLOB;j2 CLOB;j2_otro CLOB;
 v_ficha VARCHAR2(18);v_periodo NUMBER;v_anio NUMBER;
 FUNCTION resp_abierta(p_p NUMBER,p_texto VARCHAR2) RETURN VARCHAR2 IS
 BEGIN RETURN '{"id_pregunta":'||p_p||',"texto_respuesta":"'||p_texto||'"}'; END;
 FUNCTION resp_opcion(p_p NUMBER,p_o NUMBER,p_espec VARCHAR2 DEFAULT NULL) RETURN VARCHAR2 IS
 BEGIN
  RETURN '{"id_pregunta":'||p_p||',"id_opcion":'||p_o||
   CASE WHEN p_espec IS NOT NULL THEN ',"texto_respuesta":"'||p_espec||'"' ELSE '' END||'}';
 END;
 PROCEDURE crear_estudiante(p_control VARCHAR2,p_tipo NUMBER,p_json CLOB,p_accion VARCHAR2) IS
  v_s NUMBER;v_d NUMBER;v_nuevo_tipo NUMBER;
 BEGIN
  PKG_ESTUDIANTE.crear_solicitud(p_control,v_conv,p_tipo,p_tipo,p_json,v_s);
  IF p_accion='RETIRADO' THEN
   PKG_ESTUDIANTE.retirar_solicitud(p_control,v_s);
  ELSIF p_accion='RECHAZADO' THEN
   PKG_ADMINISTRADOR.rechazar_solicitud('SA01',v_s,'Documentacion incompleta (desarrollo)');
  ELSIF p_accion IN ('AUTORIZADO','CANCELADO','APLICADO','REAUTORIZADO','REENVIADO') THEN
   PKG_ADMINISTRADOR.autorizar_deduccion('SA01',v_s,NULL,v_mr,'Autorizacion de desarrollo',v_d);
   IF p_accion IN ('CANCELADO','REAUTORIZADO','REENVIADO') THEN
    PKG_ADMINISTRADOR.cancelar_deduccion('SA02',v_d,'Cancelacion de desarrollo');
    IF p_accion='REAUTORIZADO' THEN
     PKG_ADMINISTRADOR.autorizar_deduccion('SA01',v_s,NULL,v_mr,'Reautorizacion directa',v_d);
    ELSIF p_accion='REENVIADO' THEN
     v_nuevo_tipo:=CASE WHEN p_tipo=1 THEN 2 ELSE 1 END;
     PKG_ESTUDIANTE.reenviar_solicitud(p_control,v_s,v_nuevo_tipo,v_nuevo_tipo,
      CASE WHEN v_nuevo_tipo=1 THEN j1 ELSE j2 END);
    END IF;
   ELSIF p_accion='APLICADO' THEN
    PKG_ADMINISTRADOR.aplicar_deduccion('SA02',v_d);
   END IF;
  END IF;
  DBMS_OUTPUT.PUT_LINE('ESTUDIANTE '||p_control||' | escenario='||p_accion||' | solicitud='||v_s);
 END;
 PROCEDURE crear_aspirante(p_ficha VARCHAR2,p_tipo NUMBER,p_json CLOB,p_accion VARCHAR2) IS
  v_s NUMBER;v_d NUMBER;
 BEGIN
  PKG_ASPIRANTE.crear_solicitud(p_ficha,2,2026,v_conv,p_tipo,p_tipo,p_json,v_s);
  IF p_accion='RETIRADO' THEN
   PKG_ASPIRANTE.retirar_solicitud(p_ficha,2,2026,v_s);
  ELSIF p_accion='RECHAZADO' THEN
   PKG_ADMINISTRADOR.rechazar_solicitud('SA01',v_s,'Documentacion incompleta (desarrollo)');
  ELSIF p_accion IN ('AUTORIZADO','CANCELADO','APLICADO') THEN
   PKG_ADMINISTRADOR.autorizar_deduccion('SA01',v_s,v_mi,NULL,'Autorizacion de desarrollo',v_d);
   IF p_accion='CANCELADO' THEN
    PKG_ADMINISTRADOR.cancelar_deduccion('SA02',v_d,'Cancelacion de desarrollo');
   ELSIF p_accion='APLICADO' THEN
    PKG_ADMINISTRADOR.aplicar_deduccion('SA02',v_d);
   END IF;
  END IF;
  DBMS_OUTPUT.PUT_LINE('ASPIRANTE '||p_ficha||' | escenario='||p_accion||' | solicitud='||v_s);
 END;
BEGIN
 SELECT id_convocatoria INTO v_conv FROM Convocatorias WHERE id_periodo=2 AND anio=2026;
 SELECT MIN(id_monto_inscripcion) INTO v_mi FROM Monto_Inscripciones;
 SELECT MIN(id_monto_reinscripcion) INTO v_mr FROM Monto_Reinscripciones;
 SELECT id_pregunta INTO v_p1 FROM Preguntas WHERE texto_pregunta='Clave del trabajador';
 SELECT id_pregunta INTO v_p2 FROM Preguntas WHERE texto_pregunta='Nombre completo del trabajador';
 SELECT id_pregunta INTO v_p3 FROM Preguntas WHERE texto_pregunta='Parentesco con el trabajador';
 SELECT id_pregunta INTO v_p5 FROM Preguntas WHERE texto_pregunta='Clave del trabajador homologado';
 SELECT id_pregunta INTO v_p6 FROM Preguntas WHERE texto_pregunta='Nombre completo del trabajador homologado';
 SELECT id_pregunta INTO v_p7 FROM Preguntas WHERE texto_pregunta='Parentesco con el trabajador homologado';
 SELECT id_pregunta INTO v_p8 FROM Preguntas WHERE texto_pregunta='Cuenta con comprobante de homologacion';
 SELECT id_opcion INTO v_o1 FROM Opciones WHERE id_pregunta=v_p3 AND orden=1;
 SELECT id_opcion INTO v_o2 FROM Opciones WHERE id_pregunta=v_p3 AND orden=2;
 SELECT id_opcion INTO v_o3 FROM Opciones WHERE id_pregunta=v_p7 AND orden=1;
 SELECT id_opcion INTO v_o4 FROM Opciones WHERE id_pregunta=v_p7 AND orden=2;
 SELECT id_opcion INTO v_o5 FROM Opciones WHERE id_pregunta=v_p8 AND orden=1;
 SELECT id_opcion INTO v_o6 FROM Opciones WHERE id_pregunta=v_p8 AND orden=2;
 SELECT id_pregunta INTO v_p9 FROM Preguntas WHERE texto_pregunta='Área o departamento donde labora el trabajador';
 SELECT id_pregunta INTO v_p10 FROM Preguntas WHERE texto_pregunta='¿El trabajador se encuentra activo?';
 SELECT id_pregunta INTO v_p11 FROM Preguntas WHERE texto_pregunta='Antigüedad del trabajador en la institución';
 SELECT id_pregunta INTO v_p12 FROM Preguntas WHERE texto_pregunta='¿Cuenta con documento que acredite el parentesco?';
 SELECT id_pregunta INTO v_p13 FROM Preguntas WHERE texto_pregunta='Documento que acredita el parentesco';
 SELECT id_pregunta INTO v_p14 FROM Preguntas WHERE texto_pregunta='Los datos del trabajador coinciden con el documento de parentesco';
 SELECT id_pregunta INTO v_p15 FROM Preguntas WHERE texto_pregunta='¿Confirma que la información proporcionada es verdadera?';
 SELECT id_pregunta INTO v_p17 FROM Preguntas WHERE texto_pregunta='Institución o dependencia que emitió la homologación';
 SELECT id_pregunta INTO v_p18 FROM Preguntas WHERE texto_pregunta='¿El documento de homologación se encuentra vigente?';
 SELECT id_pregunta INTO v_p19 FROM Preguntas WHERE texto_pregunta='Antigüedad del trabajador homologado en la institución';
 SELECT id_pregunta INTO v_p20 FROM Preguntas WHERE texto_pregunta='¿El trabajador homologado se encuentra activo?';
 SELECT id_pregunta INTO v_p21 FROM Preguntas WHERE texto_pregunta='Documento que acredita el parentesco con el trabajador homologado';
 SELECT id_pregunta INTO v_p22 FROM Preguntas WHERE texto_pregunta='Los datos del trabajador homologado coinciden con el documento de parentesco';
 SELECT id_pregunta INTO v_p23 FROM Preguntas WHERE texto_pregunta='¿Confirma que la información del trabajador homologado es verdadera?';
 SELECT id_opcion INTO v_oact FROM Opciones WHERE id_pregunta=v_p10 AND orden=1;
 SELECT id_opcion INTO v_oant FROM Opciones WHERE id_pregunta=v_p11 AND orden=3;
 SELECT id_opcion INTO v_odoc FROM Opciones WHERE id_pregunta=v_p12 AND orden=1;
 SELECT id_opcion INTO v_otip FROM Opciones WHERE id_pregunta=v_p13 AND orden=1;
 SELECT id_opcion INTO v_odat FROM Opciones WHERE id_pregunta=v_p14 AND orden=1;
 SELECT id_opcion INTO v_odec FROM Opciones WHERE id_pregunta=v_p15 AND orden=1;
 SELECT id_opcion INTO v_ohvig FROM Opciones WHERE id_pregunta=v_p18 AND orden=1;
 SELECT id_opcion INTO v_ohant FROM Opciones WHERE id_pregunta=v_p19 AND orden=3;
 SELECT id_opcion INTO v_ohact FROM Opciones WHERE id_pregunta=v_p20 AND orden=1;
 SELECT id_opcion INTO v_ohtip FROM Opciones WHERE id_pregunta=v_p21 AND orden=1;
 SELECT id_opcion INTO v_ohdat FROM Opciones WHERE id_pregunta=v_p22 AND orden=1;
 SELECT id_opcion INTO v_ohdec FROM Opciones WHERE id_pregunta=v_p23 AND orden=1;
 -- Cada formulario se responde en el orden en que lo presenta el sistema.
 -- Se contestan todas las preguntas obligatorias; las opcionales (orden 4 y
 -- la ultima de cada formulario) no se envian.
 j1:='['||resp_abierta(v_p1,'CLAVE-001')||','||resp_abierta(v_p2,'Trabajador de ejemplo')||
  ','||resp_opcion(v_p3,v_o1)||','||resp_abierta(v_p9,'Departamento de Servicios Escolares')||
  ','||resp_opcion(v_p10,v_oact)||','||resp_opcion(v_p11,v_oant)||
  ','||resp_opcion(v_p12,v_odoc)||','||resp_opcion(v_p13,v_otip)||
  ','||resp_opcion(v_p14,v_odat)||','||resp_opcion(v_p15,v_odec)||']';
 j1_otro:='['||resp_abierta(v_p1,'CLAVE-001')||','||resp_abierta(v_p2,'Trabajador de ejemplo')||
  ','||resp_opcion(v_p3,v_o2,'Tutor legal')||','||resp_abierta(v_p9,'Departamento de Servicios Escolares')||
  ','||resp_opcion(v_p10,v_oact)||','||resp_opcion(v_p11,v_oant)||
  ','||resp_opcion(v_p12,v_odoc)||','||resp_opcion(v_p13,v_otip)||
  ','||resp_opcion(v_p14,v_odat)||','||resp_opcion(v_p15,v_odec)||']';
 j2:='['||resp_abierta(v_p5,'CLAVE-H001')||','||resp_abierta(v_p6,'Trabajador homologado de ejemplo')||
  ','||resp_opcion(v_p7,v_o3)||','||resp_opcion(v_p8,v_o5)||
  ','||resp_abierta(v_p17,'Direccion de Educacion Media Superior')||
  ','||resp_opcion(v_p18,v_ohvig)||','||resp_opcion(v_p19,v_ohant)||
  ','||resp_opcion(v_p20,v_ohact)||','||resp_opcion(v_p21,v_ohtip)||
  ','||resp_opcion(v_p22,v_ohdat)||','||resp_opcion(v_p23,v_ohdec)||']';
 j2_otro:='['||resp_abierta(v_p5,'CLAVE-H001')||','||resp_abierta(v_p6,'Trabajador homologado de ejemplo')||
  ','||resp_opcion(v_p7,v_o4,'Tutor legal')||','||resp_opcion(v_p8,v_o5)||
  ','||resp_abierta(v_p17,'Direccion de Educacion Media Superior')||
  ','||resp_opcion(v_p18,v_ohvig)||','||resp_opcion(v_p19,v_ohant)||
  ','||resp_opcion(v_p20,v_ohact)||','||resp_opcion(v_p21,v_ohtip)||
  ','||resp_opcion(v_p22,v_ohdat)||','||resp_opcion(v_p23,v_ohdec)||']';

 -- Debe identificar 2/2026, aunque la misma ficha+CURP exista en 1/2026.
 PKG_ASPIRANTE.validar_aspirante('F2026A001','MOPA080512MDFRNN01',v_ficha,v_periodo,v_anio);
 IF v_ficha<>'F2026A001' OR v_periodo<>2 OR v_anio<>2026 THEN
  RAISE_APPLICATION_ERROR(-20910,'Identidad de aspirante resuelta en periodo incorrecto');
 END IF;
 DBMS_OUTPUT.PUT_LINE('ASPIRANTE LOGIN | ficha='||v_ficha||' periodo='||v_periodo||' anio='||v_anio);

 -- Nueve estudiantes; cada uno llega a su estado final recorriendo las
 -- transiciones permitidas por el esquema.
 crear_estudiante('21281181',1,j1_otro,'PENDIENTE');
 crear_estudiante('C21281182',2,j2,'AUTORIZADO');
 crear_estudiante('B21281183',2,j2_otro,'RECHAZADO');
 crear_estudiante('BC21281184',1,j1,'RETIRADO');
 crear_estudiante('21281185',1,j1,'CANCELADO');
 crear_estudiante('21281186',2,j2,'APLICADO');
 crear_estudiante('21281187',1,j1,'REAUTORIZADO');
 crear_estudiante('21281188',1,j1,'REENVIADO');
 crear_estudiante('21281189',2,j2,'PENDIENTE');

 -- Ocho aspirantes con solicitud activa; el registro duplicado de 1/2026 se
 -- conserva sin solicitud asociada.
 crear_aspirante('F2026A001',1,j1,'PENDIENTE');
 crear_aspirante('F2026A002',2,j2,'AUTORIZADO');
 crear_aspirante('F2026A003',1,j1,'RETIRADO');
 crear_aspirante('F2026B004',2,j2,'RECHAZADO');
 crear_aspirante('F2026B005',1,j1,'CANCELADO');
 crear_aspirante('F2026B006',2,j2,'APLICADO');
 crear_aspirante('F2026B007',1,j1_otro,'PENDIENTE');
 crear_aspirante('F2026B008',2,j2,'PENDIENTE');
END;
/

PROMPT === Comprobaciones finales obligatorias ===
DECLARE
 n NUMBER;v_s NUMBER;v_d NUMBER;
BEGIN
 SELECT COUNT(*) INTO n FROM Estudiantes;
 IF n<>9 THEN RAISE_APPLICATION_ERROR(-20920,'Se esperaban 9 estudiantes'); END IF;
 SELECT COUNT(*) INTO n FROM Aspirantes;
 IF n<>9 THEN RAISE_APPLICATION_ERROR(-20921,'Se esperaban 9 registros de aspirantes (8 fichas)'); END IF;
 SELECT COUNT(*) INTO n FROM Aspirantes WHERE ficha='F2026A001' AND curp='MOPA080512MDFRNN01' AND anio=2026;
 IF n<>2 THEN RAISE_APPLICATION_ERROR(-20922,'Falta duplicado academico entre periodos'); END IF;
 SELECT COUNT(*) INTO n FROM Solicitudes;
 IF n<>17 THEN RAISE_APPLICATION_ERROR(-20923,'Se esperaban 17 solicitudes'); END IF;
 SELECT COUNT(*) INTO n FROM Convocatorias_TipoSolicitudes;
 IF n<>2 THEN RAISE_APPLICATION_ERROR(-20931,'Se esperaban 2 configuraciones solo de convocatoria abierta'); END IF;
 SELECT COUNT(*) INTO n FROM Deducciones_autorizadas;
 IF n<>8 THEN RAISE_APPLICATION_ERROR(-20930,'Se esperaban 8 deducciones'); END IF;
 SELECT COUNT(*) INTO n FROM Solicitudes WHERE id_estatus_solicitud=6;
 IF n<2 THEN RAISE_APPLICATION_ERROR(-20924,'Faltan solicitudes RETIRADO'); END IF;
 SELECT COUNT(*) INTO n FROM Solicitudes WHERE id_estatus_solicitud=4;
 IF n<2 THEN RAISE_APPLICATION_ERROR(-20925,'Faltan solicitudes CANCELADO'); END IF;
 SELECT COUNT(*) INTO n FROM Solicitudes WHERE id_estatus_solicitud=5;
 IF n<2 THEN RAISE_APPLICATION_ERROR(-20926,'Faltan solicitudes APLICADO'); END IF;
 SELECT COUNT(*) INTO n FROM Solicitudes s JOIN Deducciones_autorizadas d ON d.id_solicitud=s.id_solicitud
  WHERE s.num_control='21281188' AND s.id_estatus_solicitud=1 AND s.id_tipo_solicitud=2
   AND d.estatus_deduccion=4 AND d.id_tipo_solicitud=1;
 IF n<>1 THEN RAISE_APPLICATION_ERROR(-20927,'Reenvio con deduccion cancelada no conserva tipo anterior'); END IF;
 SELECT COUNT(*) INTO n FROM Deducciones_autorizadas d WHERE NOT EXISTS
  (SELECT 1 FROM Historial_Deducciones h WHERE h.id_deduccion_autorizada=d.id_deduccion_autorizada);
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20928,'Deduccion sin historial inicial'); END IF;
 SELECT COUNT(*) INTO n FROM Solicitudes s JOIN Convocatorias c ON c.id_convocatoria=s.id_convocatoria
  WHERE s.ficha IS NOT NULL AND (s.periodo<>c.id_periodo OR s.anio<>c.anio);
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20929,'Aspirante asociado a convocatoria equivocada'); END IF;
 -- El administrador autorizante no se pierde al cancelar ni al aplicar: la
 -- deduccion debe seguir apuntando a quien la autorizo y el ejecutor solo
 -- queda en el historial.
 SELECT COUNT(*) INTO n FROM Deducciones_autorizadas WHERE id_administrador IS NULL;
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20932,'Deduccion sin administrador autorizante'); END IF;
 SELECT COUNT(*) INTO n FROM Deducciones_autorizadas d
  WHERE d.estatus_deduccion IN (4,5) AND NOT EXISTS (
   SELECT 1 FROM Historial_Deducciones h
    WHERE h.id_deduccion_autorizada=d.id_deduccion_autorizada AND h.id_estatus=2
     AND h.id_administrador=d.id_administrador);
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20933,'La deduccion no conserva a quien la autorizo'); END IF;
 SELECT COUNT(*) INTO n FROM Deducciones_autorizadas d
  WHERE d.estatus_deduccion=5 AND NOT EXISTS (
   SELECT 1 FROM Historial_Deducciones h
    WHERE h.id_deduccion_autorizada=d.id_deduccion_autorizada AND h.id_estatus=5);
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20934,'Deduccion aplicada sin ejecutor en el historial'); END IF;
 SELECT COUNT(*) INTO n FROM (
  SELECT h.id_deduccion_autorizada FROM Historial_Deducciones h
   WHERE h.id_estatus=5 GROUP BY h.id_deduccion_autorizada HAVING COUNT(*)>1);
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20935,'Deduccion aplicada mas de una vez'); END IF;
 DBMS_OUTPUT.PUT_LINE('OK | 9 estudiantes, 9 registros aspirantes, 17 solicitudes, 8 deducciones, estados, autorizantes e historiales');
END;
/
COMMIT;
PROMPT === Resumen del seed ===
SELECT 'ESTUDIANTES' entidad,COUNT(*) total FROM Estudiantes
UNION ALL SELECT 'ASPIRANTES',COUNT(*) FROM Aspirantes
UNION ALL SELECT 'ADMINISTRADORES',COUNT(*) FROM Administradores
UNION ALL SELECT 'CONVOCATORIAS',COUNT(*) FROM Convocatorias
UNION ALL SELECT 'FORMULARIOS',COUNT(*) FROM Formularios
UNION ALL SELECT 'PREGUNTAS',COUNT(*) FROM Preguntas
UNION ALL SELECT 'OPCIONES',COUNT(*) FROM Opciones
UNION ALL SELECT 'SOLICITUDES',COUNT(*) FROM Solicitudes
UNION ALL SELECT 'DEDUCCIONES',COUNT(*) FROM Deducciones_autorizadas
UNION ALL SELECT 'HIST_SOLICITUDES',COUNT(*) FROM Historial_Solicitudes
UNION ALL SELECT 'HIST_DEDUCCIONES',COUNT(*) FROM Historial_Deducciones;
PROMPT === Estados de solicitudes ===
SELECT e.nombre,COUNT(*) total FROM Solicitudes s
 JOIN Estatus_Solicitudes e ON e.id_estatus_solicitud=s.id_estatus_solicitud
 GROUP BY e.nombre ORDER BY e.nombre;
PROMPT Seed de demostracion finalizado. Convocatorias con IDs 900001 y 900002.
EXIT SUCCESS
