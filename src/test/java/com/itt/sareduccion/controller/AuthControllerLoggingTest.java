package com.itt.sareduccion.controller;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.Mockito.mock;

import java.util.Map;

import org.junit.jupiter.api.Test;
import org.springframework.dao.DataAccessResourceFailureException;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;

import com.itt.sareduccion.auth.AuthenticationService;
import com.itt.sareduccion.auth.LoginAttemptLimiter;
import com.itt.sareduccion.auth.OracleCredentialValidator.AuthenticationUnavailableException;
import com.itt.sareduccion.security.CaptchaService;
import com.itt.sareduccion.security.IpBlockService;
import com.itt.sareduccion.security.OtpService;
import com.itt.sareduccion.security.OtpService.OtpUnavailableException;
import com.itt.sareduccion.security.SecurityAuditService;

import ch.qos.logback.classic.Level;
import ch.qos.logback.classic.Logger;
import ch.qos.logback.classic.spi.ILoggingEvent;
import ch.qos.logback.core.read.ListAppender;

class AuthControllerLoggingTest {

    @Test
    void registraUnaVezComoErrorLaIndisponibilidadDeAutenticacionConTraza() {
        Logger logger = (Logger) org.slf4j.LoggerFactory.getLogger(AuthController.class);
        ListAppender<ILoggingEvent> appender = new ListAppender<ILoggingEvent>();
        appender.start();
        boolean additive = logger.isAdditive();
        logger.setAdditive(false);
        logger.addAppender(appender);
        try {
            DataAccessResourceFailureException causa = new DataAccessResourceFailureException("Oracle no disponible");
            AuthenticationUnavailableException exception = new AuthenticationUnavailableException(causa);

            ResponseEntity<Map<String, Object>> response = controller().authenticationUnavailable(exception);

            assertEquals(HttpStatus.SERVICE_UNAVAILABLE, response.getStatusCode());
            assertFalse(response.getBody().toString().contains("Oracle no disponible"));
            assertEquals(1, appender.list.size());
            assertEquals(Level.ERROR, appender.list.get(0).getLevel());
            assertNotNull(appender.list.get(0).getThrowableProxy());
            assertEquals("AUTENTICACION_NO_DISPONIBLE", appender.list.get(0).getFormattedMessage());
        } finally {
            logger.detachAppender(appender);
            logger.setAdditive(additive);
            appender.stop();
        }
    }

    @Test
    void registraUnaAdvertenciaUnicaParaOtpSinExponerDetallesDelCorreo() {
        Logger logger = (Logger) org.slf4j.LoggerFactory.getLogger(AuthController.class);
        ListAppender<ILoggingEvent> appender = new ListAppender<ILoggingEvent>();
        appender.start();
        boolean additive = logger.isAdditive();
        logger.setAdditive(false);
        logger.addAppender(appender);
        try {
            OtpUnavailableException exception = new OtpUnavailableException("No se pudo enviar",
                    new IllegalStateException("SMTP fallo para privado@example.test"));

            ResponseEntity<Map<String, Object>> response = controller().authenticationUnavailable(exception);

            assertEquals(HttpStatus.SERVICE_UNAVAILABLE, response.getStatusCode());
            assertEquals(1, appender.list.size());
            assertEquals(Level.WARN, appender.list.get(0).getLevel());
            assertTrue(appender.list.get(0).getFormattedMessage().contains("OTP_NO_DISPONIBLE"));
            assertFalse(appender.list.get(0).getFormattedMessage().contains("privado@example.test"));
            assertFalse(appender.list.get(0).getFormattedMessage().contains("SMTP fallo"));
            assertNull(appender.list.get(0).getThrowableProxy());
        } finally {
            logger.detachAppender(appender);
            logger.setAdditive(additive);
            appender.stop();
        }
    }

    private AuthController controller() {
        return new AuthController(mock(AuthenticationService.class), mock(LoginAttemptLimiter.class),
                mock(CaptchaService.class), mock(OtpService.class), mock(SecurityAuditService.class),
                mock(IpBlockService.class));
    }
}
