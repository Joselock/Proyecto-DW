package com.hospital.dto.request;

public record GuardarUnidadRequest(
        String codigo,
        String nombre,
        String ubicacion,
        String codigoDepartamento
) {}
