#!/usr/bin/env python3
"""Verifica el envio por SMTP contra Brevo.

Lee la configuracion desde variables de entorno (por ejemplo, despues de
`set -a; . .env.brevo; set +a`). No imprime la contrasena ni el remitente.
Usa TLS implicito (puerto 465) si SMTP_SSL_ENABLE=true, o STARTTLS (587) en
caso contrario.

Salida:
  0 = correo aceptado por Brevo
  1 = falta configuracion
  2 = fallo de conexion / TLS
  3 = autenticacion rechazada (535) u otro error SMTP
"""
import os
import smtplib
import sys
import email.message

host = os.environ.get("SPRING_MAIL_HOST", "").strip()
port = int(os.environ.get("SPRING_MAIL_PORT", "465"))
user = os.environ.get("SPRING_MAIL_USERNAME", "").strip()
password = os.environ.get("SPRING_MAIL_PASSWORD", "")
sender = os.environ.get("SAR_MAIL_FROM", "").strip()
to = os.environ.get("TEST_MAIL_TO", "").strip()
use_ssl = os.environ.get("SMTP_SSL_ENABLE", "true").strip().lower() in ("true", "1", "yes")

if not all([host, user, password, sender, to]):
    print("Falta configuracion. Revisa SPRING_MAIL_HOST/USERNAME/PASSWORD, SAR_MAIL_FROM y TEST_MAIL_TO en .env.brevo.")
    sys.exit(1)

msg = email.message.EmailMessage()
msg["Subject"] = "SAReducción | Prueba SMTP Brevo"
msg["From"] = sender
msg["To"] = to
msg.set_content(
    "Este es un correo de prueba para validar la configuración SMTP de SAReducción.\n\n"
    "Si lo estás leyendo, el envío por Brevo funciona correctamente."
)

try:
    if use_ssl:
        with smtplib.SMTP_SSL(host, port, timeout=15) as server:
            server.login(user, password)
            server.send_message(msg)
    else:
        with smtplib.SMTP(host, port, timeout=15) as server:
            server.ehlo()
            server.starttls()
            server.ehlo()
            server.login(user, password)
            server.send_message(msg)
except smtplib.SMTPAuthenticationError as exc:
    print("Autenticación rechazada (código %s)." % exc.smtp_code)
    print("Verifica que la contraseña sea la SMTP key (Configuración → SMTP & API → SMTP), no la API key v3.")
    sys.exit(3)
except smtplib.SMTPRecipientsRefused as exc:
    print("Destinatario rechazado por Brevo: %s" % exc)
    sys.exit(3)
except smtplib.SMTPException as exc:
    print("Error SMTP: %s" % exc)
    sys.exit(3)
except OSError as exc:
    print("Fallo de conexión/TLS hacia %s:%s — %s" % (host, port, exc))
    sys.exit(2)

print("Correo aceptado por Brevo. Revisa el buzón de %s." % to)
sys.exit(0)
