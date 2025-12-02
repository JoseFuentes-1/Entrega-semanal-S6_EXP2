
/* ==========================================================
   CASO 1: Reportería de Asesorías Banca (3) y Retail (4)
   
-- 	Reporte de profesionales versátiles en Banca y Retail */
SELECT
    t.id_profesional                          AS ID_PROFESIONAL,
    INITCAP(
        t.appaterno || ' ' ||
        t.apmaterno || ' ' ||
        t.nombre
    )                                         AS NOMBRE_COMPLETO,
    SUM(CASE WHEN t.sector = 'BANCA'
             THEN t.cant_asesorias ELSE 0 END)      AS NRO_ASESORIAS_BANCA,
    SUM(CASE WHEN t.sector = 'BANCA'
             THEN t.total_honorarios ELSE 0 END)     AS MONTO_HONORARIOS_BANCA,
    SUM(CASE WHEN t.sector = 'RETAIL'
             THEN t.cant_asesorias ELSE 0 END)      AS NRO_ASESORIAS_RETAIL,
    SUM(CASE WHEN t.sector = 'RETAIL'
             THEN t.total_honorarios ELSE 0 END)     AS MONTO_HONORARIOS_RETAIL,
    SUM(t.cant_asesorias)                            AS TOTAL_ASESORIAS,
    SUM(t.total_honorarios)                          AS TOTAL_HONORARIOS
FROM (
    -- Subconsulta: asesorías en sector Banca (3)
    SELECT
        p.id_profesional,
        p.appaterno,
        p.apmaterno,
        p.nombre,
        'BANCA' AS sector,
        COUNT(*)          AS cant_asesorias,
        SUM(a.honorario)  AS total_honorarios
    FROM profesional p
    JOIN asesoria  a ON a.id_profesional = p.id_profesional
    JOIN empresa   e ON e.cod_empresa    = a.cod_empresa
    JOIN sector    s ON s.cod_sector     = e.cod_sector
    WHERE s.cod_sector = 3
    GROUP BY
        p.id_profesional,
        p.appaterno,
        p.apmaterno,
        p.nombre

    UNION ALL

    -- Subconsulta: asesorías en sector Retail (4)
    SELECT
        p.id_profesional,
        p.appaterno,
        p.apmaterno,
        p.nombre,
        'RETAIL' AS sector,
        COUNT(*)          AS cant_asesorías,
        SUM(a.honorario)  AS total_honorarios
    FROM profesional p
    JOIN asesoria  a ON a.id_profesional = p.id_profesional
    JOIN empresa   e ON e.cod_empresa    = a.cod_empresa
    JOIN sector    s ON s.cod_sector     = e.cod_sector
    WHERE s.cod_sector = 4
    GROUP BY
        p.id_profesional,
        p.appaterno,
        p.apmaterno,
        p.nombre
) t
GROUP BY
    t.id_profesional,
    t.appaterno,
    t.apmaterno,
    t.nombre
HAVING
    -- Solo profesionales que trabajaron en ambos sectores
    COUNT(DISTINCT t.sector) = 2
ORDER BY
    t.id_profesional;



/* ==========================================================
   CASO 2: Resumen de Honorarios (Abril del año pasado)

	1) 	Crear tabla REPORTE_MES (si no existe)
------------------------------------------------------------- */

CREATE TABLE reporte_mes (
    mes_proceso         NUMBER(2),
    anno_proceso        NUMBER(4),
    id_profesional      NUMBER(10),
    nombre_profesional  VARCHAR2(60),
    nombre_profesion    VARCHAR2(25),
    comuna_residencia   VARCHAR2(20),
    nro_asesorias       NUMBER(3),
    monto_honorarios    NUMBER(12),
    honorario_promedio  NUMBER(12),
    honorario_minimo    NUMBER(12),
    honorario_maximo    NUMBER(12)
);

-------------------------------------------------------------
-- 2) Insertar la información de abril del año pasado
-------------------------------------------------------------

INSERT INTO reporte_mes (
    mes_proceso,
    anno_proceso,
    id_profesional,
    nombre_profesional,
    nombre_profesion,
    comuna_residencia,
    nro_asesorias,
    monto_honorarios,
    honorario_promedio,
    honorario_minimo,
    honorario_maximo
)
SELECT
    -- Mes y año del proceso: abril del año pasado (paramétrico)
    TO_NUMBER(TO_CHAR(ADD_MONTHS(SYSDATE, -12), 'MM'))  AS mes_proceso,
    TO_NUMBER(TO_CHAR(ADD_MONTHS(SYSDATE, -12), 'YYYY')) AS anno_proceso,
    p.id_profesional                                     AS id_profesional,
    INITCAP(p.appaterno || ' ' ||
            p.apmaterno || ' ' ||
            p.nombre)                                    AS nombre_profesional,
    pr.nombre_profesion                                  AS nombre_profesion,
    c.nom_comuna                                         AS comuna_residencia,
    COUNT(*)                                             AS nro_asesorias,
    ROUND(SUM(a.honorario))                              AS monto_honorarios,
    ROUND(AVG(a.honorario))                              AS honorario_promedio,
    ROUND(MIN(a.honorario))                              AS honorario_minimo,
    ROUND(MAX(a.honorario))                              AS honorario_maximo
FROM profesional p
JOIN profesion pr ON pr.cod_profesion = p.cod_profesion
JOIN comuna    c  ON c.cod_comuna     = p.cod_comuna
JOIN asesoria  a  ON a.id_profesional = p.id_profesional
WHERE a.fin_asesoria BETWEEN
      -- Primer día de abril del año pasado
      ADD_MONTHS(TRUNC(ADD_MONTHS(SYSDATE, -12), 'YYYY'), 3)
  AND -- Último día de abril del año pasado
      LAST_DAY(ADD_MONTHS(TRUNC(ADD_MONTHS(SYSDATE, -12), 'YYYY'), 3))
GROUP BY
    p.id_profesional,
    p.appaterno,
    p.apmaterno,
    p.nombre,
    pr.nombre_profesion,
    c.nom_comuna
ORDER BY
    p.id_profesional;



/* ==========================================================
   CASO 3: Modificación de Honorarios y actualización de SUELDO

   Requerimientos:
   - Para asesorías finalizadas en marzo del año pasado:
       * Calcular total de honorarios por profesional.
       * Si total < 1.000.000  -> aumentar SUELDO en 10%
       * Si total >= 1.000.000 -> aumentar SUELDO en 15%
   - Generar reportes ANTES y DESPUÉS de actualizar sueldos.
   - Usar DML (UPDATE), funciones de fecha, numéricas, manejo
     de nulos (NVL), JOIN, grupos de datos y restricción.
   ========================================================== */

-------------------------------------------------------------
-- 1) Reporte ANTES de la modificación de sueldo
-------------------------------------------------------------

SELECT
    p.id_profesional                             AS ID_PROFESIONAL,
    INITCAP(p.appaterno || ' ' ||
            p.apmaterno || ' ' ||
            p.nombre)                            AS NOMBRE_PROFESIONAL,
    p.sueldo                                     AS SUELDO_ACTUAL,
    SUM(a.honorario)                             AS TOTAL_HONORARIOS_MARZO
FROM profesional p
JOIN asesoria a ON a.id_profesional = p.id_profesional
WHERE a.fin_asesoria BETWEEN
      -- Primer día de marzo del año pasado
      ADD_MONTHS(TRUNC(ADD_MONTHS(SYSDATE, -12), 'YYYY'), 2)
  AND -- Último día de marzo del año pasado
      LAST_DAY(ADD_MONTHS(TRUNC(ADD_MONTHS(SYSDATE, -12), 'YYYY'), 2))
GROUP BY
    p.id_profesional,
    p.appaterno,
    p.apmaterno,
    p.nombre,
    p.sueldo
ORDER BY
    p.id_profesional;


-------------------------------------------------------------
-- 2) Actualización de SUELDO según total de honorarios
-------------------------------------------------------------

UPDATE profesional p
SET p.sueldo =
    p.sueldo *
    CASE
        WHEN NVL((
            SELECT SUM(a.honorario)
            FROM asesoria a
            WHERE a.id_profesional = p.id_profesional
              AND a.fin_asesoria BETWEEN
                  ADD_MONTHS(TRUNC(ADD_MONTHS(SYSDATE, -12), 'YYYY'), 2)
              AND LAST_DAY(ADD_MONTHS(TRUNC(ADD_MONTHS(SYSDATE, -12), 'YYYY'), 2))
        ), 0) < 1000000
        THEN 1.10
        WHEN NVL((
            SELECT SUM(a.honorario)
            FROM asesoria a
            WHERE a.id_profesional = p.id_profesional
              AND a.fin_asesoria BETWEEN
                  ADD_MONTHS(TRUNC(ADD_MONTHS(SYSDATE, -12), 'YYYY'), 2)
              AND LAST_DAY(ADD_MONTHS(TRUNC(ADD_MONTHS(SYSDATE, -12), 'YYYY'), 2))
        ), 0) >= 1000000
        THEN 1.15
        ELSE 1
    END
WHERE EXISTS (
    SELECT 1
    FROM asesoria a
    WHERE a.id_profesional = p.id_profesional
      AND a.fin_asesoria BETWEEN
          ADD_MONTHS(TRUNC(ADD_MONTHS(SYSDATE, -12), 'YYYY'), 2)
      AND LAST_DAY(ADD_MONTHS(TRUNC(ADD_MONTHS(SYSDATE, -12), 'YYYY'), 2))
);


-- COMMIT;

-------------------------------------------------------------
-- 3) Reporte DESPUÉS de la modificación de sueldo
-------------------------------------------------------------

SELECT
    p.id_profesional                             AS ID_PROFESIONAL,
    INITCAP(p.appaterno || ' ' ||
            p.apmaterno || ' ' ||
            p.nombre)                            AS NOMBRE_PROFESIONAL,
    p.sueldo                                     AS SUELDO_ACTUALIZADO,
    SUM(a.honorario)                             AS TOTAL_HONORARIOS_MARZO
FROM profesional p
JOIN asesoria a ON a.id_profesional = p.id_profesional
WHERE a.fin_asesoria BETWEEN
      ADD_MONTHS(TRUNC(ADD_MONTHS(SYSDATE, -12), 'YYYY'), 2)
  AND LAST_DAY(ADD_MONTHS(TRUNC(ADD_MONTHS(SYSDATE, -12), 'YYYY'), 2))
GROUP BY
    p.id_profesional,
    p.appaterno,
    p.apmaterno,
    p.nombre,
    p.sueldo
ORDER BY
    p.id_profesional;
