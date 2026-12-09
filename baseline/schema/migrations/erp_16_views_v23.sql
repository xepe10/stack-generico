-- =============================================================================
-- ANALYTICS (v2.3) – Gestión de personas. Todas con security_invoker: requieren
-- el módulo 'hr' (los agentes públicos nunca lo tienen). Porcentajes en escala 0-100.
-- =============================================================================

-- 23) Plantilla y organigrama: por sucursal, departamento y puesto, con plazas, vacantes y masa salarial
CREATE OR REPLACE VIEW analytics.v_hr_org_headcount
WITH (security_invoker = true) AS
WITH RECURSIVE dept_path AS (
    SELECT d.tenant_id, d.id, d.name::text AS ruta, 1 AS nivel
      FROM hr.departments d WHERE d.parent_department_id IS NULL
    UNION ALL
    SELECT d.tenant_id, d.id, p.ruta || ' > ' || d.name, p.nivel + 1
      FROM hr.departments d JOIN dept_path p ON p.tenant_id = d.tenant_id AND p.id = d.parent_department_id
), emp AS (
    SELECT e.tenant_id, e.id, e.department_id, e.position_id, e.employee_status,
           COALESCE(e.branch_id, p.branch_id, d.branch_id) AS branch_id,
           COALESCE(hr.monthly_equivalent(c.base_salary, c.pay_frequency, c.hourly_rate, e.weekly_hours), e.base_salary, 0) AS salario,
           COALESCE(c.incentive_bonus, 0) AS bonificacion,
           (p.salary_band_min IS NOT NULL AND COALESCE(c.base_salary, e.base_salary) < p.salary_band_min)
            OR (p.salary_band_max IS NOT NULL AND COALESCE(c.base_salary, e.base_salary) > p.salary_band_max) AS fuera_banda
      FROM hr.employees e
      LEFT JOIN hr.job_positions p ON p.tenant_id = e.tenant_id AND p.id = e.position_id
      LEFT JOIN hr.departments d   ON d.tenant_id = e.tenant_id AND d.id = e.department_id
      LEFT JOIN LATERAL (
            SELECT c.* FROM hr.employee_compensation c
             WHERE c.tenant_id = e.tenant_id AND c.employee_id = e.id AND c.valid_from <= CURRENT_DATE
               AND (c.valid_to IS NULL OR c.valid_to >= CURRENT_DATE)
             ORDER BY c.valid_from DESC LIMIT 1) c ON true
     WHERE e.employee_status <> 'terminated'
), slots AS (
    SELECT p.tenant_id, p.department_id, p.id AS position_id, COALESCE(p.branch_id, d.branch_id) AS branch_id
      FROM hr.job_positions p JOIN hr.departments d ON d.tenant_id = p.tenant_id AND d.id = p.department_id
     WHERE p.status <> 'archived'
    UNION
    SELECT tenant_id, department_id, position_id, branch_id FROM emp
)
SELECT s.tenant_id,
       b.name                                  AS sucursal,
       d.code                                  AS codigo_departamento,
       d.name                                  AS departamento,
       dp.ruta                                 AS ruta_departamento,
       dp.nivel                                AS nivel_departamento,
       jefe.full_name                          AS jefe_departamento,
       p.code                                  AS codigo_puesto,
       p.title                                 AS puesto,
       p.hierarchy_level                       AS nivel_jerarquico,
       sup.title                               AS reporta_a_puesto,
       CASE WHEN p.id IS NOT NULL AND s.branch_id IS NOT DISTINCT FROM COALESCE(p.branch_id, d.branch_id)
            THEN p.headcount_planned END       AS plazas_autorizadas,
       count(e.id) FILTER (WHERE e.employee_status = 'active')    AS activos,
       count(e.id) FILTER (WHERE e.employee_status = 'suspended') AS suspendidos,
       count(e.id) FILTER (WHERE e.employee_status = 'on_leave')  AS de_licencia,
       count(e.id)                             AS plantilla_total,
       CASE WHEN p.id IS NOT NULL AND s.branch_id IS NOT DISTINCT FROM COALESCE(p.branch_id, d.branch_id)
            THEN GREATEST(p.headcount_planned - (SELECT count(*) FROM emp x WHERE x.tenant_id = p.tenant_id AND x.position_id = p.id), 0)
       END                                     AS vacantes,
       COALESCE(sum(e.salario), 0)             AS masa_salarial_mensual,
       COALESCE(sum(e.bonificacion), 0)        AS bonificacion_incentivo_mensual,
       COALESCE(sum(e.salario + e.bonificacion), 0) AS masa_salarial_total_mensual,
       round(avg(e.salario), 2)                AS salario_promedio,
       p.salary_band_min                       AS banda_minima,
       p.salary_band_max                       AS banda_maxima,
       count(e.id) FILTER (WHERE e.fuera_banda) AS fuera_de_banda
  FROM slots s
  LEFT JOIN hr.departments d   ON d.tenant_id = s.tenant_id AND d.id = s.department_id
  LEFT JOIN dept_path dp       ON dp.tenant_id = s.tenant_id AND dp.id = s.department_id
  LEFT JOIN hr.employees jefe  ON jefe.tenant_id = d.tenant_id AND jefe.id = d.head_employee_id
  LEFT JOIN hr.job_positions p ON p.tenant_id = s.tenant_id AND p.id = s.position_id
  LEFT JOIN hr.job_positions sup ON sup.tenant_id = p.tenant_id AND sup.id = p.reports_to_position_id
  LEFT JOIN platform.branches b ON b.tenant_id = s.tenant_id AND b.id = s.branch_id
  LEFT JOIN emp e ON e.tenant_id = s.tenant_id AND e.department_id IS NOT DISTINCT FROM s.department_id
                 AND e.position_id IS NOT DISTINCT FROM s.position_id AND e.branch_id IS NOT DISTINCT FROM s.branch_id
 GROUP BY s.tenant_id, s.branch_id, b.name, d.id, d.code, d.name, dp.ruta, dp.nivel, jefe.full_name,
          p.id, p.code, p.title, p.hierarchy_level, sup.title, p.headcount_planned, p.branch_id, d.branch_id, p.salary_band_min, p.salary_band_max, p.tenant_id;

-- 24) Vacaciones, permisos, ausencias, suspensiones y puntualidad por colaborador y mes.
--     Días de ausencia: días laborables (lunes a sábado) dentro de cada mes; ausencias por horas cuentan horas/8.
--     Llegada tarde: primera entrada del día después de la hora programada + tolerancia de la plantilla de turno
--     (5 min por defecto); sin turno programado se usa la diferencia del biométrico.
CREATE OR REPLACE VIEW analytics.v_hr_leave_and_attendance_summary
WITH (security_invoker = true) AS
WITH leave_days AS (
    SELECT r.tenant_id, r.employee_id, date_trunc('month', d)::date AS mes, lt.category,
           CASE WHEN r.hours_count IS NOT NULL THEN r.days_count ELSE 1 END AS dias, r.hours_count, d::date AS dia
      FROM hr.leave_requests r
      JOIN hr.leave_types lt ON lt.tenant_id = r.tenant_id AND lt.id = r.leave_type_id
      CROSS JOIN LATERAL generate_series(r.date_from, r.date_to, interval '1 day') d
     WHERE r.status = 'approved' AND extract(isodow FROM d) <> 7
), first_in AS (
    SELECT DISTINCT ON (p.tenant_id, p.employee_id, p.work_date)
           p.tenant_id, p.employee_id, p.work_date, p.punch_at, p.diff_minutes
      FROM hr.attendance_punches p
     WHERE p.punch_type = 'entrada' AND p.employee_id IS NOT NULL
     ORDER BY p.tenant_id, p.employee_id, p.work_date, p.punch_at
), sched AS (
    SELECT DISTINCT ON (s.tenant_id, s.employee_id, s.work_date)
           s.tenant_id, s.employee_id, s.work_date, s.planned_start, COALESCE(t.late_tolerance_minutes, 5) AS tolerancia
      FROM hr.shift_schedules s
      LEFT JOIN hr.shift_templates t ON t.tenant_id = s.tenant_id AND t.id = s.shift_template_id
     WHERE s.status <> 'cancelled'
     ORDER BY s.tenant_id, s.employee_id, s.work_date, s.planned_start
), att AS (
    SELECT COALESCE(f.tenant_id, s.tenant_id) AS tenant_id, COALESCE(f.employee_id, s.employee_id) AS employee_id,
           COALESCE(f.work_date, s.work_date) AS work_date, s.planned_start IS NOT NULL AS programado, f.punch_at IS NOT NULL AS marco,
           CASE WHEN f.punch_at IS NULL THEN 0
                WHEN s.planned_start IS NOT NULL THEN GREATEST(0, floor(extract(epoch FROM f.punch_at - s.planned_start) / 60))
                ELSE GREATEST(0, -COALESCE(f.diff_minutes, 0)) END AS minutos_tarde,
           COALESCE(s.tolerancia, 5) AS tolerancia
      FROM first_in f
      FULL JOIN sched s ON s.tenant_id = f.tenant_id AND s.employee_id = f.employee_id AND s.work_date = f.work_date
), months AS (
    SELECT tenant_id, employee_id, mes FROM leave_days
    UNION SELECT tenant_id, employee_id, date_trunc('month', work_date)::date FROM att
), lv AS (
    SELECT tenant_id, employee_id, mes,
           sum(dias) FILTER (WHERE category = 'vacaciones')               AS dias_vacaciones,
           sum(dias) FILTER (WHERE category = 'permiso_con_goce')         AS dias_permiso_con_goce,
           sum(dias) FILTER (WHERE category = 'permiso_sin_goce')         AS dias_permiso_sin_goce,
           sum(dias) FILTER (WHERE category = 'incapacidad_igss')         AS dias_incapacidad_igss,
           sum(dias) FILTER (WHERE category IN ('maternidad','paternidad','duelo','otro')) AS dias_licencias,
           sum(dias) FILTER (WHERE category = 'suspension_disciplinaria') AS dias_suspension,
           sum(dias) FILTER (WHERE category = 'ausencia_injustificada')   AS dias_ausencia_injustificada,
           sum(hours_count)                                               AS horas_permiso
      FROM leave_days GROUP BY 1, 2, 3
), at AS (
    SELECT a.tenant_id, a.employee_id, date_trunc('month', a.work_date)::date AS mes,
           count(*) FILTER (WHERE a.programado)                                   AS turnos_programados,
           count(*) FILTER (WHERE a.marco)                                        AS dias_con_marca,
           count(*) FILTER (WHERE a.marco AND a.minutos_tarde > a.tolerancia)     AS llegadas_tarde,
           COALESCE(sum(a.minutos_tarde) FILTER (WHERE a.minutos_tarde > a.tolerancia), 0) AS minutos_tarde,
           count(*) FILTER (WHERE a.programado AND NOT a.marco AND NOT EXISTS (
                 SELECT 1 FROM leave_days l WHERE l.tenant_id = a.tenant_id AND l.employee_id = a.employee_id AND l.dia = a.work_date)) AS faltas_sin_marca_ni_permiso
      FROM att a GROUP BY 1, 2, 3
)
SELECT m.tenant_id, m.employee_id, e.full_name AS colaborador, d.name AS departamento, m.mes,
       COALESCE(at.turnos_programados, 0)          AS turnos_programados,
       COALESCE(at.dias_con_marca, 0)              AS dias_con_marca,
       COALESCE(at.llegadas_tarde, 0)              AS llegadas_tarde,
       COALESCE(at.minutos_tarde, 0)               AS minutos_tarde,
       COALESCE(at.faltas_sin_marca_ni_permiso, 0) AS faltas_sin_marca_ni_permiso,
       COALESCE(lv.dias_vacaciones, 0)             AS dias_vacaciones,
       COALESCE(lv.dias_permiso_con_goce, 0)       AS dias_permiso_con_goce,
       COALESCE(lv.dias_permiso_sin_goce, 0)       AS dias_permiso_sin_goce,
       COALESCE(lv.dias_incapacidad_igss, 0)       AS dias_incapacidad_igss,
       COALESCE(lv.dias_licencias, 0)              AS dias_licencias,
       COALESCE(lv.dias_suspension, 0)             AS dias_suspension,
       COALESCE(lv.dias_ausencia_injustificada, 0) AS dias_ausencia_injustificada,
       COALESCE(lv.horas_permiso, 0)               AS horas_permiso,
       (SELECT COALESCE(sum(vb.days_available), 0) FROM hr.vacation_balances vb
         WHERE vb.tenant_id = m.tenant_id AND vb.employee_id = m.employee_id AND vb.status = 'open') AS saldo_vacaciones_actual
  FROM months m
  JOIN hr.employees e     ON e.tenant_id = m.tenant_id AND e.id = m.employee_id
  LEFT JOIN hr.departments d ON d.tenant_id = e.tenant_id AND d.id = e.department_id
  LEFT JOIN lv ON lv.tenant_id = m.tenant_id AND lv.employee_id = m.employee_id AND lv.mes = m.mes
  LEFT JOIN at ON at.tenant_id = m.tenant_id AND at.employee_id = m.employee_id AND at.mes = m.mes;

-- 25) Resultados de desempeño por ciclo, departamento y colaborador.
--     Puntaje final = evaluación del jefe; si no hay, el promedio de las evaluaciones enviadas (360).
CREATE OR REPLACE VIEW analytics.v_hr_performance_summary
WITH (security_invoker = true) AS
WITH rv AS (
    SELECT r.tenant_id, r.cycle_id, r.employee_id,
           count(*) FILTER (WHERE r.status IN ('submitted','acknowledged'))                                AS evaluaciones_enviadas,
           count(*) FILTER (WHERE r.status = 'draft')                                                      AS evaluaciones_pendientes,
           round(avg(r.score_pct) FILTER (WHERE r.status IN ('submitted','acknowledged') AND r.evaluator_role = 'manager'), 2)     AS puntaje_jefe,
           round(avg(r.score_pct) FILTER (WHERE r.status IN ('submitted','acknowledged') AND r.evaluator_role = 'self'), 2)        AS puntaje_autoevaluacion,
           round(avg(r.score_pct) FILTER (WHERE r.status IN ('submitted','acknowledged') AND r.evaluator_role = 'peer'), 2)        AS puntaje_pares,
           round(avg(r.score_pct) FILTER (WHERE r.status IN ('submitted','acknowledged') AND r.evaluator_role = 'subordinate'), 2) AS puntaje_subordinados,
           round(avg(r.score_pct) FILTER (WHERE r.status IN ('submitted','acknowledged')), 2)              AS puntaje_promedio,
           bool_and(r.status = 'acknowledged') FILTER (WHERE r.evaluator_role = 'manager' AND r.status <> 'cancelled') AS acuse_del_colaborador
      FROM hr.performance_reviews r
     WHERE r.status <> 'cancelled'
     GROUP BY r.tenant_id, r.cycle_id, r.employee_id
), fin AS (
    SELECT rv.*, COALESCE(rv.puntaje_jefe, rv.puntaje_promedio) AS puntaje_final FROM rv
)
SELECT f.tenant_id, c.code AS ciclo, c.name AS ciclo_nombre, c.period_start, c.period_end, t.name AS formato, t.template_type AS tipo_formato,
       d.name AS departamento, f.employee_id, e.full_name AS colaborador, p.title AS puesto,
       f.evaluaciones_enviadas, f.evaluaciones_pendientes,
       f.puntaje_jefe, f.puntaje_autoevaluacion, f.puntaje_pares, f.puntaje_subordinados, f.puntaje_final,
       round(t.scale_min + (t.scale_max - t.scale_min) * f.puntaje_final / 100, 2) AS puntaje_final_escala,
       (SELECT lvl->>'label' FROM jsonb_array_elements(t.rating_levels) lvl
         WHERE (lvl->>'min')::numeric <= f.puntaje_final ORDER BY (lvl->>'min')::numeric DESC LIMIT 1) AS calificacion_final,
       f.puntaje_autoevaluacion - f.puntaje_jefe AS brecha_auto_vs_jefe,
       round(avg(f.puntaje_final) OVER (PARTITION BY f.tenant_id, f.cycle_id, e.department_id), 2) AS promedio_departamento,
       CASE WHEN f.puntaje_final IS NOT NULL THEN
            rank() OVER (PARTITION BY f.tenant_id, f.cycle_id, e.department_id ORDER BY f.puntaje_final DESC NULLS LAST) END AS posicion_en_departamento,
       COALESCE(f.acuse_del_colaborador, false) AS acuse_del_colaborador
  FROM fin f
  JOIN hr.performance_cycles c ON c.tenant_id = f.tenant_id AND c.id = f.cycle_id
  JOIN hr.eval_templates t     ON t.tenant_id = c.tenant_id AND t.id = c.template_id
  JOIN hr.employees e          ON e.tenant_id = f.tenant_id AND e.id = f.employee_id
  LEFT JOIN hr.departments d   ON d.tenant_id = e.tenant_id AND d.id = e.department_id
  LEFT JOIN hr.job_positions p ON p.tenant_id = e.tenant_id AND p.id = e.position_id;

-- 26) Resultados de clima por encuesta, dimensión, pregunta y departamento (más el total de la encuesta).
--     Anonimato: un grupo (departamento o total) solo aparece si tiene al menos min_group_size respuestas
--     enviadas; las respuestas abiertas solo se cuentan (su texto no se expone en la vista).
--     Puntaje 0-100: likert (valor-1)×25 (invertido si la pregunta es inversa); NPS = % promotores − % detractores.
CREATE OR REPLACE VIEW analytics.v_hr_climate_results
WITH (security_invoker = true) AS
WITH resp AS (
    SELECT r.tenant_id, r.survey_id, r.id AS response_id, r.department_id
      FROM hr.climate_responses r WHERE r.status = 'submitted'
), seg AS (           -- cada respuesta cuenta en su departamento y en el total
    SELECT tenant_id, survey_id, response_id, department_id, false AS es_total FROM resp
    UNION ALL
    SELECT tenant_id, survey_id, response_id, NULL, true FROM resp
), seg_size AS (
    SELECT tenant_id, survey_id, department_id, es_total, count(*) AS encuestados_grupo
      FROM seg GROUP BY 1, 2, 3, 4
), ans AS (
    SELECT s.tenant_id, s.survey_id, s.department_id, s.es_total, s.response_id,
           q.id AS question_id, q.code AS codigo_pregunta, q.question_text, q.response_type, q.dimension_id, q.sort_order,
           a.option_id, o.label AS opcion, a.numeric_value, a.text_value,
           CASE WHEN q.response_type = 'likert_1_5' THEN
                     CASE WHEN q.is_reverse_scored THEN (5 - a.numeric_value) * 25 ELSE (a.numeric_value - 1) * 25 END END AS puntaje
      FROM seg s
      JOIN hr.climate_response_answers a ON a.tenant_id = s.tenant_id AND a.response_id = s.response_id
      JOIN hr.climate_questions q        ON q.tenant_id = a.tenant_id AND q.id = a.question_id
      LEFT JOIN hr.climate_question_options o ON o.tenant_id = a.tenant_id AND o.id = a.option_id
), q_rows AS (
    SELECT tenant_id, survey_id, department_id, es_total, dimension_id, question_id, codigo_pregunta, question_text, response_type, sort_order,
           count(DISTINCT response_id)                                                      AS encuestados,
           round(avg(numeric_value), 2)                                                     AS promedio_valor,
           round(avg(puntaje), 2)                                                           AS puntaje_0_100,
           CASE WHEN response_type = 'likert_1_5' THEN
                round(100.0 * count(DISTINCT response_id) FILTER (WHERE puntaje >= 75) / NULLIF(count(DISTINCT response_id), 0), 2) END AS favorables_pct,
           CASE WHEN response_type = 'nps_0_10' THEN
                round(100.0 * (count(*) FILTER (WHERE numeric_value >= 9) - count(*) FILTER (WHERE numeric_value <= 6)) / count(*), 2) END AS nps,
           CASE WHEN response_type IN ('single_choice','multi_choice') THEN
                (SELECT jsonb_object_agg(x.opcion, x.n) FROM (
                    SELECT a2.opcion, count(*) AS n FROM ans a2
                     WHERE a2.tenant_id = ans.tenant_id AND a2.survey_id = ans.survey_id AND a2.question_id = ans.question_id
                       AND a2.es_total = ans.es_total AND a2.department_id IS NOT DISTINCT FROM ans.department_id
                     GROUP BY a2.opcion) x) END                                             AS distribucion_opciones,
           count(text_value)                                                                AS respuestas_abiertas
      FROM ans
     GROUP BY tenant_id, survey_id, department_id, es_total, dimension_id, question_id, codigo_pregunta, question_text, response_type, sort_order
), d_rows AS (
    SELECT tenant_id, survey_id, department_id, es_total, dimension_id,
           count(DISTINCT response_id) AS encuestados, round(avg(numeric_value), 2) AS promedio_valor, round(avg(puntaje), 2) AS puntaje_0_100,
           round(100.0 * count(*) FILTER (WHERE puntaje >= 75) / NULLIF(count(puntaje), 0), 2) AS favorables_pct
      FROM ans WHERE response_type = 'likert_1_5' AND dimension_id IS NOT NULL
     GROUP BY tenant_id, survey_id, department_id, es_total, dimension_id
), all_rows AS (
    SELECT 'pregunta'::text AS nivel, tenant_id, survey_id, department_id, es_total, dimension_id, question_id, codigo_pregunta, question_text,
           response_type, sort_order, encuestados, promedio_valor, puntaje_0_100, favorables_pct, nps, distribucion_opciones, respuestas_abiertas
      FROM q_rows
    UNION ALL
    SELECT 'dimension', tenant_id, survey_id, department_id, es_total, dimension_id, NULL, NULL, NULL,
           'likert_1_5', 0, encuestados, promedio_valor, puntaje_0_100, favorables_pct, NULL, NULL, NULL
      FROM d_rows
)
SELECT r.tenant_id, sv.code AS encuesta, sv.name AS encuesta_nombre, sv.is_anonymous AS anonima, sv.min_group_size AS umbral_anonimato,
       r.nivel,
       CASE WHEN r.es_total THEN 'TOTAL' ELSE COALESCE(dep.name, 'Sin departamento') END AS segmento,
       r.department_id,
       dim.code AS codigo_dimension, dim.name AS dimension,
       r.codigo_pregunta, r.question_text AS pregunta, r.response_type AS tipo_respuesta,
       ss.encuestados_grupo, r.encuestados,
       r.promedio_valor, r.puntaje_0_100, r.favorables_pct, r.nps, r.distribucion_opciones, r.respuestas_abiertas
  FROM all_rows r
  JOIN hr.climate_surveys sv ON sv.tenant_id = r.tenant_id AND sv.id = r.survey_id
  JOIN seg_size ss ON ss.tenant_id = r.tenant_id AND ss.survey_id = r.survey_id AND ss.es_total = r.es_total
                  AND ss.department_id IS NOT DISTINCT FROM r.department_id
  LEFT JOIN hr.departments dep ON dep.tenant_id = r.tenant_id AND dep.id = r.department_id
  LEFT JOIN hr.climate_dimensions dim ON dim.tenant_id = r.tenant_id AND dim.id = r.dimension_id
 WHERE ss.encuestados_grupo >= sv.min_group_size;
