package com.hospital.controller;

import com.hospital.dto.common.ApiResponse;
import com.hospital.dto.request.GuardarDepartamentoRequest;
import com.hospital.dto.request.GuardarHospitalRequest;
import com.hospital.dto.request.GuardarUnidadRequest;
import com.hospital.dto.response.EstructuraResponse;
import com.hospital.service.EstructuraService;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpSession;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/admin/estructura")
public class EstructuraController {

    private final EstructuraService estructuraService;

    public EstructuraController(EstructuraService estructuraService) {
        this.estructuraService = estructuraService;
    }

    @GetMapping
    public ResponseEntity<ApiResponse<EstructuraResponse>> listar(HttpServletRequest request) {
        String username = username(request);
        if (username == null)
            return noAutorizado();
        try {
            return ResponseEntity.ok(ApiResponse.ok(
                    estructuraService.listar(username, role(request))));
        } catch (Exception e) {
            return error(e);
        }
    }

    @GetMapping("/impacto/{tipo}/{codigo}")
    public ResponseEntity<ApiResponse<Object>> impacto(@PathVariable String tipo,
            @PathVariable String codigo, HttpServletRequest request) {
        String username = username(request);
        if (username == null)
            return noAutorizado();
        try {
            return ResponseEntity.ok(ApiResponse.ok(
                    estructuraService.impacto(username, role(request), tipo, codigo)));
        } catch (Exception e) {
            return error(e);
        }
    }

    @PostMapping("/hospitales")
    public ResponseEntity<ApiResponse<Object>> crearHospital(@RequestBody GuardarHospitalRequest body,
            HttpServletRequest request) {
        String username = username(request);
        if (username == null)
            return noAutorizado();
        try {
            return ResponseEntity.ok(ApiResponse.ok(
                    estructuraService.crearHospital(username, role(request), body)));
        } catch (Exception e) {
            return error(e);
        }
    }

    @PutMapping("/hospitales/{codigo}")
    public ResponseEntity<ApiResponse<Object>> editarHospital(@PathVariable String codigo,
            @RequestBody GuardarHospitalRequest body, HttpServletRequest request) {
        String username = username(request);
        if (username == null)
            return noAutorizado();
        try {
            return ResponseEntity.ok(ApiResponse.ok(
                    estructuraService.editarHospital(username, role(request), codigo, body)));
        } catch (Exception e) {
            return error(e);
        }
    }

    @DeleteMapping("/hospitales/{codigo}")
    public ResponseEntity<ApiResponse<Object>> eliminarHospital(@PathVariable String codigo,
            HttpServletRequest request) {
        String username = username(request);
        if (username == null)
            return noAutorizado();
        try {
            return ResponseEntity.ok(ApiResponse.ok(
                    estructuraService.eliminar(username, role(request), "hospital", codigo)));
        } catch (Exception e) {
            return error(e);
        }
    }

    @PostMapping("/departamentos")
    public ResponseEntity<ApiResponse<Object>> crearDepartamento(
            @RequestBody GuardarDepartamentoRequest body, HttpServletRequest request) {
        String username = username(request);
        if (username == null)
            return noAutorizado();
        try {
            return ResponseEntity.ok(ApiResponse.ok(
                    estructuraService.crearDepartamento(username, role(request), body)));
        } catch (Exception e) {
            return error(e);
        }
    }

    @PutMapping("/departamentos/{codigo}")
    public ResponseEntity<ApiResponse<Object>> editarDepartamento(@PathVariable String codigo,
            @RequestBody GuardarDepartamentoRequest body, HttpServletRequest request) {
        String username = username(request);
        if (username == null)
            return noAutorizado();
        try {
            return ResponseEntity.ok(ApiResponse.ok(
                    estructuraService.editarDepartamento(username, role(request), codigo, body)));
        } catch (Exception e) {
            return error(e);
        }
    }

    @DeleteMapping("/departamentos/{codigo}")
    public ResponseEntity<ApiResponse<Object>> eliminarDepartamento(@PathVariable String codigo,
            HttpServletRequest request) {
        String username = username(request);
        if (username == null)
            return noAutorizado();
        try {
            return ResponseEntity.ok(ApiResponse.ok(
                    estructuraService.eliminar(username, role(request), "departamento", codigo)));
        } catch (Exception e) {
            return error(e);
        }
    }

    @PostMapping("/unidades")
    public ResponseEntity<ApiResponse<Object>> crearUnidad(@RequestBody GuardarUnidadRequest body,
            HttpServletRequest request) {
        String username = username(request);
        if (username == null)
            return noAutorizado();
        try {
            return ResponseEntity.ok(ApiResponse.ok(
                    estructuraService.crearUnidad(username, role(request), body)));
        } catch (Exception e) {
            return error(e);
        }
    }

    @PutMapping("/unidades/{codigo}")
    public ResponseEntity<ApiResponse<Object>> editarUnidad(@PathVariable String codigo,
            @RequestBody GuardarUnidadRequest body, HttpServletRequest request) {
        String username = username(request);
        if (username == null)
            return noAutorizado();
        try {
            return ResponseEntity.ok(ApiResponse.ok(
                    estructuraService.editarUnidad(username, role(request), codigo, body)));
        } catch (Exception e) {
            return error(e);
        }
    }

    @DeleteMapping("/unidades/{codigo}")
    public ResponseEntity<ApiResponse<Object>> eliminarUnidad(@PathVariable String codigo,
            HttpServletRequest request) {
        String username = username(request);
        if (username == null)
            return noAutorizado();
        try {
            return ResponseEntity.ok(ApiResponse.ok(
                    estructuraService.eliminar(username, role(request), "unidad", codigo)));
        } catch (Exception e) {
            return error(e);
        }
    }

    private <T> ResponseEntity<ApiResponse<T>> noAutorizado() {
        return ResponseEntity.status(401).body(ApiResponse.error(
                "Debes iniciar sesión para gestionar la estructura hospitalaria."));
    }

    private <T> ResponseEntity<ApiResponse<T>> error(Exception e) {
        int status = 500;
        if (e instanceof IllegalArgumentException) {
            status = 400;
        } else if (e instanceof SecurityException) {
            status = 403;
        } else if (e instanceof IllegalStateException) {
            status = 409;
        }
        String mensaje = e.getMessage() == null || e.getMessage().isBlank()
                ? "No se pudo completar la operación."
                : e.getMessage();
        return ResponseEntity.status(status).body(ApiResponse.error(mensaje));
    }

    private String username(HttpServletRequest request) {
        HttpSession session = request.getSession(false);
        return session == null ? null : (String) session.getAttribute("username");
    }

    private String role(HttpServletRequest request) {
        HttpSession session = request.getSession(false);
        if (session == null)
            return null;
        Object role = session.getAttribute("role");
        return role == null ? null : String.valueOf(role);
    }
}
