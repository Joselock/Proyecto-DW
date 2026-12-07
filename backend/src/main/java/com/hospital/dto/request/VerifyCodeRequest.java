package com.hospital.dto.request;

public record VerifyCodeRequest(
        String email,
        String token
) {}
