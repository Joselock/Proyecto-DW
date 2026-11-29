package com.hospital.dto.request;

public record GuardarDepartamentoRequest(
        String codigo,
        String nombre,
        String codigoHospital
) {}
