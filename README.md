# Proyecto-DW

Este repositorio contiene una versión web en desarrollo de un Sistema de Gestión Hospitalaria.

## Recuperación de contraseña por correo

El flujo envía un código real de 6 dígitos al correo registrado. Para habilitar
el envío:

1. Activa la verificación en dos pasos en la cuenta de Gmail.
2. Genera una contraseña de aplicación en
   <https://myaccount.google.com/apppasswords>.
3. Copia `.env.example` como `.env` y completa `MAIL_USERNAME` y
   `MAIL_PASSWORD` (la contraseña de aplicación, sin espacios).
4. Arranca con `./start.sh`.

El código vence a los 10 minutos, se invalida al reenviarlo y el botón de
reenvío se habilita a los 5 minutos.
