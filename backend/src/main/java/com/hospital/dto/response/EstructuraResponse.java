package com.hospital.dto.response;

import java.util.List;

public record EstructuraResponse(
        List<HospitalEstructuraResponse> hospitales,
        List<DepartamentoEstructuraResponse> departamentos,
        List<UnidadEstructuraResponse> unidades
) {}
