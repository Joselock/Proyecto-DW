package com.hospital.dto.response;

public record HospitalEstructuraResponse(
        String codigo,
        String nombre,
        Integer departamentos,
        Integer unidades
) {}
