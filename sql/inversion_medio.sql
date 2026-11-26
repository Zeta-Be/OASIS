-- OASIS v2.0 — medio y campana_taxonomia en v_inversion_diaria, para BI
--
-- Dos pedidos de BI (26-11-2026):
--   1. Separar OOH convencional de OOH digital (reportes de MMM y BS). El dato
--      ya está en OASIS: es la columna MEDIO del Flow, que la carga guarda en
--      compras.medio (enum: OOH, DOOH) y v_materiales ya expone.
--   2. `campana` mezcla nombres cortos (cuando la campaña está en el glosario)
--      con taxonomías completas (cuando no está). `campana` no se toca; se
--      agrega `campana_taxonomia`, que es siempre la taxonomía completa de la
--      compra (compras.campana_taxonomia; vacía solo si el Flow no trae una).
--      Para el nombre corto, siempre, ya existe campana_grupo.
--
-- Este archivo solo agrega las dos columnas AL FINAL de v_inversion_diaria
-- (23 y 24), como se hizo con mes_compra, moneda, mercado_id y campana_grupo.
-- Las 22 anteriores no cambian de nombre, de orden ni de valor.
--
-- No toca el reparto, ni inversion_diaria, ni las vistas semanal y total, ni
-- las vistas _cliente (que nombran sus columnas una por una).
--
-- Va junto con el cambio de ESQUEMA en exportar_bq.py: el exportador se
-- detiene si la vista y su lista de columnas no coinciden. Orden: aplicar
-- esto, correr exportar_bq.py y redesplegar el job diario.
--
-- Después de aplicar: SELECT * FROM v_cuadre;  (debe salir vacío)
--                     sql/inversion_pruebas.sql

BEGIN;

CREATE OR REPLACE VIEW public.v_inversion_diaria
WITH (security_invoker = true)
AS
WITH corte AS (
    SELECT COALESCE(NULLIF((SELECT valor FROM configuracion WHERE clave = 'fecha_corte'), '')::date, CURRENT_DATE) AS fecha_corte
)
SELECT v.mercado AS site,
    v.cliente AS bu,
    (EXTRACT(year FROM t.fecha))::integer AS year,
    (EXTRACT(month FROM t.fecha))::integer AS month,
    (EXTRACT(week FROM t.fecha))::integer AS week,
    t.fecha AS date,
    v.proveedor,
    v.tipo_costo,
    v.formato,
    v.valor_total,
    v.compra_codigo AS id,
    v.material_codigo AS id_ejecucion,
    v.campana,
    v.sub_campana,
    t.pct_participacion,
    t.costo_proyectado,
    CASE WHEN t.fecha <= k.fecha_corte THEN 'EJECUTADO'::text ELSE 'PROGRAMADO'::text END AS estado,
    CASE WHEN t.fecha <= k.fecha_corte THEN t.costo_proyectado ELSE 0::numeric END AS costo_ejecutado,
    (date_trunc('month', cm.fecha_inicio::timestamptz))::date AS mes_compra,
    v.moneda,
    v.mercado_id,
    v.campana_grupo,
    v.medio::text AS medio,
    cm.campana_taxonomia
FROM inversion_diaria t
JOIN v_materiales v ON v.material_id = t.material_id
JOIN compras cm ON cm.id = t.compra_id
CROSS JOIN corte k;

COMMIT;
