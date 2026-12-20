-- =====================================================================
-- USUARIO SYSTEM / ADMIN - CASO 1: USUARIOS, ROLES Y PERMISOS DE SISTEMA
-- =====================================================================

ACCEPT clave_owner CHAR PROMPT 'Clave para PRY2205_EFT: ' HIDE
ACCEPT clave_des   CHAR PROMPT 'Clave para PRY2205_EFT_DES: ' HIDE
ACCEPT clave_con   CHAR PROMPT 'Clave para PRY2205_EFT_CON: ' HIDE

CREATE USER PRY2205_EFT IDENTIFIED BY "&clave_owner"
    DEFAULT TABLESPACE USERS
    TEMPORARY TABLESPACE TEMP
    QUOTA 10M ON USERS;

CREATE USER PRY2205_EFT_DES IDENTIFIED BY "&clave_des"
    DEFAULT TABLESPACE USERS
    TEMPORARY TABLESPACE TEMP
    QUOTA 10M ON USERS;

CREATE USER PRY2205_EFT_CON IDENTIFIED BY "&clave_con"
    DEFAULT TABLESPACE USERS
    TEMPORARY TABLESPACE TEMP
    QUOTA 10M ON USERS;

UNDEFINE clave_owner
UNDEFINE clave_des
UNDEFINE clave_con

-- Roles para consultas de desarrollo y de usuario final.
CREATE ROLE PRY2205_ROL_D;
CREATE ROLE PRY2205_ROL_C;

GRANT PRY2205_ROL_D TO PRY2205_EFT_DES;
GRANT PRY2205_ROL_C TO PRY2205_EFT_CON;

-- Dueno: crea tablas, vistas, secuencias y sinonimos.
GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW,
      CREATE SEQUENCE, CREATE SYNONYM, CREATE PUBLIC SYNONYM
TO PRY2205_EFT;

-- Crea objetos propios pero solo consulta

GRANT CREATE SESSION, CREATE TABLE, CREATE SEQUENCE,
      CREATE TRIGGER
TO PRY2205_EFT_DES;

-- consulta solo objertos creados
GRANT CREATE SESSION TO PRY2205_EFT_CON;


-- =====================================================================
-- CARGA DE DATOS Y SINONIMOS (CASO 1)
-- =====================================================================

SHOW USER;

-- Sinonimos publicos

CREATE OR REPLACE PUBLIC SYNONYM P_EFT_CLIENTE FOR PRY2205_EFT.CLIENTE;
CREATE OR REPLACE PUBLIC SYNONYM P_EFT_TARJETA FOR PRY2205_EFT.TARJETA_CLIENTE;
CREATE OR REPLACE PUBLIC SYNONYM P_EFT_CUOTAS FOR PRY2205_EFT.CUOTA_TRANSAC_TARJETA_CLIENTE;
CREATE OR REPLACE PUBLIC SYNONYM P_EFT_PAGOS FOR PRY2205_EFT.PAGO_MENSUAL_TARJETA_CLIENTE;
CREATE OR REPLACE PUBLIC SYNONYM P_EFT_COBROS FOR PRY2205_EFT.COBRO_MENSUAL_TARJETA;

-- Sinonimos privados

CREATE OR REPLACE SYNONYM S_EFT_CLIENTE FOR PRY2205_EFT.CLIENTE;
CREATE OR REPLACE SYNONYM S_EFT_TARJETA FOR PRY2205_EFT.TARJETA_CLIENTE;
CREATE OR REPLACE SYNONYM S_EFT_TIPO FOR PRY2205_EFT.TIPO_CLIENTE;
CREATE OR REPLACE SYNONYM S_EFT_PROFESION FOR PRY2205_EFT.PROFESION_OFICIO;
CREATE OR REPLACE SYNONYM S_EFT_COMUNA FOR PRY2205_EFT.COMUNA;
CREATE OR REPLACE SYNONYM S_EFT_REGION FOR PRY2205_EFT.REGION;

-- Acceso a tablas
GRANT SELECT ON CLIENTE TO PRY2205_ROL_D;
GRANT SELECT ON TARJETA_CLIENTE TO PRY2205_ROL_D;
GRANT SELECT ON CUOTA_TRANSAC_TARJETA_CLIENTE TO PRY2205_ROL_D;
GRANT SELECT ON PAGO_MENSUAL_TARJETA_CLIENTE TO PRY2205_ROL_D;

-- Guarda en tabla ya creadas.
GRANT INSERT ON COBRO_MENSUAL_TARJETA TO PRY2205_EFT_DES;

GRANT SELECT ON COBRO_MENSUAL_TARJETA
TO PRY2205_EFT_DES WITH GRANT OPTION;


-- =====================================================================
-- CASO 2: COBRO MENSUAL DE TARJETAS
-- =====================================================================

SHOW USER;
ACCEPT periodo CHAR DEFAULT '202403' PROMPT 'Periodo del cobro (AAAAMM) [202403]: '

INSERT INTO P_EFT_COBROS
    (fecha_proceso,
     nro_tarjeta,
     run_cliente,
     nombre_cliente,
     cupo_total_asignado,
     cupo_disponible_antes_pago,
     valor_pago_mes,
     saldo_pago_mes_ant,
     valor_total_pagar_mes,
     cupo_disponible_dp_pago,
     fecha_ultimo_pago)
SELECT
    TO_NUMBER('&periodo') AS fecha_proceso,
    t.nro_tarjeta AS nro_tarjeta,
    TO_CHAR(c.numrun) || '-' || LOWER(c.dvrun) AS run_cliente,
    UPPER(TRIM(c.pnombre) || ' ' || TRIM(c.appaterno)) AS nombre_cliente,
    (t.cupo_compra + t.cupo_super_avance) AS cupo_total_asignado,
    (t.cupo_disp_compra + t.cupo_disp_sp_avance) AS cupo_disponible_antes_pago,
    ROUND(q.total_cuotas) AS valor_pago_mes,
    NVL(p.saldo_pendiente, 0) AS saldo_pago_mes_ant,
    ROUND(q.total_cuotas + NVL(p.saldo_pendiente, 0)) AS valor_total_pagar_mes,
    ROUND(t.cupo_disp_compra + t.cupo_disp_sp_avance + q.total_cuotas)
        AS cupo_disponible_dp_pago,
    p.ultimo_pago AS fecha_ultimo_pago
FROM P_EFT_CLIENTE c
JOIN P_EFT_TARJETA t
    ON t.numrun = c.numrun
JOIN (

    SELECT nro_tarjeta, SUM(valor_cuota) AS total_cuotas
    FROM P_EFT_CUOTAS
    WHERE fecha_venc_cuota >= TO_DATE('&periodo', 'YYYYMM')
      AND fecha_venc_cuota < ADD_MONTHS(TO_DATE('&periodo', 'YYYYMM'), 1)
    GROUP BY nro_tarjeta
) q
    ON q.nro_tarjeta = t.nro_tarjeta
JOIN (

    SELECT nro_tarjeta,
           SUM(CASE
                 WHEN fecha_vencimiento >= TO_DATE('&periodo', 'YYYYMM')
                  AND fecha_vencimiento < ADD_MONTHS(TO_DATE('&periodo', 'YYYYMM'), 1)
                 THEN saldo_por_pagar
                 ELSE 0
               END) AS saldo_pendiente,
           MAX(fecha_pago) AS ultimo_pago
    FROM P_EFT_PAGOS
    WHERE fecha_pago < ADD_MONTHS(TO_DATE('&periodo', 'YYYYMM'), 1)
    GROUP BY nro_tarjeta
) p
    ON p.nro_tarjeta = t.nro_tarjeta
ORDER BY fecha_proceso, nro_tarjeta;

COMMIT;

SELECT fecha_proceso, nro_tarjeta, run_cliente, nombre_cliente,
       cupo_total_asignado, cupo_disponible_antes_pago,
       valor_pago_mes, saldo_pago_mes_ant, valor_total_pagar_mes,
       cupo_disponible_dp_pago,
       TO_CHAR(fecha_ultimo_pago, 'DD/MM/YY') AS fecha_ultimo_pago
FROM P_EFT_COBROS
WHERE fecha_proceso = TO_NUMBER('&periodo')
ORDER BY fecha_proceso, nro_tarjeta;

-- El creador del informe permite la consulta al USUARIOS.
GRANT SELECT ON PRY2205_EFT.COBRO_MENSUAL_TARJETA
TO PRY2205_EFT_CON;

UNDEFINE periodo


-- =====================================================================
-- CASO 3.1: VISTA DE CLIENTES
-- =====================================================================

SHOW USER;

CREATE OR REPLACE VIEW VW_INFO_CLIENTE_COMPLETA AS
SELECT
    ROW_NUMBER() OVER (ORDER BY c.numrun) AS nro,
    TO_CHAR(c.numrun, 'FM99G999G999',
            'NLS_NUMERIC_CHARACTERS='',.''') || '-' || LOWER(c.dvrun)
        AS run_cliente,
    INITCAP(TRIM(c.pnombre) || ' ' || TRIM(c.appaterno)) AS nombre_cliente,
    tc.nombre_tipo_cliente AS nombre_tipo_cliente,
    po.nombre_prof_ofic AS profesion,
    cm.nombre_comuna AS nombre_comuna,
    r.nombre_region AS nombre_region,
    CASE
        WHEN c.cod_tipo_cliente BETWEEN 10 AND 20 THEN 'ALTO INGRESO'
        WHEN c.cod_tipo_cliente = 30 THEN 'MEDIO INGRESO'
        ELSE 'BAJO INGRESO'
    END AS segmento_ingreso,
    t.nro_tarjeta AS numero_tarjeta
FROM S_EFT_CLIENTE c
JOIN S_EFT_TIPO tc
    ON c.cod_tipo_cliente = tc.cod_tipo_cliente
JOIN S_EFT_PROFESION po
    ON c.cod_prof_ofic = po.cod_prof_ofic
JOIN S_EFT_COMUNA cm
    ON c.cod_region = cm.cod_region
   AND c.cod_provincia = cm.cod_provincia
   AND c.cod_comuna = cm.cod_comuna
JOIN S_EFT_REGION r
    ON c.cod_region = r.cod_region
LEFT JOIN (
    -- Si un cliente tiene varias tarjetas, elegir la de menor numero.
    SELECT numrun, MIN(nro_tarjeta) AS nro_tarjeta
    FROM S_EFT_TARJETA
    GROUP BY numrun
) t
    ON c.numrun = t.numrun;

CREATE OR REPLACE PUBLIC SYNONYM P_EFT_VISTA
FOR PRY2205_EFT.VW_INFO_CLIENTE_COMPLETA;

-- otorga PERMISOS
GRANT SELECT ON VW_INFO_CLIENTE_COMPLETA TO PRY2205_ROL_C;

-- Consulta del Caso 3.1 en el orden solicitado.
SELECT nro, run_cliente, nombre_cliente, nombre_tipo_cliente,
       profesion, nombre_comuna, nombre_region, segmento_ingreso,
       numero_tarjeta
FROM P_EFT_VISTA
ORDER BY nro;


-- =====================================================================
-- CASO 3.2: PLANES E INDICE
-- =====================================================================

SHOW USER;

EXPLAIN PLAN SET STATEMENT_ID = 'EFT_ANTES' FOR
SELECT nro, run_cliente, nombre_cliente, numero_tarjeta
FROM VW_INFO_CLIENTE_COMPLETA
WHERE numero_tarjeta IS NOT NULL
ORDER BY nro;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, 'EFT_ANTES', 'BASIC +COST'));

CREATE INDEX IDX_EFT_TARJETA_NUMRUN
ON TARJETA_CLIENTE (NUMRUN, NRO_TARJETA);

EXPLAIN PLAN SET STATEMENT_ID = 'EFT_DESPUES' FOR
SELECT nro, run_cliente, nombre_cliente, numero_tarjeta
FROM VW_INFO_CLIENTE_COMPLETA
WHERE numero_tarjeta IS NOT NULL
ORDER BY nro;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, 'EFT_DESPUES', 'BASIC +COST'));

-- =====================================================================
-- COMPROBACION DE PERMISOS
-- =====================================================================

SHOW USER;

SELECT fecha_proceso, nro_tarjeta, run_cliente, nombre_cliente,
       valor_pago_mes, saldo_pago_mes_ant, valor_total_pagar_mes
FROM P_EFT_COBROS
ORDER BY fecha_proceso, nro_tarjeta;

SELECT nro, run_cliente, nombre_cliente, nombre_tipo_cliente,
       profesion, nombre_comuna, nombre_region, segmento_ingreso,
       numero_tarjeta
FROM P_EFT_VISTA
ORDER BY nro;
