package com.hospital.service;

import com.hospital.dto.request.GuardarDepartamentoRequest;
import com.hospital.dto.request.GuardarHospitalRequest;
import com.hospital.dto.request.GuardarUnidadRequest;
import com.hospital.dto.response.DepartamentoEstructuraResponse;
import com.hospital.dto.response.EstructuraResponse;
import com.hospital.dto.response.HospitalEstructuraResponse;
import com.hospital.dto.response.UnidadEstructuraResponse;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import org.springframework.dao.DataAccessException;
import org.springframework.dao.EmptyResultDataAccessException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** Catálogo administrativo de hospitales, departamentos y unidades. */
@Service
public class EstructuraService {

    private static final String TABLA_HOSPITAL = "Hospital";
    private static final String TABLA_DEPARTAMENTO = "Departamento";
    private static final String TABLA_UNIDAD = "Unidad";

    private final JdbcTemplate jdbc;

    public EstructuraService(JdbcTemplate jdbcTemplate) {
        this.jdbc = jdbcTemplate;
    }

    @Transactional(readOnly = true)
    public EstructuraResponse listar(String username, String role) {
        verificarAdmin(username, role);

        List<HospitalEstructuraResponse> hospitales = jdbc.queryForList("""
                SELECT h."codHos" AS codigo, h."nomHos" AS nombre,
                       (SELECT count(*) FROM public."Departamento" d
                         WHERE d."codHos" = h."codHos") AS departamentos,
                       (SELECT count(*) FROM public."Unidad" u
                         JOIN public."Departamento" d ON d."codDep" = u."codDep"
                         WHERE d."codHos" = h."codHos") AS unidades
                FROM public."Hospital" h
                ORDER BY h."nomHos"
                """).stream()
                .map(f -> new HospitalEstructuraResponse(
                        texto(f.get("codigo")),
                        texto(f.get("nombre")),
                        numero(f.get("departamentos")),
                        numero(f.get("unidades"))))
                .toList();

        List<DepartamentoEstructuraResponse> departamentos = jdbc.queryForList("""
                SELECT d."codDep" AS codigo, d."nomDep" AS nombre,
                       d."codHos" AS codigo_hospital, h."nomHos" AS nombre_hospital,
                       (SELECT count(*) FROM public."Unidad" u
                         WHERE u."codDep" = d."codDep") AS unidades
                FROM public."Departamento" d
                JOIN public."Hospital" h ON h."codHos" = d."codHos"
                ORDER BY h."nomHos", d."nomDep"
                """).stream()
                .map(f -> new DepartamentoEstructuraResponse(
                        texto(f.get("codigo")),
                        texto(f.get("nombre")),
                        texto(f.get("codigo_hospital")),
                        texto(f.get("nombre_hospital")),
                        numero(f.get("unidades"))))
                .toList();

        List<UnidadEstructuraResponse> unidades = jdbc.queryForList("""
                SELECT u."codUni" AS codigo, u."nomUni" AS nombre,
                       u."ubiUni" AS ubicacion,
                       u."codDep" AS codigo_departamento, d."nomDep" AS nombre_departamento,
                       d."codHos" AS codigo_hospital, h."nomHos" AS nombre_hospital,
                       (SELECT count(*) FROM public."Medico" m
                         WHERE m."codUni" = u."codUni") AS profesionales,
                       (SELECT count(*) FROM public."Turno" t
                         WHERE t."codUni" = u."codUni") AS turnos
                FROM public."Unidad" u
                JOIN public."Departamento" d ON d."codDep" = u."codDep"
                JOIN public."Hospital" h ON h."codHos" = d."codHos"
                ORDER BY h."nomHos", d."nomDep", u."nomUni"
                """).stream()
                .map(f -> new UnidadEstructuraResponse(
                        texto(f.get("codigo")),
                        texto(f.get("nombre")),
                        texto(f.get("ubicacion")),
                        texto(f.get("codigo_departamento")),
                        texto(f.get("nombre_departamento")),
                        texto(f.get("codigo_hospital")),
                        texto(f.get("nombre_hospital")),
                        numero(f.get("profesionales")),
                        numero(f.get("turnos"))))
                .toList();

        return new EstructuraResponse(hospitales, departamentos, unidades);
    }

    /** Conteo de registros que desaparecerían al eliminar una entidad. */
    @Transactional(readOnly = true)
    public Map<String, Object> impacto(String username, String role, String tipo, String codigo) {
        verificarAdmin(username, role);
        String codigoLimpio = texto(codigo);
        if (codigoLimpio.isEmpty()) {
            throw new IllegalArgumentException("Falta el código de la entidad.");
        }

        String tabla = tablaDe(tipo);
        String columna = columnaDe(tipo);
        validarExistencia(tabla, columna, codigoLimpio, nombreTipo(tipo));

        Map<String, Object> resultado = new LinkedHashMap<>();
        resultado.put("tipo", tipo);
        resultado.put("codigo", codigoLimpio);
        resultado.put("nombre", nombreDe(tabla, columna, columnaNombre(tabla), codigoLimpio));

        String filtro;
        switch (tipo) {
            // Los text blocks eliminan los espacios al final de la línea, así
            // que el filtro empieza con un espacio para separarlo de WHERE.
            case "hospital" -> filtro = " d.\"codHos\" = ?";
            case "departamento" -> filtro = " u.\"codDep\" = ?";
            case "unidad" -> filtro = " u.\"codUni\" = ?";
            default -> throw new IllegalArgumentException("Tipo de entidad no válido.");
        }

        resultado.put("departamentos", "hospital".equals(tipo)
                ? count("SELECT count(*) FROM public.\"Departamento\" WHERE \"codHos\" = ?", codigoLimpio)
                : 0);
        resultado.put("unidades", "unidad".equals(tipo) ? 0 : count("""
                SELECT count(*) FROM public."Unidad" u
                JOIN public."Departamento" d ON d."codDep" = u."codDep"
                WHERE """ + filtro, codigoLimpio));
        resultado.put("medicos", count("""
                SELECT count(*) FROM public."Medico" m
                JOIN public."Unidad" u ON u."codUni" = m."codUni"
                JOIN public."Departamento" d ON d."codDep" = u."codDep"
                WHERE """ + filtro, codigoLimpio));
        resultado.put("turnos", count("""
                SELECT count(*) FROM public."Turno" t
                JOIN public."Unidad" u ON u."codUni" = t."codUni"
                JOIN public."Departamento" d ON d."codDep" = u."codDep"
                WHERE """ + filtro, codigoLimpio));
        resultado.put("pacientes", count("""
                SELECT count(*) FROM public."Registro" r
                JOIN public."Unidad" u ON u."codUni" = r."codUni"
                JOIN public."Departamento" d ON d."codDep" = u."codDep"
                WHERE """ + filtro, codigoLimpio));
        resultado.put("consultas", count("""
                SELECT count(*) FROM public."Consulta" c
                JOIN public."Registro" r ON r."numHisCli" = c."numHisCli"
                JOIN public."Unidad" u ON u."codUni" = r."codUni"
                JOIN public."Departamento" d ON d."codDep" = u."codDep"
                WHERE """ + filtro, codigoLimpio));
        resultado.put("informes", count("""
                SELECT count(*) FROM public."Informe" i
                JOIN public."Unidad" u ON u."codUni" = i."codUni"
                JOIN public."Departamento" d ON d."codDep" = u."codDep"
                WHERE """ + filtro, codigoLimpio));
        return resultado;
    }

    @Transactional
    public Map<String, Object> crearHospital(String username, String role, GuardarHospitalRequest body) {
        verificarAdmin(username, role);
        String codigo = codigo(body == null ? null : body.codigo(), "hospital", 10);
        String nombre = nombre(body == null ? null : body.nombre(), "hospital", 50);
        validarCodigoLibre(TABLA_HOSPITAL, "codHos", codigo, null, "Ya existe un hospital con ese código.");
        return respuesta("hospital", llamarFuncion(
                "SELECT * FROM public.insertarHospital(?, ?)", codigo, nombre));
    }

    @Transactional
    public Map<String, Object> editarHospital(String username, String role, String codigoActual,
            GuardarHospitalRequest body) {
        verificarAdmin(username, role);
        String actual = codigo(codigoActual, "hospital", 10);
        String codigo = codigo(body == null ? null : body.codigo(), "hospital", 10);
        String nombre = nombre(body == null ? null : body.nombre(), "hospital", 50);
        validarExistencia(TABLA_HOSPITAL, "codHos", actual, "hospital");
        validarCodigoLibre(TABLA_HOSPITAL, "codHos", codigo, actual, "Ya existe un hospital con ese código.");
        return respuesta("hospital", llamarFuncion(
                "SELECT * FROM public.modificarHospital(?, ?, ?)", actual, codigo, nombre));
    }

    @Transactional
    public Map<String, Object> crearDepartamento(String username, String role,
            GuardarDepartamentoRequest body) {
        verificarAdmin(username, role);
        String codigo = codigo(body == null ? null : body.codigo(), "departamento", 10);
        String nombre = nombre(body == null ? null : body.nombre(), "departamento", 50);
        String codHos = codigo(body == null ? null : body.codigoHospital(), "hospital", 10);
        validarExistencia(TABLA_HOSPITAL, "codHos", codHos, "hospital");
        validarCodigoLibre(TABLA_DEPARTAMENTO, "codDep", codigo, null,
                "Ya existe un departamento con ese código.");
        return respuesta("departamento", llamarFuncion(
                "SELECT * FROM public.insertarDepartamento(?, ?, ?)", codigo, nombre, codHos));
    }

    @Transactional
    public Map<String, Object> editarDepartamento(String username, String role, String codigoActual,
            GuardarDepartamentoRequest body) {
        verificarAdmin(username, role);
        String actual = codigo(codigoActual, "departamento", 10);
        String codigo = codigo(body == null ? null : body.codigo(), "departamento", 10);
        String nombre = nombre(body == null ? null : body.nombre(), "departamento", 50);
        String codHos = codigo(body == null ? null : body.codigoHospital(), "hospital", 10);
        validarExistencia(TABLA_DEPARTAMENTO, "codDep", actual, "departamento");
        validarExistencia(TABLA_HOSPITAL, "codHos", codHos, "hospital");
        validarCodigoLibre(TABLA_DEPARTAMENTO, "codDep", codigo, actual,
                "Ya existe un departamento con ese código.");
        return respuesta("departamento", llamarFuncion(
                "SELECT * FROM public.modificarDepartamento(?, ?, ?, ?)",
                actual, codigo, nombre, codHos));
    }

    @Transactional
    public Map<String, Object> crearUnidad(String username, String role, GuardarUnidadRequest body) {
        verificarAdmin(username, role);
        String codigo = codigo(body == null ? null : body.codigo(), "unidad", 10);
        String nombre = nombre(body == null ? null : body.nombre(), "unidad", 50);
        String ubicacion = nombre(body == null ? null : body.ubicacion(), "ubicación", 100);
        String codDep = codigo(body == null ? null : body.codigoDepartamento(), "departamento", 10);
        validarExistencia(TABLA_DEPARTAMENTO, "codDep", codDep, "departamento");
        validarCodigoLibre(TABLA_UNIDAD, "codUni", codigo, null, "Ya existe una unidad con ese código.");
        return respuesta("unidad", llamarFuncion(
                "SELECT * FROM public.insertarUnidad(?, ?, ?, ?)",
                codigo, nombre, ubicacion, codDep));
    }

    @Transactional
    public Map<String, Object> editarUnidad(String username, String role, String codigoActual,
            GuardarUnidadRequest body) {
        verificarAdmin(username, role);
        String actual = codigo(codigoActual, "unidad", 10);
        String codigo = codigo(body == null ? null : body.codigo(), "unidad", 10);
        String nombre = nombre(body == null ? null : body.nombre(), "unidad", 50);
        String ubicacion = nombre(body == null ? null : body.ubicacion(), "ubicación", 100);
        String codDep = codigo(body == null ? null : body.codigoDepartamento(), "departamento", 10);
        validarExistencia(TABLA_UNIDAD, "codUni", actual, "unidad");
        validarExistencia(TABLA_DEPARTAMENTO, "codDep", codDep, "departamento");
        validarCodigoLibre(TABLA_UNIDAD, "codUni", codigo, actual, "Ya existe una unidad con ese código.");
        return respuesta("unidad", llamarFuncion(
                "SELECT * FROM public.modificarUnidad(?, ?, ?, ?, ?)",
                actual, codigo, nombre, ubicacion, codDep));
    }

    @Transactional
    public Map<String, Object> eliminar(String username, String role, String tipo, String codigo) {
        verificarAdmin(username, role);
        String codigoLimpio = texto(codigo);
        if (codigoLimpio.isEmpty()) {
            throw new IllegalArgumentException("Falta el código de la entidad.");
        }
        String tabla = tablaDe(tipo);
        String columna = columnaDe(tipo);
        validarExistencia(tabla, columna, codigoLimpio, nombreTipo(tipo));

        String funcion = switch (tipo) {
            case "hospital" -> "SELECT public.eliminarHospital(?)";
            case "departamento" -> "SELECT public.eliminarDepartamento(?)";
            case "unidad" -> "SELECT public.eliminarUnidad(?)";
            default -> throw new IllegalArgumentException("Tipo de entidad no válido.");
        };

        String mensaje;
        try {
            mensaje = texto(jdbc.queryForObject(funcion, String.class, codigoLimpio));
        } catch (DataAccessException e) {
            throw new IllegalStateException(
                    "No se pudo eliminar la entidad: " + e.getMostSpecificCause().getMessage());
        }
        if (mensaje.toLowerCase(Locale.ROOT).startsWith("error")) {
            throw new IllegalStateException(mensaje);
        }

        Map<String, Object> resultado = new LinkedHashMap<>();
        resultado.put("tipo", tipo);
        resultado.put("codigo", codigoLimpio);
        resultado.put("mensaje", mensaje);
        return resultado;
    }

    private void verificarAdmin(String username, String role) {
        if (username == null || username.isBlank()) {
            throw new SecurityException("Debes iniciar sesión para realizar esta operación.");
        }
        if (!"ADMIN".equalsIgnoreCase(texto(role))) {
            throw new SecurityException("Solo un administrador puede gestionar la estructura hospitalaria.");
        }
    }

    private Map<String, Object> llamarFuncion(String sql, Object... args) {
        Map<String, Object> resultado;
        try {
            resultado = jdbc.queryForMap(sql, args);
        } catch (EmptyResultDataAccessException e) {
            throw new IllegalStateException("La base de datos no devolvió confirmación de la operación.");
        }
        if (!Boolean.TRUE.equals(resultado.get("existe"))) {
            String mensaje = texto(resultado.get("mensaje"));
            throw new IllegalStateException(mensaje.isEmpty() ? "No se pudo completar la operación." : mensaje);
        }
        return resultado;
    }

    private Map<String, Object> respuesta(String tipo, Map<String, Object> funcion) {
        Map<String, Object> resultado = new LinkedHashMap<>(funcion);
        resultado.put("tipo", tipo);
        resultado.put("mensaje", texto(funcion.get("mensaje")));
        return resultado;
    }

    private int count(String sql, String codigo) {
        Integer total = jdbc.queryForObject(sql, Integer.class, codigo);
        return total == null ? 0 : total;
    }

    private void validarExistencia(String tabla, String columna, String codigo, String etiqueta) {
        Integer total = jdbc.queryForObject(
                "SELECT count(*) FROM public.\"" + tabla + "\" WHERE \"" + columna + "\" = ?",
                Integer.class, codigo);
        if (total == null || total == 0) {
            throw new IllegalArgumentException("El " + etiqueta + " seleccionado no existe.");
        }
    }

    private void validarCodigoLibre(String tabla, String columna, String codigo, String actual,
            String mensaje) {
        Integer total = jdbc.queryForObject(
                "SELECT count(*) FROM public.\"" + tabla + "\" WHERE \"" + columna + "\" = ?",
                Integer.class, codigo);
        if (total != null && total > 0 && !codigo.equals(actual)) {
            throw new IllegalStateException(mensaje);
        }
    }

    private String nombreDe(String tabla, String columna, String columnaNombre, String codigo) {
        try {
            return texto(jdbc.queryForObject(
                    "SELECT \"" + columnaNombre + "\" FROM public.\"" + tabla
                            + "\" WHERE \"" + columna + "\" = ?",
                    String.class, codigo));
        } catch (EmptyResultDataAccessException e) {
            return "";
        }
    }

    private String codigo(String valor, String etiqueta, int maximo) {
        String limpio = texto(valor);
        if (limpio.isEmpty()) {
            throw new IllegalArgumentException("El código del " + etiqueta + " no puede estar vacío.");
        }
        if (limpio.length() > maximo) {
            throw new IllegalArgumentException(
                    "El código del " + etiqueta + " no puede superar " + maximo + " caracteres.");
        }
        return limpio;
    }

    private String nombre(String valor, String etiqueta, int maximo) {
        String limpio = texto(valor);
        if (limpio.isEmpty()) {
            throw new IllegalArgumentException("El " + etiqueta + " no puede estar vacío.");
        }
        if (limpio.length() > maximo) {
            throw new IllegalArgumentException(
                    "El " + etiqueta + " no puede superar " + maximo + " caracteres.");
        }
        return limpio;
    }

    private String tablaDe(String tipo) {
        return switch (tipo) {
            case "hospital" -> TABLA_HOSPITAL;
            case "departamento" -> TABLA_DEPARTAMENTO;
            case "unidad" -> TABLA_UNIDAD;
            default -> throw new IllegalArgumentException("Tipo de entidad no válido.");
        };
    }

    private String columnaDe(String tipo) {
        return switch (tipo) {
            case "hospital" -> "codHos";
            case "departamento" -> "codDep";
            case "unidad" -> "codUni";
            default -> throw new IllegalArgumentException("Tipo de entidad no válido.");
        };
    }

    private String columnaNombre(String tabla) {
        return switch (tabla) {
            case TABLA_HOSPITAL -> "nomHos";
            case TABLA_DEPARTAMENTO -> "nomDep";
            case TABLA_UNIDAD -> "nomUni";
            default -> throw new IllegalArgumentException("Tipo de entidad no válido.");
        };
    }

    private String nombreTipo(String tipo) {
        return switch (tipo) {
            case "hospital" -> "hospital";
            case "departamento" -> "departamento";
            case "unidad" -> "unidad";
            default -> throw new IllegalArgumentException("Tipo de entidad no válido.");
        };
    }

    private static String texto(Object valor) {
        return valor == null ? "" : String.valueOf(valor).trim();
    }

    private static int numero(Object valor) {
        if (valor == null) return 0;
        if (valor instanceof Number number) return number.intValue();
        try {
            return Integer.parseInt(texto(valor));
        } catch (NumberFormatException e) {
            return 0;
        }
    }
}
