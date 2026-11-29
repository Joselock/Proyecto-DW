package com.hospital.dto.response;

public record DepartamentoEstructuraResponse(
        String codigo,
        String nombre,
        String codigoHospital,
        String nombreHospital,
        Integer unidades
) {}
