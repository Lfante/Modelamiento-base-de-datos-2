/*
 DUOC UC - PRY2205 - Experiencia 3 - Semana 7
 Actividad formativa: Optimizando consultas SQL
 Caso: SpaceLive Producciones
 Autores: Nicolás Núñez - Constanza Parra
 Conexion: PRY2205_ACTIVIDAD_S7 (usuario PRY2205_S7)

 Requisito previo: ejecutar con SYSTEM el bloque XE de creacion de usuario
 y ejecutar luego el esquema poblado oficial conectado como PRY2205_S7.
 Ejecucion: F5 en Oracle SQL Developer.
 Nota: este archivo sustituye el contenido de DETALLE_BONIFICACIONES_TRABAJADOR
 en cada ejecucion, para evitar duplicados; no modifica los salarios base.
*/
SET SERVEROUTPUT ON;
SET LINESIZE 250;
SET PAGESIZE 100;
ALTER SESSION SET NLS_NUMERIC_CHARACTERS = ',.';

PROMPT === CASO 1: SINONIMOS PRIVADOS ===
-- Se crean alias locales para las tres tablas exigidas por la actividad.
CREATE OR REPLACE SYNONYM syn_s7_trabajador FOR trabajador;
CREATE OR REPLACE SYNONYM syn_s7_antiguedad FOR bono_antiguedad;
CREATE OR REPLACE SYNONYM syn_s7_tickets FOR tickets_concierto;

-- Es una tabla de resultados de simulacion: se limpia antes de recargarla.
DELETE FROM detalle_bonificaciones_trabajador;

-- Un registro por ticket; se incluyen trabajadores elegibles sin tickets.
-- La antiguedad se relaciona por un NON-EQUI JOIN contra la tabla de tramos.
-- LEFT JOIN mantiene trabajadores elegibles aun cuando falte un tramo.
INSERT INTO detalle_bonificaciones_trabajador
 (num, rut, nombre_trabajador, sueldo_base, num_ticket, direccion,
  sistema_salud, monto, bonif_x_ticket, simulacion_x_ticket,
  simulacion_antiguedad)
SELECT
  seq_det_bonif.NEXTVAL,
  TO_CHAR(t.numrut, 'FM999G999G990') || '-' || UPPER(t.dvrut),
  INITCAP(TRIM(t.nombre) || ' ' || t.appaterno || ' ' || t.apmaterno),
  '$' || TO_CHAR(t.sueldo_base, 'FM999G999G999G990'),
  NVL(TO_CHAR(tc.nro_ticket), 'No hay info'),
  INITCAP(t.direccion),
  UPPER(i.nombre_isapre),
  '$' || TO_CHAR(NVL(tc.monto_ticket,0), 'FM999G999G999G990'),
  '$' || TO_CHAR(ROUND(CASE
      WHEN tc.monto_ticket <= 50000 OR tc.monto_ticket IS NULL THEN 0
      WHEN tc.monto_ticket <= 100000 THEN tc.monto_ticket * 0.05
      ELSE tc.monto_ticket * 0.07 END), 'FM999G999G999G990'),
  '$' || TO_CHAR(ROUND(t.sueldo_base + CASE
      WHEN tc.monto_ticket <= 50000 OR tc.monto_ticket IS NULL THEN 0
      WHEN tc.monto_ticket <= 100000 THEN tc.monto_ticket * 0.05
      ELSE tc.monto_ticket * 0.07 END), 'FM999G999G999G990'),
  '$' || TO_CHAR(ROUND(t.sueldo_base * (1 + NVL(ba.porcentaje,0))),
               'FM999G999G999G990')
FROM syn_s7_trabajador t
INNER JOIN isapre i ON i.cod_isapre = t.cod_isapre
LEFT JOIN syn_s7_tickets tc ON tc.numrut_t = t.numrut
LEFT JOIN syn_s7_antiguedad ba
  ON TRUNC(MONTHS_BETWEEN(SYSDATE, t.fecing) / 12)
     BETWEEN ba.limite_inferior AND ba.limite_superior
WHERE i.porc_descto_isapre > 4
  AND t.fecnac IS NOT NULL
  AND ADD_MONTHS(t.fecnac, 50 * 12) > TRUNC(SYSDATE);

COMMIT;
PROMPT === CASO 1: REPORTE DETALLE DE BONIFICACIONES ===
COLUMN rut FORMAT A15;
COLUMN nombre_trabajador FORMAT A32;
COLUMN sueldo_base FORMAT A14;
COLUMN num_ticket FORMAT A12;
COLUMN direccion FORMAT A38;
COLUMN sistema_salud FORMAT A15;
COLUMN monto FORMAT A14;
COLUMN bonif_x_ticket FORMAT A15;
COLUMN simulacion_x_ticket FORMAT A19;
COLUMN simulacion_antiguedad FORMAT A22;
SELECT num, rut, nombre_trabajador, sueldo_base, num_ticket,
       direccion, sistema_salud, monto, bonif_x_ticket,
       simulacion_x_ticket, simulacion_antiguedad
FROM detalle_bonificaciones_trabajador
ORDER BY TO_NUMBER(REPLACE(REPLACE(monto, '$', ''), '.', '')) DESC,
         nombre_trabajador ASC;

PROMPT === CASO 2 ETAPA 1: SINONIMOS Y VISTA DE ESTUDIOS ===
CREATE OR REPLACE SYNONYM syn_s7_escolaridad FOR bono_escolar;
CREATE OR REPLACE SYNONYM syn_s7_cargas FOR asignacion_familiar;

-- Se incluyen CAJEROS O trabajadores con una o dos cargas.
-- La vista contiene una subconsulta correlacionada para contar cargas.
-- El ORDER BY se aplica en la consulta a la vista, no en su definicion.
CREATE OR REPLACE VIEW v_aumentos_estudios AS
SELECT
  TO_CHAR(t.numrut, 'FM999G999G990') AS rut_trabajador,
  INITCAP(TRIM(t.nombre) || ' ' || t.appaterno || ' ' || t.apmaterno) AS trabajador,
  UPPER(be.descrip) AS descrip,
  be.porc_bono AS pct_estudios,
  t.sueldo_base AS sueldo_actual,
  ROUND(t.sueldo_base * be.porc_bono / 100) AS aumento,
  '$' || TO_CHAR(ROUND(t.sueldo_base * (1 + be.porc_bono / 100)),
                 'FM999G999G999G990') AS sueldo_aumentado
FROM syn_s7_trabajador t
INNER JOIN syn_s7_escolaridad be ON be.id_escolar = t.id_escolaridad_t
LEFT JOIN tipo_trabajador tt ON tt.id_categoria = t.id_categoria_t
WHERE UPPER(tt.desc_categoria) = 'CAJERO'
   OR (SELECT COUNT(*) FROM syn_s7_cargas af
       WHERE af.numrut_t = t.numrut) BETWEEN 1 AND 2
WITH READ ONLY;

PROMPT === CASO 2 ETAPA 1: CONSULTA DE LA VISTA ===
COLUMN trabajador FORMAT A32;
COLUMN descrip FORMAT A38;
COLUMN pct_estudios FORMAT A13;
COLUMN sueldo_aumentado FORMAT A18;
SELECT rut_trabajador, trabajador, descrip, pct_estudios,
       sueldo_actual, aumento, sueldo_aumentado
FROM v_aumentos_estudios
ORDER BY pct_estudios ASC, trabajador ASC;

PROMPT === CASO 2 ETAPA 2: INDICES PARA DOS PREDICADOS ===
-- Se eliminan solo los indices que crea este archivo, si existen.
BEGIN
  EXECUTE IMMEDIATE 'DROP INDEX idx_s7_apmaterno';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE != -1418 THEN RAISE; END IF;
END;
/
BEGIN
  EXECUTE IMMEDIATE 'DROP INDEX idx_s7_upper_apmaterno';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE != -1418 THEN RAISE; END IF;
END;
/

CREATE INDEX idx_s7_apmaterno ON trabajador (apmaterno);
CREATE INDEX idx_s7_upper_apmaterno ON trabajador (UPPER(apmaterno));

-- Las estadisticas ayudan a Oracle a evaluar los indices, pero el plan
-- depende del volumen de datos y del optimizador; FULL es posible.
BEGIN
  DBMS_STATS.GATHER_TABLE_STATS(USER, 'TRABAJADOR', CASCADE => TRUE);
END;
/

PROMPT === CASO 2 ETAPA 2: CONSULTA POR APELLIDO MATERNO ===
SELECT t.numrut, t.fecnac, t.nombre, t.appaterno, t.apmaterno
FROM trabajador t
INNER JOIN isapre i ON i.cod_isapre = t.cod_isapre
WHERE t.apmaterno = 'CASTILLO'
ORDER BY t.nombre;

PROMPT === CASO 2 ETAPA 2: CONSULTA CON UPPER ===
SELECT t.numrut, t.fecnac, t.nombre, t.appaterno, t.apmaterno
FROM trabajador t
INNER JOIN isapre i ON i.cod_isapre = t.cod_isapre
WHERE UPPER(t.apmaterno) = 'CASTILLO'
ORDER BY t.nombre;

PROMPT === VALIDACION: OBJETOS CREADOS ===
SELECT object_type, object_name, status
FROM user_objects
WHERE object_name IN
('V_AUMENTOS_ESTUDIOS', 'IDX_S7_APMATERNO', 'IDX_S7_UPPER_APMATERNO',
 'SYN_S7_TRABAJADOR', 'SYN_S7_ANTIGUEDAD', 'SYN_S7_TICKETS',
 'SYN_S7_ESCOLARIDAD', 'SYN_S7_CARGAS')
ORDER BY object_type, object_name;

PROMPT === VALIDACION: CANTIDADES ===
SELECT 'DETALLE_BONIFICACIONES_TRABAJADOR' tabla, COUNT(*) filas
FROM detalle_bonificaciones_trabajador
UNION ALL
SELECT 'V_AUMENTOS_ESTUDIOS', COUNT(*) FROM v_aumentos_estudios;

-- Para visualizar planes reales en SQL Developer, seleccionar cada
-- SELECT de apellido y usar F10 (Explain Plan). Con pocos registros,
-- Oracle puede preferir TABLE ACCESS FULL aunque existan indices.
