-- ============================================================================
-- PROYECTO-DW · Ampliación de datos de prueba
-- ============================================================================
-- Agrega una estructura hospitalaria nueva y mucho movimiento asistencial:
--
--   * 12 hospitales nuevos ................ H009 .. H020
--   * 60 departamentos nuevos ............. D018 .. D077
--   * 120 unidades nuevas ................. U021 .. U140
--   * 150 médicos nuevos .................. M020 .. M169
--   * 8.000 pacientes nuevos + registro ... P20001 .. P28000
--   * 12.000 turnos nuevos ................ 20001 .. 32000
--   * 12.000 consultas nuevas
--   * 1 informe por turno nuevo
--
-- Los turnos se reparten entre los 30 días anteriores y los 30 siguientes para
-- que las agendas, el resumen y los reportes tengan actividad reciente. Se
-- usan todos los médicos (antiguos y nuevos) para que las cuentas existentes
-- también vean más movimiento.
--
-- El script es reejecutable: todos los INSERT usan ON CONFLICT DO NOTHING y
-- las series nuevas no pisan los códigos que ya existen. Se puede ejecutar
-- sobre la base creada con 01_schema.sql y, opcionalmente, después de
-- 04_datos_prueba_masivos.sql.
--
-- Ejecutar:
--   psql -U postgres -d sistema -v ON_ERROR_STOP=1 \
--     -f "database/Datos de Prueba/06_datos_ampliados.sql"
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- 0. Secuencia de informes
--    Se adelanta hasta el mayor numIn numérico existente para que los nuevos
--    informes no choquen con los que ya haya creado el trigger o la interfaz.
-- ----------------------------------------------------------------------------
CREATE SEQUENCE IF NOT EXISTS public.seq_num_informe
    AS bigint
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

SELECT setval(
    'public.seq_num_informe',
    GREATEST(
        COALESCE((
            SELECT max("numIn"::bigint)
            FROM public."Informe"
            WHERE "numIn" ~ '^[0-9]+$'
        ), 0),
        (
            SELECT CASE WHEN is_called THEN last_value ELSE 0 END
            FROM public.seq_num_informe
        )
    ),
    true
);

-- ----------------------------------------------------------------------------
-- 1. Hospitales nuevos
-- ----------------------------------------------------------------------------
CREATE TEMP TABLE tmp_nuevos_hospitales ON COMMIT DROP AS
SELECT i AS orden,
       'H' || lpad((8 + i)::text, 3, '0') AS codhos,
       (ARRAY[
           'Centro Médico Nacional Siglo XXI',
           'Hospital General de Zona Norte',
           'Hospital de Especialidades Pediátricas',
           'Hospital Regional de Alta Especialidad',
           'Instituto Cardiovascular del Valle',
           'Hospital Materno Infantil del Sur',
           'Hospital de Traumatología y Ortopedia',
           'Centro Oncológico Integral',
           'Hospital de Rehabilitación del Pacífico',
           'Hospital de Enfermedades Infecciosas',
           'Hospital del Adulto Mayor',
           'Clínica de Especialidades San Rafael'
       ])[i] AS nomhos
FROM generate_series(1, 12) AS g(i);

INSERT INTO public."Hospital" ("codHos", "nomHos")
SELECT codhos, nomhos
FROM tmp_nuevos_hospitales
ON CONFLICT ("codHos") DO NOTHING;

-- ----------------------------------------------------------------------------
-- 2. Departamentos: 5 por cada hospital nuevo
-- ----------------------------------------------------------------------------
CREATE TEMP TABLE tmp_nuevos_departamentos ON COMMIT DROP AS
WITH lista AS (
    SELECT ARRAY[
        'Cardiología', 'Neurología', 'Pediatría', 'Ginecología',
        'Traumatología', 'Psiquiatría', 'Dermatología', 'Cirugía General',
        'Oftalmología', 'Oncología', 'Neonatología', 'Geriatría',
        'Rehabilitación', 'Medicina Interna', 'Urología',
        'Gastroenterología', 'Neumología', 'Endocrinología', 'Nefrología',
        'Reumatología', 'Hematología', 'Infectología',
        'Otorrinolaringología', 'Alergología', 'Cirugía Plástica',
        'Anestesiología', 'Radiología', 'Patología', 'Medicina Familiar',
        'Odontología'
    ]::text[] AS nombres
)
SELECT l.nombres[1 + (((h.orden - 1) * 5 + d.i - 1) % 30)] AS nomdep,
       h.codhos,
       'D' || lpad((17 + (h.orden - 1) * 5 + d.i)::text, 3, '0') AS coddep,
       (h.orden - 1) * 5 + d.i AS orden
FROM tmp_nuevos_hospitales h
CROSS JOIN generate_series(1, 5) AS d(i)
CROSS JOIN lista l;

INSERT INTO public."Departamento" ("codDep", "nomDep", "codHos")
SELECT coddep, nomdep, codhos
FROM tmp_nuevos_departamentos
ON CONFLICT ("codDep") DO NOTHING;

-- ----------------------------------------------------------------------------
-- 3. Unidades: 2 por cada departamento nuevo
-- ----------------------------------------------------------------------------
CREATE TEMP TABLE tmp_nuevas_unidades ON COMMIT DROP AS
SELECT 'U' || lpad((20 + (d.orden - 1) * 2 + u.i)::text, 3, '0') AS coduni,
       'Unidad de ' || d.nomdep || ' ' || u.i AS nomuni,
       'Piso ' || (1 + ((d.orden - 1) % 5)) || ' · Ala ' ||
           CASE WHEN u.i = 1 THEN 'A' ELSE 'B' END || ' · ' || d.codhos AS ubiuni,
       d.coddep,
       d.nomdep,
       d.codhos,
       (d.orden - 1) * 2 + u.i AS orden
FROM tmp_nuevos_departamentos d
CROSS JOIN generate_series(1, 2) AS u(i);

INSERT INTO public."Unidad" ("codUni", "nomUni", "ubiUni", "codDep")
SELECT coduni, nomuni, ubiuni, coddep
FROM tmp_nuevas_unidades
ON CONFLICT ("codUni") DO NOTHING;

-- ----------------------------------------------------------------------------
-- 4. Médicos: uno por unidad y un segundo profesional en las primeras 30
--    unidades. Se respeta el trigger que limita a 10 médicos por unidad.
-- ----------------------------------------------------------------------------
CREATE TEMP TABLE tmp_nuevos_medicos ON COMMIT DROP AS
WITH listas AS (
    SELECT
        ARRAY[
            'Alejandro', 'Beatriz', 'Cecilia', 'Daniel', 'Eduardo', 'Fátima',
            'Gonzalo', 'Helena', 'Iván', 'Jimena', 'Kevin', 'Lorena',
            'Manuel', 'Nadia', 'Óscar', 'Patricia', 'Quetzal', 'Raquel',
            'Samuel', 'Teresa', 'Ulises', 'Valeria', 'Walter', 'Ximena',
            'Yolanda', 'Zacarías', 'Abril', 'Bruno', 'Caridad', 'Damián',
            'Estela', 'Fabián', 'Gloria', 'Héctor', 'Irene', 'Joaquín',
            'Karla', 'Leonardo', 'Mónica', 'Néstor'
        ]::text[] AS nombres,
        ARRAY[
            'Aguilar', 'Bautista', 'Cárdenas', 'Delgado', 'Escobar',
            'Fuentes', 'Galván', 'Herrera', 'Ibarra', 'Jiménez',
            'Kuri', 'Lozano', 'Márquez', 'Nava', 'Ochoa', 'Pineda',
            'Quiroz', 'Rosales', 'Serrano', 'Tapia', 'Urbina', 'Valdés',
            'Zamora', 'Arroyo', 'Bermúdez', 'Cortés', 'Domínguez',
            'Estrada', 'Fonseca', 'Guzmán', 'Hidalgo', 'Islas',
            'Juárez', 'Lara', 'Mejía', 'Núñez', 'Ortega', 'Ponce',
            'Rivas', 'Solís'
        ]::text[] AS apellidos
),
unidades AS (
    SELECT u.*, row_number() OVER (ORDER BY u.coduni) AS fila
    FROM tmp_nuevas_unidades u
),
base AS (
    SELECT 'M' || lpad((19 + u.fila)::text, 3, '0') AS codmed,
           l.nombres[1 + ((u.fila - 1) % 40)] || ' ' ||
               l.apellidos[1 + (((u.fila - 1) / 40) % 40)] AS nommed,
           u.nomdep AS espmed,
           'LIC-M' || lpad((19 + u.fila)::text, 3, '0') AS numlic,
           '+52 55 ' || lpad((10000000 + u.fila * 7919)::text, 8, '0') AS telmed,
           u.coduni,
           2 + (u.fila % 30) AS exp,
           'contacto.m' || lpad((19 + u.fila)::text, 3, '0') || '@hospital.test' AS datcon,
           'Av. Salud ' || (100 + u.fila) || ', Consultorio ' || (u.fila % 20 + 1) AS dirmed,
           'base' AS tipo
    FROM unidades u
    CROSS JOIN listas l
),
extra AS (
    SELECT 'M' || lpad((139 + u.fila)::text, 3, '0') AS codmed,
           l.nombres[1 + ((u.fila + 19) % 40)] || ' ' ||
               l.apellidos[1 + (((u.fila + 19) / 40) % 40)] AS nommed,
           u.nomdep AS espmed,
           'LIC-M' || lpad((139 + u.fila)::text, 3, '0') AS numlic,
           '+52 55 ' || lpad((20000000 + u.fila * 6151)::text, 8, '0') AS telmed,
           u.coduni,
           2 + ((u.fila + 7) % 30) AS exp,
           'contacto.m' || lpad((139 + u.fila)::text, 3, '0') || '@hospital.test' AS datcon,
           'Av. Salud ' || (200 + u.fila) || ', Consultorio ' || (u.fila % 20 + 1) AS dirmed,
           'extra' AS tipo
    FROM unidades u
    CROSS JOIN listas l
    WHERE u.fila <= 30
)
SELECT * FROM base
UNION ALL
SELECT * FROM extra;

INSERT INTO public."Medico"
    ("codMed", "nomMed", "espMed", "numLic", "telMed", "codUni",
     "exp", "datCon", "dirMed", username)
SELECT m.codmed, m.nommed, m.espmed, m.numlic, m.telmed, m.coduni,
       m.exp, m.datcon, m.dirmed, NULL
FROM tmp_nuevos_medicos m
WHERE (
    SELECT count(*)
    FROM public."Medico" x
    WHERE x."codUni" = m.coduni
) < CASE WHEN m.tipo = 'extra' THEN 9 ELSE 10 END
ON CONFLICT ("codMed") DO NOTHING;

-- ----------------------------------------------------------------------------
-- 5. Pacientes nuevos + registro de admisión
--    Se reparten entre todas las unidades (antiguas y nuevas). Los códigos
--    P20001..P28000 no chocan con la serie P0001..P9998 ya existente.
-- ----------------------------------------------------------------------------
WITH unidades_idx AS (
    SELECT "codUni",
           row_number() OVER (ORDER BY "codUni") - 1 AS idx,
           count(*) OVER () AS total
    FROM public."Unidad"
),
nums AS (
    SELECT generate_series(20001, 28000) AS i
),
generados AS (
    SELECT n.i,
           'P' || lpad(n.i::text, 5, '0') AS id,
           u."codUni",
           (ARRAY[
               'Ana', 'Luis', 'María', 'Javier', 'Laura', 'Diego', 'Sofía',
               'Mateo', 'Camila', 'Andrés', 'Valentina', 'Pablo', 'Isabella',
               'Santiago', 'Emma', 'Sebastián', 'Lucía', 'Emiliano',
               'Fernanda', 'Nicolás', 'Renata', 'Alejandro', 'Daniela',
               'Rodrigo', 'Paula', 'Ignacio', 'Gabriela', 'Tomás', 'Adriana',
               'Rafael', 'Elena', 'Martín', 'Carolina', 'Hugo', 'Verónica',
               'Esteban', 'Natalia', 'Cristian', 'Mariana', 'Alberto'
           ])[1 + (n.i % 40)] || ' ' ||
           (ARRAY[
               'García', 'Martínez', 'López', 'Hernández', 'González',
               'Pérez', 'Rodríguez', 'Sánchez', 'Ramírez', 'Torres',
               'Flores', 'Rivera', 'Gómez', 'Díaz', 'Reyes', 'Morales',
               'Cruz', 'Ortiz', 'Rojas', 'Vega', 'Salas', 'Castro',
               'Romero', 'Navarro', 'Paredes', 'Leal', 'Aguirre', 'Duarte',
               'Ferrer', 'Herrera', 'Núñez', 'Méndez', 'Silva', 'Cabrera',
               'Vargas', 'Molina', 'Benítez', 'Soto', 'Palacios', 'Contreras'
           ])[1 + ((n.i / 40) % 40)] || ' ' ||
           (ARRAY[
               'García', 'Martínez', 'López', 'Hernández', 'González',
               'Pérez', 'Rodríguez', 'Sánchez', 'Ramírez', 'Torres',
               'Flores', 'Rivera', 'Gómez', 'Díaz', 'Reyes', 'Morales',
               'Cruz', 'Ortiz', 'Rojas', 'Vega', 'Salas', 'Castro',
               'Romero', 'Navarro', 'Paredes', 'Leal', 'Aguirre', 'Duarte',
               'Ferrer', 'Herrera', 'Núñez', 'Méndez', 'Silva', 'Cabrera',
               'Vargas', 'Molina', 'Benítez', 'Soto', 'Palacios', 'Contreras'
           ])[1 + ((n.i / 1600) % 40)] AS nombre,
           (ARRAY[
               'Calle Principal', 'Avenida Central', 'Callejón San José',
               'Paseo de la Reforma', 'Avenida Libertador',
               'Calle Las Flores', 'Boulevard Norte', 'Calle Colón',
               'Avenida Universidad', 'Camino Real', 'Calle del Sol',
               'Avenida Los Pinos', 'Calle La Esperanza', 'Paseo del Río',
               'Calle San Martín', 'Avenida Independencia',
               'Calle Los Álamos', 'Boulevard del Valle',
               'Calle La Paz', 'Avenida Las Palmas'
           ])[1 + (n.i % 20)] || ' #' || (n.i % 300 + 1) AS direccion,
           (CURRENT_DATE - make_interval(
               years => 18 + (n.i % 68),
               months => n.i % 12,
               days => n.i % 28
           ))::date AS fecha_nacimiento,
           CURRENT_DATE - ((n.i * 7) % 365) AS fecha_admision,
           CASE
               WHEN n.i % 13 = 0 THEN 'Alta'
               WHEN n.i % 7 = 0 THEN 'Pendiente'
               WHEN n.i % 5 = 0 THEN 'Observación'
               ELSE 'Internado'
           END AS estado,
           u.total
    FROM nums n
    JOIN unidades_idx u ON u.idx = (n.i - 20001) % u.total
),
ins_registro AS (
    INSERT INTO public."Registro"
        ("estPac", "codUni", "numHisCli", "fecha_admision")
    SELECT g.estado, g."codUni", g.id, g.fecha_admision
    FROM generados g
    ON CONFLICT ("numHisCli") DO NOTHING
    RETURNING "numHisCli"
)
INSERT INTO public."Paciente" ("numHisCli", "nomPac", "dirPac", "fechaN")
SELECT g.id, g.nombre, g.direccion, g.fecha_nacimiento
FROM generados g
JOIN ins_registro r ON r."numHisCli" = g.id;

-- ----------------------------------------------------------------------------
-- 6. Turnos + consultas
--    Se usan todos los médicos (antiguos y nuevos) y se toma un paciente de la
--    serie nueva. La fecha va de -30 a +30 días y la hora de 08:00 a 17:30.
--    El estado se calcula según la fecha/hora para que ayer esté finalizado y
--    mañana pendiente/confirmado.
-- ----------------------------------------------------------------------------
CREATE TEMP TABLE tmp_nuevos_turnos ON COMMIT DROP AS
WITH medicos_idx AS (
    SELECT "codMed",
           "codUni",
           row_number() OVER (ORDER BY "codMed") - 1 AS idx,
           count(*) OVER () AS total
    FROM public."Medico"
),
nums AS (
    SELECT generate_series(20001, 32000) AS i
),
generados AS (
    SELECT n.i,
           m."codMed",
           m."codUni",
           (CURRENT_DATE + (((n.i - 20001) % 61) - 30))::date AS fecha,
           make_time(
               8 + ((((n.i - 20001) / 61) % 20) / 2),
               ((((n.i - 20001) / 61) % 20) % 2) * 30,
               0
           ) AS hora,
           'P' || lpad((20001 + ((n.i - 20001) * 37) % 8000)::text, 5, '0') AS paciente_id,
           n.i % 9 AS cantidad_atendida,
           CASE
               WHEN (CURRENT_DATE + (((n.i - 20001) % 61) - 30)) < CURRENT_DATE
                   THEN 'finalizado'
               WHEN (CURRENT_DATE + (((n.i - 20001) % 61) - 30)) = CURRENT_DATE
                    AND make_time(
                        8 + ((((n.i - 20001) / 61) % 20) / 2),
                        ((((n.i - 20001) / 61) % 20) % 2) * 30,
                        0
                    ) < CURRENT_TIME
                   THEN 'finalizado'
               WHEN (CURRENT_DATE + (((n.i - 20001) % 61) - 30)) = CURRENT_DATE
                   THEN 'confirmado'
               WHEN n.i % 3 = 0 THEN 'confirmado'
               ELSE 'pendiente'
           END AS estado_turno,
           'Turno generado automáticamente · ' || m."codUni" AS nota_clinica
    FROM nums n
    JOIN medicos_idx m ON m.idx = (n.i - 20001) % m.total
)
SELECT * FROM generados;

INSERT INTO public."Turno"
    ("numTur", "cantAtenTur", "estTur", "codUni", "codMed",
     "fecha", "hora", "nota_clinica")
SELECT t.i, t.cantidad_atendida, t.estado_turno, t."codUni", t."codMed",
       t.fecha, t.hora, t.nota_clinica
FROM tmp_nuevos_turnos t
ON CONFLICT ("numTur") DO NOTHING;

-- Se desactiva temporalmente el trigger del informe para que los informes
-- nuevos usen la fecha real del turno y no la fecha de carga.
DO $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM pg_trigger
        WHERE tgname = 'trg_actualizar_informe'
          AND tgrelid = 'public."Consulta"'::regclass
    ) THEN
        EXECUTE 'ALTER TABLE public."Consulta" DISABLE TRIGGER trg_actualizar_informe';
    END IF;
END $$;

INSERT INTO public."Consulta" ("numTur", "numHisCli", "atendido", "causa")
SELECT t.i,
       t.paciente_id,
       t.estado_turno = 'finalizado',
       CASE WHEN t.estado_turno = 'finalizado' THEN NULL ELSE 'OtrasCausas' END
FROM tmp_nuevos_turnos t
ON CONFLICT ("numTur", "numHisCli") DO NOTHING;

-- Un informe por turno nuevo. Se calcula con la fecha del turno para que los
-- reportes históricos muestren la actividad en el día correcto.
INSERT INTO public."Informe"
    ("numIn", "hora", "fecha", "pacAten", "pacAlt",
     "cantAdm", "total", "codUni", "numTur")
SELECT (nextval('public.seq_num_informe'))::text,
       t.hora::time with time zone,
       t.fecha,
       CASE WHEN c.atendido THEN 1 ELSE 0 END,
       CASE WHEN c.atendido AND r."estPac" = 'Alta' THEN 1 ELSE 0 END,
       (
           SELECT count(*)
           FROM public."Registro" rx
           WHERE rx."codUni" = t."codUni"
             AND rx."fecha_admision" = t.fecha
       ),
       (
           SELECT count(*)
           FROM public."Registro" rt
           WHERE rt."codUni" = t."codUni"
       ),
       t."codUni",
       t.i
FROM tmp_nuevos_turnos t
LEFT JOIN public."Consulta" c ON c."numTur" = t.i
LEFT JOIN public."Registro" r ON r."numHisCli" = c."numHisCli"
WHERE NOT EXISTS (
    SELECT 1 FROM public."Informe" i WHERE i."numTur" = t.i
)
ON CONFLICT ("numTur") DO NOTHING;

-- Vuelve a dejar el trigger activo.
DO $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM pg_trigger
        WHERE tgname = 'trg_actualizar_informe'
          AND tgrelid = 'public."Consulta"'::regclass
    ) THEN
        EXECUTE 'ALTER TABLE public."Consulta" ENABLE TRIGGER trg_actualizar_informe';
    END IF;
END $$;

COMMIT;

-- ----------------------------------------------------------------------------
-- Verificación rápida
-- ----------------------------------------------------------------------------
SELECT 'Hospitales nuevos' AS grupo, count(*) AS total
FROM public."Hospital"
WHERE "codHos" BETWEEN 'H009' AND 'H020'
UNION ALL
SELECT 'Departamentos nuevos', count(*)
FROM public."Departamento"
WHERE "codDep" BETWEEN 'D018' AND 'D077'
UNION ALL
SELECT 'Unidades nuevas', count(*)
FROM public."Unidad"
WHERE "codUni" BETWEEN 'U021' AND 'U140'
UNION ALL
SELECT 'Médicos nuevos', count(*)
FROM public."Medico"
WHERE "codMed" BETWEEN 'M020' AND 'M169'
UNION ALL
SELECT 'Pacientes nuevos', count(*)
FROM public."Paciente"
WHERE "numHisCli" ~ '^P2[0-9]{4}$'
  AND "numHisCli" BETWEEN 'P20001' AND 'P28000'
UNION ALL
SELECT 'Turnos nuevos', count(*)
FROM public."Turno"
WHERE "numTur" BETWEEN 20001 AND 32000
UNION ALL
SELECT 'Consultas nuevas', count(*)
FROM public."Consulta"
WHERE "numTur" BETWEEN 20001 AND 32000
UNION ALL
SELECT 'Informes nuevos', count(*)
FROM public."Informe"
WHERE "numTur" BETWEEN 20001 AND 32000;
