package com.hospital.service;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

import javax.mail.Authenticator;
import javax.mail.Message;
import javax.mail.MessagingException;
import javax.mail.PasswordAuthentication;
import javax.mail.Session;
import javax.mail.Transport;
import javax.mail.internet.InternetAddress;
import javax.mail.internet.MimeMessage;
import java.util.Date;
import java.util.Properties;

/**
 * Envío de correos del sistema.
 *
 * Las credenciales SMTP se toman de las variables de entorno
 * MAIL_USERNAME y MAIL_PASSWORD (por ejemplo, una contraseña de
 * aplicación de Gmail). Si no están definidas, el envío falla con un
 * mensaje claro en lugar de mostrar el código en pantalla.
 */
@Service
public class EmailService {

    @Value("${app.mail.host:smtp.gmail.com}")
    private String host;

    @Value("${app.mail.port:587}")
    private int port;

    @Value("${app.mail.username:}")
    private String username;

    @Value("${app.mail.password:}")
    private String password;

    @Value("${app.mail.from:}")
    private String from;

    @Value("${app.mail.starttls:true}")
    private boolean starttls;

    public void enviarCodigoRecuperacion(String destinatario, String codigo, int minutosValidez) {
        if (username == null || username.isBlank()
                || password == null || password.isBlank()) {
            throw new IllegalStateException(
                    "El envío de correos no está configurado. "
                            + "Define MAIL_USERNAME y MAIL_PASSWORD para enviar códigos reales.");
        }

        Properties props = new Properties();
        props.put("mail.smtp.host", host);
        props.put("mail.smtp.port", String.valueOf(port));
        props.put("mail.smtp.auth", "true");
        props.put("mail.smtp.starttls.enable", String.valueOf(starttls));
        props.put("mail.smtp.starttls.required", String.valueOf(starttls));
        props.put("mail.smtp.ssl.trust", host);
        props.put("mail.smtp.connectiontimeout", "10000");
        props.put("mail.smtp.timeout", "10000");
        props.put("mail.smtp.writetimeout", "10000");

        Session session = Session.getInstance(props, new Authenticator() {
            @Override
            protected PasswordAuthentication getPasswordAuthentication() {
                return new PasswordAuthentication(username, password);
            }
        });

        try {
            MimeMessage message = new MimeMessage(session);
            String remitente = (from == null || from.isBlank()) ? username : from;
            message.setFrom(new InternetAddress(remitente));
            message.setRecipients(Message.RecipientType.TO,
                    InternetAddress.parse(destinatario));
            message.setSubject("Código de recuperación de contraseña", "UTF-8");
            message.setSentDate(new Date());
            message.setContent(htmlCorreo(codigo, minutosValidez),
                    "text/html; charset=UTF-8");

            Transport.send(message, username, password);
        } catch (MessagingException e) {
            throw new IllegalStateException(
                    "No se pudo enviar el correo con el código. "
                            + "Verifica la configuración de MAIL_USERNAME y MAIL_PASSWORD.",
                    e);
        }
    }

    private String htmlCorreo(String codigo, int minutosValidez) {
        return "<!doctype html>"
                + "<html lang=\"es\"><body style=\"margin:0;padding:0;background:#eef4f4;"
                + "font-family:Arial,Helvetica,sans-serif;color:#17324d;\">"
                + "<table role=\"presentation\" width=\"100%\" cellspacing=\"0\" cellpadding=\"0\" "
                + "style=\"background:#eef4f4;padding:28px 12px;\"><tr><td align=\"center\">"
                + "<table role=\"presentation\" width=\"100%\" cellspacing=\"0\" cellpadding=\"0\" "
                + "style=\"max-width:520px;background:#ffffff;border-radius:14px;"
                + "border:1px solid #dce9e8;overflow:hidden;\">"
                + "<tr><td style=\"background:#138f82;padding:22px 26px;color:#ffffff;\">"
                + "<strong style=\"font-size:18px;letter-spacing:.2px;\">"
                + "Recuperación de contraseña</strong></td></tr>"
                + "<tr><td style=\"padding:28px 26px;\">"
                + "<p style=\"margin:0 0 14px;font-size:14px;line-height:1.6;\">"
                + "Recibimos una solicitud para restablecer la contraseña de tu cuenta.</p>"
                + "<p style=\"margin:0 0 10px;font-size:13px;color:#5f7382;\">"
                + "Tu código de verificación es:</p>"
                + "<div style=\"margin:0 0 18px;padding:16px;border-radius:10px;"
                + "background:#f1faf8;border:1px solid #cfeae5;text-align:center;"
                + "font-size:32px;font-weight:700;letter-spacing:8px;color:#0f6f65;\">"
                + codigo + "</div>"
                + "<p style=\"margin:0 0 8px;font-size:13px;line-height:1.6;color:#5f7382;\">"
                + "El código vence en " + minutosValidez + " minutos y solo se puede usar una vez.</p>"
                + "<p style=\"margin:0;font-size:13px;line-height:1.6;color:#5f7382;\">"
                + "Si no solicitaste este cambio, ignora este correo. Tu contraseña no se modificará.</p>"
                + "</td></tr>"
                + "<tr><td style=\"padding:14px 26px;background:#f7fbfa;color:#92a3ad;"
                + "font-size:11px;text-align:center;\">Sistema Hospitalario</td></tr>"
                + "</table></td></tr></table></body></html>";
    }
}
