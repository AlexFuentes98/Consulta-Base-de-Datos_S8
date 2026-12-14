/* 
=======================================================================
   Consulta de Bases de Datos - Semana 8
   Aplicando control de acceso a bases de datos
   Alexander Fuentes
=======================================================================
   EJECUTAR POR BLOQUES EN LA CONEXION QUE INDICA CADA ENCABEZADO.
   No ejecutar todo desde una sola conexion.
   1. ADMIN (Cloud) o SYSTEM (XE, dentro de XEPDB1).
   2. USER1: cargar script oficial y configurar acceso a objetos.
   3. USER2: generar detalle mensual (caso 2).
   4. USER1: crear vista, comparar planes e incorporar indices (caso 3).
======================================================================= 
*/
-- =======================================================================
-- BLOQUE 1 - ADMIN (Oracle Cloud)
-- CASO 1: Usuarios, roles y privilegios de sistema
-- =======================================================================
-- La variable se solicita una sola vez para ambos usuarios.
-- SET DEFINE ON habilita las variables de sustitucion de SQL Developer.
-- SET VERIFY OFF evita mostrar el texto antes y despues de sustituir
-- ACCEPT solicita valores en tiempo de ejecucion; HIDE oculta las claves.
SET DEFINE ON
SET VERIFY OFF
ACCEPT TS_DATOS CHAR PROMPT 'Tablespace (DATA para Cloud, USERS para XE): '
ACCEPT CLAVE_USER1 CHAR PROMPT 'Clave nueva de PRY2205_USER1: ' HIDE
ACCEPT CLAVE_USER2 CHAR PROMPT 'Clave nueva de PRY2205_USER2: ' HIDE

CREATE USER PRY2205_USER1 IDENTIFIED BY "USUARIO_1"
    DEFAULT TABLESPACE TS_DATOS
    TEMPORARY TABLESPACE TEMP
    QUOTA 50M ON TS_DATOS;

CREATE USER PRY2205_USER2 IDENTIFIED BY "USUARIO_2"
    DEFAULT TABLESPACE TS_DATOS
    TEMPORARY TABLESPACE TEMP
    QUOTA 0 ON TS_DATOS;

-- UNDEFINE elimina de la sesion los valores de sustitucion usados.
UNDEFINE USUARIO_1
UNDEFINE USUARIO_2
UNDEFINE TS_DATOS
-- Restaurar la visualizacion normal de sustituciones tras borrar las claves.
SET VERIFY ON

CREATE ROLE PRY2205_ROL_D;
CREATE ROLE PRY2205_ROL_P;

-- Privilegio individual de conexion a cada cuenta.
GRANT CREATE SESSION TO PRY2205_USER1, PRY2205_USER2;

-- El propietario puede crear objetos en su propio esquema.
-- Oracle permite al dueño crear indices en sus propias tablas; no es necesario conceder CREATE ANY INDEX.
GRANT CREATE TABLE, CREATE VIEW, CREATE SYNONYM TO PRY2205_ROL_D;
GRANT PRY2205_ROL_D TO PRY2205_USER1;

-- Privilegio asignado solammente al responsable de los sinonimos publicos.
GRANT CREATE PUBLIC SYNONYM TO PRY2205_USER1;

-- Las acciones de USER2 se limitan a su propio esquema y los objetos autorizados.
-- CREATE ROLE y CREATE PROCEDURE se incluyen ya que la Tabla 2 los solicita.
GRANT CREATE SEQUENCE, CREATE PROCEDURE, CREATE ROLE TO PRY2205_ROL_P;
GRANT PRY2205_ROL_P TO PRY2205_USER2;

-- No se otorgan SELECT ANY TABLE, DBA, RESOURCE ni privilegios ANY.
-- Verificar cuentas y tablespaces creados; estas consultas las realiza ADMIN
SELECT username AS usuario,
       default_tablespace AS tablespace_datos,
       temporary_tablespace AS tablespace_temporal
FROM dba_users
WHERE username IN ('PRY2205_USER1', 'PRY2205_USER2')
ORDER BY username;

SELECT grantee, granted_role
FROM dba_role_privs
WHERE grantee IN ('PRY2205_USER1', 'PRY2205_USER2')
ORDER BY grantee, granted_role;

-- Verificar las cuotas: USER1 necesita espacio, USER2 no crea tablas.
SELECT username, tablespace_name, max_bytes
FROM dba_ts_quotas
WHERE username IN ('PRY2205_USER1', 'PRY2205_USER2')
ORDER BY username;

-- =======================================================================
-- BLOQUE 2 - PRY2205_USER1 (OWNER)
-- CASO 1: Carga de datos, sinonimos y permisos de objeto

-- Sinonimos PUBLICOS: interfaz compartida con el usuario de reporteria.
-- Tener un sinonimo no concede acceso en si por si mismo.
CREATE OR REPLACE PUBLIC SYNONYM S8_PRESTAMO FOR PRY2205_USER1.PRESTAMO;
CREATE OR REPLACE PUBLIC SYNONYM S8_LIBRO FOR PRY2205_USER1.LIBRO;
CREATE OR REPLACE PUBLIC SYNONYM S8_ALUMNO FOR PRY2205_USER1.ALUMNO;
CREATE OR REPLACE PUBLIC SYNONYM S8_CARRERA FOR PRY2205_USER1.CARRERA;
CREATE OR REPLACE PUBLIC SYNONYM S8_VALOR_MULTA FOR PRY2205_USER1.VALOR_MULTA_PRESTAMO;
CREATE OR REPLACE PUBLIC SYNONYM S8_REBAJA_MULTA FOR PRY2205_USER1.REBAJA_MULTA;
CREATE OR REPLACE PUBLIC SYNONYM S8_DETALLE FOR PRY2205_USER1.DETALLE_PRESTAMO_MENSUAL;

-- Sinonimos PRIVADOS: exclusivos para consultas y vista del propietario.
CREATE OR REPLACE SYNONYM SIN_DETALLE FOR PRY2205_USER1.DETALLE_PRESTAMO_MENSUAL;
CREATE OR REPLACE SYNONYM SIN_PRESTAMO FOR PRY2205_USER1.PRESTAMO;
CREATE OR REPLACE SYNONYM SIN_ALUMNO FOR PRY2205_USER1.ALUMNO;
CREATE OR REPLACE SYNONYM SIN_CARRERA FOR PRY2205_USER1.CARRERA;
CREATE OR REPLACE SYNONYM SIN_VALOR_MULTA FOR PRY2205_USER1.VALOR_MULTA_PRESTAMO;

-- USER2 recibe SELECT solo en las tablas que requiere el caso N°2.
GRANT SELECT ON PRESTAMO TO PRY2205_ROL_P;
GRANT SELECT ON LIBRO TO PRY2205_ROL_P;
GRANT SELECT ON ALUMNO TO PRY2205_ROL_P;
GRANT SELECT ON CARRERA TO PRY2205_ROL_P;
GRANT SELECT ON VALOR_MULTA_PRESTAMO TO PRY2205_ROL_P;
GRANT SELECT ON REBAJA_MULTA TO PRY2205_ROL_P;
GRANT SELECT, INSERT ON DETALLE_PRESTAMO_MENSUAL TO PRY2205_ROL_P;

-- Comprobar los permisos de objeto concedidos al rol de reporteria.
SELECT grantee, table_name, privilege
FROM user_tab_privs_made
WHERE grantee = 'PRY2205_ROL_P'
ORDER BY table_name, privilege;

SELECT synonym_name, table_owner, table_name
FROM all_synonyms
WHERE (owner = 'PUBLIC' AND synonym_name LIKE 'S8\_%' ESCAPE '\')
   OR (owner = USER AND synonym_name LIKE 'SIN\_%' ESCAPE '\')
ORDER BY owner, synonym_name;

-- =======================================================================
-- BLOQUE 3 - PRY2205_USER2 (DESARROLLADOR)
-- CASO 2: Informe detalle mensual de prestamos
-- =======================================================================
--comprobar con USER2 si el rol esta activo(opc)
SELECT USER AS usuario_actual FROM dual;
SELECT role AS rol_activo FROM session_roles WHERE role = 'PRY2205_ROL_P';

-- Ejecutar el CREATE sola 1 vez. Si existe, continuar con el INSERT.
CREATE SEQUENCE SEQ_DET_PRESTAMO_MENSUAL
    START WITH 1 INCREMENT BY 1 NOCACHE NOCYCLE;

/*
    Se selecciona el mismo mes del año anterior, NO el mes anterior.
    Solo devoluciones efectivas: un prestamo sin fecha_entrega no se considera
    devuelto ni se clasifica como puntual. El poblado oficial tiene fechas.
    Dias de atraso: diferencia de fechas calendario, nunca negativa.
    Anomalia en la tabla oficial: el dia 3 pertenece a dos tramos, y el dia 6
    no pertenece a ninguno. MIN resuelve el solapamiento sin duplicar y con
    el menor cobro; NVL asigna 0 cuando tarifa es NULL.
    NOT EXISTS evita volver a insertar el mismo prestamo en el mismo proceso.
*/
INSERT INTO S8_DETALLE (
    correlativo, fecha_proceso, prestamoid, libro, ejemplarid,
    alumno, carrera, dias_atraso_devolucion, valor_multa
)
SELECT SEQ_DET_PRESTAMO_MENSUAL.NEXTVAL AS correlativo,
       TO_CHAR(SYSDATE, 'MM/YYYY') AS fecha_proceso,
       q.prestamoid AS prestamoid,
       q.libro AS libro,
       q.ejemplarid AS ejemplarid,
       q.alumno AS alumno,
       q.carrera AS carrera,
       q.dias_atraso AS dias_atraso_devolucion,
       ROUND(NVL((
           SELECT MIN(m.valor_multa)
           FROM S8_VALOR_MULTA m
           WHERE q.dias_atraso BETWEEN m.cant_dias_ini AND m.cant_dias_ter
       ), 0) * (1 - NVL(q.porc_rebaja, 0) / 100)) AS valor_multa
FROM (
    SELECT p.prestamoid,
           l.nombre_libro AS libro,
           p.ejemplarid,
           INITCAP(TRIM(a.nombre || ' ' || a.apaterno || ' ' || a.amaterno)) AS alumno,
           c.descripcion AS carrera,
           GREATEST(0, TRUNC(p.fecha_entrega) - TRUNC(p.fecha_termino)) AS dias_atraso,
           r.porc_rebaja_multa AS porc_rebaja
    FROM S8_PRESTAMO p
    JOIN S8_LIBRO l ON l.libroid = p.libroid
    JOIN S8_ALUMNO a ON a.alumnoid = p.alumnoid
    JOIN S8_CARRERA c ON c.carreraid = a.carreraid
    LEFT JOIN S8_REBAJA_MULTA r ON r.carreraid = c.carreraid
    WHERE p.fecha_inicio >= ADD_MONTHS(TRUNC(SYSDATE, 'MM'), -12)
      AND p.fecha_inicio < ADD_MONTHS(TRUNC(SYSDATE, 'MM'), -11)
      AND p.fecha_entrega IS NOT NULL
      AND NOT EXISTS (
          SELECT 1
          FROM S8_DETALLE d
          WHERE d.prestamoid = p.prestamoid
            AND d.fecha_proceso = TO_CHAR(SYSDATE, 'MM/YYYY')
      )
) q;

-- COMMIT confirma la carga del detalle para que USER1 pueda consultarla.
COMMIT;

-- Figura 2: visualizar las filas almacenadas en el periodo ejecutado.
SELECT correlativo AS correlativo,
       fecha_proceso AS fecha_proceso,
       prestamoid AS prestamoid,
       libro AS libro,
       ejemplarid AS ejemplarid,
       alumno AS alumno,
       carrera AS carrera,
       dias_atraso_devolucion AS dias_atraso_devolucion,
       valor_multa AS valor_multa
FROM S8_DETALLE
WHERE fecha_proceso = TO_CHAR(SYSDATE, 'MM/YYYY')
ORDER BY correlativo;

-- =======================================================================
-- BLOQUE 4 - PRY2205_USER1 (OWNER)
-- CASO 3.1: Vista de solo lectura de resumen mensual
-- =======================================================================
-- El detalle es la fuente del resumen. Se usa PRESTAMO para recuperar el
-- identificador de alumno y contar(COUNT) alumnos distintos aunque tengan el mismo
-- nombre. Se conservan los nombres de carrera registrados en el detalle.
-- TOTAL_DEVOL_EN_PLAZO / FUERA_PLAZO cuentan devoluciones (prestamos)
-- La fecha de proceso se hereda del detalle (MM/YYYY del mes de ejecucion).
-- Se resume el proceso actual. El detalle historico permanece almacenado.
CREATE OR REPLACE VIEW VW_RESUMEN_PRESTAMO_MENSUAL AS
SELECT ROW_NUMBER() OVER (ORDER BY d.carrera) AS correlativo,
       d.fecha_proceso AS fecha_proceso,
       d.carrera AS carrera,
       NVL(t.total_alumnos, 0) AS total_alumnos_carrera,
       COUNT(DISTINCT p.alumnoid) AS total_alumnos_solicita_libro,
       SUM(CASE WHEN d.dias_atraso_devolucion = 0 THEN 1 ELSE 0 END) AS total_devol_en_plazo,
       SUM(CASE WHEN d.dias_atraso_devolucion > 0 THEN 1 ELSE 0 END) AS total_devol_fuera_plazo,
       ROUND(SUM(NVL(d.valor_multa, 0))) AS valor_total_multa
FROM SIN_DETALLE d
JOIN SIN_PRESTAMO p ON p.prestamoid = d.prestamoid
LEFT JOIN (
    SELECT c.descripcion AS carrera, COUNT(a.alumnoid) AS total_alumnos
    FROM SIN_CARRERA c
    LEFT JOIN SIN_ALUMNO a ON a.carreraid = c.carreraid
    GROUP BY c.descripcion
) t ON t.carrera = d.carrera
WHERE d.fecha_proceso = TO_CHAR(SYSDATE, 'MM/YYYY')
GROUP BY d.fecha_proceso, d.carrera, t.total_alumnos
WITH READ ONLY;

-- WITH READ ONLY protege la vista contra cambios DML
-- seleccionamos TODO de la tabla VW_RESUMEN_PRESTAMO_MENSUAL para ver el resumen de prestamo mensual
SELECT *
FROM VW_RESUMEN_PRESTAMO_MENSUAL
ORDER BY carrera ASC;

-- =======================================================================
-- PRY2205_USER1
-- CASO 3.2: Comparacion de planes de ejecucion e indices
-- =======================================================================
-- Ejecutar en el siguiente orden para obtener evidencias antes y despues.
-- DBMS_STATS actualiza las estadisticas que usa el optimizador de Oracle.
-- EXPLAIN PLAN estima el plan; DBMS_XPLAN lo muestra con sus predicados.
BEGIN
    DBMS_STATS.GATHER_TABLE_STATS(USER, 'DETALLE_PRESTAMO_MENSUAL', cascade => TRUE);
    DBMS_STATS.GATHER_TABLE_STATS(USER, 'ALUMNO', cascade => TRUE);
    DBMS_STATS.GATHER_TABLE_STATS(USER, 'PRESTAMO', cascade => TRUE);
    DBMS_STATS.GATHER_TABLE_STATS(USER, 'CARRERA', cascade => TRUE);
END;
/

-- Plan ANTES de crear los indices secundarios propuestos.
EXPLAIN PLAN SET STATEMENT_ID = 'S8_ANTES' FOR
SELECT * FROM VW_RESUMEN_PRESTAMO_MENSUAL ORDER BY carrera ASC;

SELECT PLAN_TABLE_OUTPUT
FROM TABLE(DBMS_XPLAN.DISPLAY('PLAN_TABLE', 'S8_ANTES', 'TYPICAL +PREDICATE'));


CREATE INDEX IDX_S8_DET_FECHA_CARR_PREST
    ON DETALLE_PRESTAMO_MENSUAL (fecha_proceso, carrera, prestamoid);

-- Indice en FK de ALUMNO: permite contar alumnos por carrera accediendo
CREATE INDEX IDX_S8_ALUM_CARR_ID
    ON ALUMNO (carreraid, alumnoid);

BEGIN
    DBMS_STATS.GATHER_TABLE_STATS(USER, 'DETALLE_PRESTAMO_MENSUAL', cascade => TRUE);
    DBMS_STATS.GATHER_TABLE_STATS(USER, 'ALUMNO', cascade => TRUE);
END;
/

-- Plan DESPUES: comparar costos, cardinalidades, operaciones y predicados.
EXPLAIN PLAN SET STATEMENT_ID = 'S8_DESPUES' FOR
SELECT * FROM VW_RESUMEN_PRESTAMO_MENSUAL ORDER BY carrera ASC;

SELECT PLAN_TABLE_OUTPUT
FROM TABLE(DBMS_XPLAN.DISPLAY('PLAN_TABLE', 'S8_DESPUES', 'TYPICAL +PREDICATE'));

-- Confirmar la existencia de los indices.
SELECT index_name, table_name, status
FROM user_indexes
WHERE index_name IN ('IDX_S8_DET_FECHA_CARR_PREST', 'IDX_S8_ALUM_CARR_ID')
ORDER BY index_name;

-- Control adicional: los totales deben cuadrar con las filas del detalle.
SELECT COUNT(*) AS total_prestamos,
       COUNT(CASE WHEN dias_atraso_devolucion = 0 THEN 1 END) AS devol_en_plazo,
       COUNT(CASE WHEN dias_atraso_devolucion > 0 THEN 1 END) AS devol_fuera_plazo,
       NVL(SUM(valor_multa), 0) AS total_multas
FROM SIN_DETALLE
WHERE fecha_proceso = TO_CHAR(SYSDATE, 'MM/YYYY');

-- Caso 3.2: comparar el COST y las operaciones de acceso entre ambos planes.
-- Diagnostico de tarifas: muestra atrasos positivos de este proceso con
-- cero o mas de una tarifa aplicable. NO edita los datos ni duplica multas.
SELECT d.prestamoid AS prestamoid,
       d.dias_atraso_devolucion AS dias_atraso,
       COUNT(m.cant_dias_ini) AS tarifas_aplicables
FROM SIN_DETALLE d
LEFT JOIN SIN_VALOR_MULTA m
    ON d.dias_atraso_devolucion BETWEEN m.cant_dias_ini AND m.cant_dias_ter
WHERE d.fecha_proceso = TO_CHAR(SYSDATE, 'MM/YYYY')
  AND d.dias_atraso_devolucion > 0
GROUP BY d.prestamoid, d.dias_atraso_devolucion
HAVING COUNT(m.cant_dias_ini) <> 1
ORDER BY d.prestamoid;


