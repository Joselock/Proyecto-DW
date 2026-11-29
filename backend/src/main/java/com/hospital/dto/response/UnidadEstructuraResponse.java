package com.hospital.dto.response;

public record UnidadEstructuraResponse(
        String codigo,
        String nombre,
        String ubicacion,
        String codigoDepartamento,
        String nombreDepartamento,
        String codigoHospital,
        String nombreHospital,
        Integer profesionales,
        Integer turnos
) {}
