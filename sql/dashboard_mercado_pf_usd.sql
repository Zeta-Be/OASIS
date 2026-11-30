-- OASIS v2.0 — Dashboard, vista de un mercado: marca de parque fijo y tasa
--
-- Dudas del equipo de Chile (30-11-2026):
--   * No había cómo ver solo el parque fijo: en Chile son tres campañas
--     (ALTO-IMPACTO y REGIONES en ML, PARQUE-FIJO en MP) y no existía un
--     filtro que las juntara.
--   * Pidieron ver cada país también en USD.
--
-- fn_dashboard_mercado devuelve lo mismo que antes, más dos cosas:
--   1. Cada fila de `r` trae al FINAL un elemento 12: 1 = parque fijo
--      (campana_grupo = 'PARQUE FIJO', la misma regla de `pf` y de la portada),
--      0 = campaña. Los 11 anteriores no cambian de posición ni de valor.
--   2. `tasa`: la tasa vigente del mercado ({moneda, valor_por_usd,
--      vigente_desde}, de fn_dashboard_tasas, la misma de la portada y LATAM);
--      null si el mercado no tiene tasa.
--
-- La marca entra al GROUP BY (antes era bool_or): una campaña es parque fijo o
-- no lo es, así que el número de filas no cambia.
--
-- No toca el reparto, ni fn_dashboard_filas, ni la portada, ni LATAM, ni el
-- contrato con BI.
--
-- Después de aplicar: sql/dashboard_pruebas.sql

BEGIN;

CREATE OR REPLACE FUNCTION public.fn_dashboard_mercado(p_mercado text, p_anio int DEFAULT extract(year FROM current_date)::int)
RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_m  public.mercados;
    v    jsonb;
BEGIN
    PERFORM public.fn_dashboard_acceso();
    SELECT * INTO v_m FROM public.mercados WHERE codigo = upper(btrim(p_mercado));
    IF v_m.id IS NULL OR v_m.id NOT IN (SELECT public.fn_mis_mercados()) THEN
        RAISE EXCEPTION 'No tienes acceso al mercado %', p_mercado USING ERRCODE = '42501';
    END IF;

    WITH f AS MATERIALIZED (SELECT * FROM public.fn_dashboard_filas(ARRAY[v_m.id], p_anio)),
    g AS (
        SELECT f.mes, f.semana, f.proveedor, f.tipo_costo, f.formato, f.campana, f.sub_campana,
               f.bu, f.medio, f.ciudad, coalesce(f.parque_fijo, false) AS pf, sum(f.costo) AS costo
        FROM f
        GROUP BY 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11
    ),
    textos AS (
        SELECT x, (row_number() OVER (ORDER BY x) - 1)::int AS i
        FROM (SELECT DISTINCT unnest(ARRAY[proveedor, tipo_costo, formato, campana, sub_campana, bu, medio, ciudad]) AS x FROM g) d
    ),
    idx AS (SELECT jsonb_object_agg(x, i) AS j FROM textos)
    SELECT jsonb_build_object(
        'codigo', v_m.codigo, 'f', v_m.bandera, 'n', v_m.nombre, 'c', v_m.moneda,
        'anio', p_anio, 'corte', public.fn_dashboard_corte(v_m.id), 'ultima_carga', v_m.ultima_carga,
        'tasa', (SELECT jsonb_build_object('moneda', tc.moneda, 'valor_por_usd', tc.valor_por_usd,
                                           'vigente_desde', tc.vigente_desde)
                 FROM public.fn_dashboard_tasas() tc WHERE tc.mercado_id = v_m.id),
        't',  coalesce(round((SELECT sum(costo) FROM g), 2), 0),
        'pf', coalesce(round((SELECT sum(costo) FROM g WHERE pf), 2), 0),
        'ci', coalesce(round((SELECT sum(costo) FROM g WHERE NOT pf), 2), 0),
        'sp', (SELECT count(DISTINCT compra_id) FROM f),
        's',  coalesce((SELECT jsonb_agg(x ORDER BY i) FROM textos), '[]'::jsonb),
        'r',  coalesce((SELECT jsonb_agg(jsonb_build_array(
                  g.mes, g.semana, (idx.j ->> g.proveedor)::int, (idx.j ->> g.tipo_costo)::int,
                  (idx.j ->> g.formato)::int, (idx.j ->> g.campana)::int, (idx.j ->> g.sub_campana)::int,
                  round(g.costo, 2), (idx.j ->> g.bu)::int, (idx.j ->> g.medio)::int, (idx.j ->> g.ciudad)::int,
                  g.pf::int)
                  ORDER BY g.mes, g.semana)
              FROM g, idx), '[]'::jsonb))
    INTO v;
    RETURN v;
END;
$$;

COMMIT;
