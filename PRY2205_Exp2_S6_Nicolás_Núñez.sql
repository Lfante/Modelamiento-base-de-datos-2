/* =====================================================================
   DUOC UC - PRY2205 - Experiencia 2 - Semana 6 - Forma B
   Evaluacion sumativa: Insertando, eliminando y manipulando datos
   Caso: BANK OF BONK
   Autor: Nicolas Nunez (Nicolás Núñez)
   Conexion: PRY2205_ACTIVIDAD_S6 (usuario PRY2205_S6)

   Requisitos: ejecutar previamente los scripts oficiales de la forma B.
   Ejecutar este archivo completo con F5 (Run Script).
   Las fechas se calculan desde SYSDATE. No se utiliza WITH.

   El Caso 2 limpia exclusivamente la tabla resumen generada para que
   el proceso sea repetible; no modifica datos de origen.
   ===================================================================== */

SET SERVEROUTPUT ON;
SET VERIFY OFF;
SET LINESIZE 240;
SET PAGESIZE 100;
COLUMN "Nombre Cliente" FORMAT A40;
COLUMN "RUT Cliente" FORMAT A14;
COLUMN "Fecha Inscripcion" FORMAT A18;
COLUMN "Zona Cliente" FORMAT A15;
COLUMN "Tipo Cliente" FORMAT A30;
COLUMN "Numero Tarjeta" FORMAT A20;
COLUMN "Cupo Compra" FORMAT A16;
COLUMN "Cupo Disponible" FORMAT A16;
COLUMN run_cliente FORMAT A14;
COLUMN nombre_cliente FORMAT A45;
COLUMN monto_compras_avances FORMAT A18;
COLUMN categorizacion_cliente FORMAT A18;

-- =====================================================================
-- CASO 1. REPORTERIA DE CLIENTES
-- INTERSECT exige simultaneamente:
--   a) minimo de transacciones del ano calendario anterior, y
--   b) al menos un avance/super avance en ese mismo ano.
-- La variable de sustitucion se solicita al ejecutar el script.
-- =====================================================================
ACCEPT min_transacciones NUMBER DEFAULT 3 PROMPT 'Cantidad minima de transacciones (ejemplo: 3): '

SELECT
    INITCAP(TRIM(c.pnombre) || ' ' || TRIM(c.appaterno) ||
            NVL2(c.apmaterno, ' ' || TRIM(c.apmaterno), ''))
        AS "Nombre Cliente",
    TO_CHAR(c.numrun, 'FM999G999G990', 'NLS_NUMERIC_CHARACTERS='',.''')
        || '-' || UPPER(c.dvrun) AS "RUT Cliente",
    TO_CHAR(c.fecha_inscripcion, 'MON-YYYY', 'NLS_DATE_LANGUAGE=SPANISH')
        AS "Fecha Inscripcion",
    CASE
        WHEN c.cod_region IN (1, 2, 3, 4, 15) THEN 'Zona Norte'
        WHEN c.cod_region IN (5, 6, 7, 8, 13, 16) THEN 'Zona Centro'
        WHEN c.cod_region IN (9, 10, 11, 12, 14) THEN 'Zona Sur'
        ELSE 'Sin Clasificar'
    END AS "Zona Cliente",
    tc.nombre_tipo_cliente AS "Tipo Cliente",
    COUNT(tr.nro_transaccion) AS "Transacciones",
    TO_CHAR(tar.nro_tarjeta, 'FM999999999999999999999999999990')
        AS "Numero Tarjeta",
    '$' || TO_CHAR(tar.cupo_compra, 'FM999G999G999G990',
                   'NLS_NUMERIC_CHARACTERS='',.''') AS "Cupo Compra",
    '$' || TO_CHAR(tar.cupo_disp_compra, 'FM999G999G999G990',
                   'NLS_NUMERIC_CHARACTERS='',.''') AS "Cupo Disponible",
    NVL(ROUND(tar.cupo_disp_compra / NULLIF(tar.cupo_compra, 0) * 100), 0)
        AS "Disponibilidad %"
FROM cliente c
INNER JOIN tipo_cliente tc
    ON tc.cod_tipo_cliente = c.cod_tipo_cliente
INNER JOIN tarjeta_cliente tar
    ON tar.numrun = c.numrun
INNER JOIN transaccion_tarjeta_cliente tr
    ON tr.nro_tarjeta = tar.nro_tarjeta
WHERE tr.fecha_transaccion >= ADD_MONTHS(TRUNC(SYSDATE, 'YYYY'), -12)
  AND tr.fecha_transaccion < TRUNC(SYSDATE, 'YYYY')
  AND tar.nro_tarjeta IN (
        SELECT x.nro_tarjeta
        FROM transaccion_tarjeta_cliente x
        WHERE x.fecha_transaccion >= ADD_MONTHS(TRUNC(SYSDATE, 'YYYY'), -12)
          AND x.fecha_transaccion < TRUNC(SYSDATE, 'YYYY')
        GROUP BY x.nro_tarjeta
        HAVING COUNT(*) >= &min_transacciones
        INTERSECT
        SELECT y.nro_tarjeta
        FROM transaccion_tarjeta_cliente y
        INNER JOIN tipo_transaccion_tarjeta ty
            ON ty.cod_tptran_tarjeta = y.cod_tptran_tarjeta
        WHERE y.fecha_transaccion >= ADD_MONTHS(TRUNC(SYSDATE, 'YYYY'), -12)
          AND y.fecha_transaccion < TRUNC(SYSDATE, 'YYYY')
          AND UPPER(ty.nombre_tptran_tarjeta) IN
              ('AVANCE EN EFECTIVO', 'SÚPER AVANCE EN EFECTIVO')
  )
GROUP BY c.pnombre, c.appaterno, c.apmaterno, c.numrun, c.dvrun,
         c.fecha_inscripcion, c.cod_region, tc.nombre_tipo_cliente,
         tar.nro_tarjeta, tar.cupo_compra, tar.cupo_disp_compra
ORDER BY "Transacciones" DESC, "Zona Cliente" ASC, "Nombre Cliente" ASC;

-- =====================================================================
-- CASO 2. RESUMEN DE COMPRA Y AVANCE (DML: DELETE + INSERT)
-- Los clientes deben haberse inscrito en los 10 anos calendario previos
-- (sin incluir el ano actual), y tener al menos una tarjeta BCARD.
-- Las transacciones son exclusivamente las del ano anterior.
-- LEFT JOIN permite incluir clientes sin movimientos de ese periodo.
-- =====================================================================
DELETE FROM resumen_compra_avance_puntos;

INSERT INTO resumen_compra_avance_puntos
    (run_cliente, nombre_cliente, monto_compras_avances,
     categorizacion_cliente, puntos)
SELECT
    TO_CHAR(c.numrun, 'FM999G999G990', 'NLS_NUMERIC_CHARACTERS='',.''')
        || '-' || LOWER(c.dvrun) AS run_cliente,
    INITCAP(TRIM(c.pnombre) || NVL2(c.snombre, ' ' || TRIM(c.snombre), '') ||
            ' ' || TRIM(c.appaterno) ||
            NVL2(c.apmaterno, ' ' || TRIM(c.apmaterno), '')) AS nombre_cliente,
    '$' || TO_CHAR(ROUND(NVL(SUM(tr.monto_transaccion), 0)),
                   'FM999G999G999G990', 'NLS_NUMERIC_CHARACTERS='',.''')
        AS monto_compras_avances,
    CASE
        WHEN NVL(SUM(tr.monto_transaccion), 0) <= 99999 THEN 'SIN CATEGORIA'
        WHEN SUM(tr.monto_transaccion) <= 1000000 THEN 'BRONCE'
        WHEN SUM(tr.monto_transaccion) <= 4000000 THEN 'PLATA'
        WHEN SUM(tr.monto_transaccion) <= 8000000 THEN 'SILVER'
        WHEN SUM(tr.monto_transaccion) <= 15000000 THEN 'GOLD'
        ELSE 'PLATINUM'
    END AS categorizacion_cliente,
    0 AS puntos
FROM cliente c
INNER JOIN tarjeta_cliente tar
    ON tar.numrun = c.numrun
LEFT JOIN transaccion_tarjeta_cliente tr
    ON tr.nro_tarjeta = tar.nro_tarjeta
   AND tr.fecha_transaccion >= ADD_MONTHS(TRUNC(SYSDATE, 'YYYY'), -12)
   AND tr.fecha_transaccion < TRUNC(SYSDATE, 'YYYY')
WHERE c.fecha_inscripcion >= ADD_MONTHS(TRUNC(SYSDATE, 'YYYY'), -120)
  AND c.fecha_inscripcion < TRUNC(SYSDATE, 'YYYY')
GROUP BY c.numrun, c.dvrun, c.pnombre, c.snombre,
         c.appaterno, c.apmaterno;

PROMPT === CASO 2: RESUMEN CARGADO (PUNTOS INICIALES = 0) ===
SELECT run_cliente, nombre_cliente, monto_compras_avances,
       categorizacion_cliente, puntos
FROM resumen_compra_avance_puntos
ORDER BY nombre_cliente ASC;

-- =====================================================================
-- CASO 3. CALCULO DE PUNTOS (DML: UPDATE)
-- Elegibles: categoria distinta de SIN CATEGORIA y al menos una tarjeta
-- con cupo_compra >= 1000000.
-- Puntos = ROUND( (monto anual de todas sus tarjetas / 10000) * 250 ).
-- El valor se obtiene en subconsulta correlacionada dentro de SET.
-- La tarjeta elegible se comprueba mediante EXISTS en WHERE.
-- =====================================================================
UPDATE resumen_compra_avance_puntos r
SET puntos = (
    SELECT ROUND(NVL(SUM(tr.monto_transaccion), 0) / 10000 * 250)
    FROM cliente c
    INNER JOIN tarjeta_cliente tar
        ON tar.numrun = c.numrun
    LEFT JOIN transaccion_tarjeta_cliente tr
        ON tr.nro_tarjeta = tar.nro_tarjeta
       AND tr.fecha_transaccion >= ADD_MONTHS(TRUNC(SYSDATE, 'YYYY'), -12)
       AND tr.fecha_transaccion < TRUNC(SYSDATE, 'YYYY')
    WHERE TO_CHAR(c.numrun, 'FM999G999G990',
                  'NLS_NUMERIC_CHARACTERS='',.''') || '-' || LOWER(c.dvrun)
          = r.run_cliente
)
WHERE r.categorizacion_cliente <> 'SIN CATEGORIA'
  AND EXISTS (
      SELECT 1
      FROM cliente c
      INNER JOIN tarjeta_cliente tar
          ON tar.numrun = c.numrun
      WHERE TO_CHAR(c.numrun, 'FM999G999G990',
                    'NLS_NUMERIC_CHARACTERS='',.''') || '-' || LOWER(c.dvrun)
            = r.run_cliente
        AND tar.cupo_compra >= 1000000
  );

PROMPT === CASO 3: RESUMEN CON PUNTOS ACTUALIZADOS ===
SELECT run_cliente, nombre_cliente, monto_compras_avances,
       categorizacion_cliente, puntos
FROM resumen_compra_avance_puntos
ORDER BY nombre_cliente ASC;

COMMIT;

PROMPT === VALIDACION FINAL: CANTIDAD DE CLIENTES POR CATEGORIA ===
SELECT categorizacion_cliente, COUNT(*) AS clientes,
       SUM(puntos) AS total_puntos
FROM resumen_compra_avance_puntos
GROUP BY categorizacion_cliente
ORDER BY categorizacion_cliente;
