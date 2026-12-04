package com.itt.sareduccion.security;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertDoesNotThrow;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;

import org.junit.jupiter.api.Test;
import org.slf4j.MDC;
import org.springframework.dao.DataAccessResourceFailureException;

import com.itt.sareduccion.repository.AuditoriaSeguridadRepository;
import com.itt.sareduccion.security.logging.MaskingMessageConverter;

import ch.qos.logback.classic.Level;
import ch.qos.logback.classic.Logger;
import ch.qos.logback.classic.spi.ILoggingEvent;
import ch.qos.logback.core.read.ListAppender;

class SecurityAuditServiceTest {

    @Test
    void neutralizaControlesAntesDeGuardarLaAuditoria() {
        AuditoriaSeguridadRepository repository = mock(AuditoriaSeguridadRepository.class);
        SecurityAuditService service = new SecurityAuditService(repository, true);
        service.registrar(SecurityEvent.ACCESO_DENEGADO, "SA\r01", "ADMIN\n", "127.0.0.1\t", "rol\r\ndenegado");

        verify(repository).registrarEvento("SA 01", "ADMIN ", "127.0.0.1 ", "ACCESO_DENEGADO", "rol  denegado", null);
    }

    @Test
    void conservaElFlujoYRegistraLaClaseDeLaFallaDeOracle() {
        Logger logger = (Logger) org.slf4j.LoggerFactory.getLogger("SAR.SEGURIDAD");
        ListAppender<ILoggingEvent> appender = new ListAppender<ILoggingEvent>();
        appender.start();
        boolean additive = logger.isAdditive();
        logger.setAdditive(false);
        logger.addAppender(appender);

        AuditoriaSeguridadRepository repository = mock(AuditoriaSeguridadRepository.class);
        DataAccessResourceFailureException causa = new DataAccessResourceFailureException("Oracle no disponible");
        doThrow(causa).when(repository).registrarEvento(
                "SA01", "ADMIN", "127.0.0.1", SecurityEvent.LOGIN_EXITOSO.name(), null, "audit-test-123");
        SecurityAuditService service = new SecurityAuditService(repository, true);
        MDC.put(CorrelationIdFilter.MDC_KEY, "audit-test-123");
        try {
            assertDoesNotThrow(() -> service.registrar(SecurityEvent.LOGIN_EXITOSO,
                    "SA01", "ADMIN", "127.0.0.1", null));

            assertEquals(2, appender.list.size());
            assertEquals(Level.INFO, appender.list.get(0).getLevel());
            assertEquals(Level.ERROR, appender.list.get(1).getLevel());
            assertNotNull(appender.list.get(1).getThrowableProxy());
            String mensaje = new MaskingMessageConverter().convert(appender.list.get(1));
            assertTrue(mensaje.contains(DataAccessResourceFailureException.class.getName()));
            assertFalse(mensaje.contains(causa.getMessage()));
            assertEquals("audit-test-123",
                    appender.list.get(1).getMDCPropertyMap().get(CorrelationIdFilter.MDC_KEY));
        } finally {
            MDC.remove(CorrelationIdFilter.MDC_KEY);
            logger.detachAppender(appender);
            logger.setAdditive(additive);
            appender.stop();
        }
    }
}
