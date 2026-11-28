package com.itt.sareduccion.security;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import java.util.Properties;
import javax.mail.Session;
import javax.mail.internet.MimeMessage;

import org.junit.jupiter.api.Test;
import org.springframework.mail.MailSendException;
import org.springframework.mail.javamail.JavaMailSender;

import com.itt.sareduccion.auth.ApplicantPrincipal;
import com.itt.sareduccion.security.OtpService.OtpUnavailableException;

import ch.qos.logback.classic.Logger;
import ch.qos.logback.classic.spi.ILoggingEvent;
import ch.qos.logback.core.read.ListAppender;

class OtpServiceLoggingTest {

    @Test
    void entregaOtpConservaLaCausaSinDuplicarElLogAntesDelHandler() {
        Logger otpLogger = (Logger) org.slf4j.LoggerFactory.getLogger(OtpService.class);
        Logger deliveryLogger = (Logger) org.slf4j.LoggerFactory.getLogger(CorreoOtpDelivery.class);
        ListAppender<ILoggingEvent> otpAppender = new ListAppender<ILoggingEvent>();
        ListAppender<ILoggingEvent> deliveryAppender = new ListAppender<ILoggingEvent>();
        otpAppender.start();
        deliveryAppender.start();
        boolean otpAdditive = otpLogger.isAdditive();
        boolean deliveryAdditive = deliveryLogger.isAdditive();
        otpLogger.setAdditive(false);
        deliveryLogger.setAdditive(false);
        otpLogger.addAppender(otpAppender);
        deliveryLogger.addAppender(deliveryAppender);
        try {
            JavaMailSender sender = mock(JavaMailSender.class);
            when(sender.createMimeMessage()).thenReturn(new MimeMessage(Session.getInstance(new Properties())));
            doThrow(new MailSendException("SMTP no disponible")).when(sender).send(any(MimeMessage.class));
            OtpService service = new OtpService(new CorreoOtpDelivery(sender, "sar@example.test"),
                    true, false, 600, 3, 60);

            OtpUnavailableException exception = assertThrows(OtpUnavailableException.class,
                    () -> service.iniciar(new org.springframework.mock.web.MockHttpSession(),
                            new ApplicantPrincipal("F2026A001", 2, 2026), "privado@example.test"));

            assertNotNull(exception.getCause());
            assertEquals(MailSendException.class, exception.getCause().getCause().getClass());
            assertEquals(0, otpAppender.list.size());
            assertEquals(0, deliveryAppender.list.size());
        } finally {
            otpLogger.detachAppender(otpAppender);
            deliveryLogger.detachAppender(deliveryAppender);
            otpLogger.setAdditive(otpAdditive);
            deliveryLogger.setAdditive(deliveryAdditive);
            otpAppender.stop();
            deliveryAppender.stop();
        }
    }
}
