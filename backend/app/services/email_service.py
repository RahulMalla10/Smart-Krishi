import asyncio
import logging
import smtplib
import ssl
from email.message import EmailMessage

from app.core.config import Settings

logger = logging.getLogger(__name__)


async def send_seller_verification_email(
    email: str,
    code: str,
    settings: Settings,
) -> None:
    username = settings.smtp_username.strip()
    password = settings.smtp_password.get_secret_value().replace(" ", "")
    if not username or not password:
        raise RuntimeError("Seller email verification is not configured")
    if not settings.smtp_use_tls:
        raise RuntimeError("Seller email verification requires SMTP TLS")

    message = EmailMessage()
    message["Subject"] = "Your Smart Krishi seller verification code"
    message["From"] = settings.smtp_from_email.strip() or username
    message["To"] = email
    message.set_content(
        "Enter this one-time verification code in Smart Krishi to complete "
        "seller verification:\n\n"
        f"{code}\n\n"
        "This code expires in 24 hours. Do not share it with anyone.\n"
    )

    try:
        await asyncio.to_thread(_send_message, message, settings, username, password)
    except (OSError, smtplib.SMTPException) as exc:
        logger.error("Could not deliver seller verification email")
        raise RuntimeError("Unable to deliver seller verification email") from exc


def _send_message(
    message: EmailMessage,
    settings: Settings,
    username: str,
    password: str,
) -> None:
    context = ssl.create_default_context()
    with smtplib.SMTP(settings.smtp_host, settings.smtp_port, timeout=15) as server:
        server.ehlo()
        server.starttls(context=context)
        server.ehlo()
        server.login(username, password)
        server.send_message(message)
