package com.itt.sareduccion.service;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;

import java.util.Properties;
import java.util.concurrent.atomic.AtomicReference;
import javax.mail.Part;
import javax.mail.Multipart;
import javax.mail.Session;
import javax.mail.internet.MimeMessage;
import org.junit.jupiter.api.Test;
import org.slf4j.MDC;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.dao.DataAccessResourceFailureException;
import org.springframework.mail.MailSendException;
import org.springframework.mail.javamail.JavaMailSender;
import com.itt.sareduccion.repository.AdministradorRepository;

import ch.qos.logback.classic.Level;
import ch.qos.logback.classic.Logger;
import ch.qos.logback.classic.spi.ILoggingEvent;
import ch.qos.logback.core.read.ListAppender;

class NotificacionServiceTest {
    @Test
    void plantillasIncluyenEstadoYComentarioSeguroConTextoAlternativo() throws Exception {
        JavaMailSender sender = mock(JavaMailSender.class);
        NotificacionService service = new NotificacionService(
                mock(AdministradorRepository.class), providerDe(sender), "sar@example.test");
        for (NotificacionService.Evento evento : NotificacionService.Evento.values()) {
            for (String comentario : new String[] {null, "Revisar <script>ejemplo</script>\nGracias"}) {
                MimeMessage message = new MimeMessage(Session.getInstance(new Properties()));
                when(sender.createMimeMessage()).thenReturn(message);
                assertTrue(service.enviarPlantilla(42, "aspirante@example.test", evento, comentario));
                message.saveChanges();
                String html = content(message, "text/html");
                String plain = content(message, "text/plain");
                assertTrue(message.getSubject().contains("42"));
                assertTrue(html.contains("SOLICITUD 42"));
                assertFalse(html.contains("{{"));
                assertFalse(html.contains("<script>"));
                assertFalse(plain.isEmpty());
                if (comentario == null) {
                    assertFalse(html.contains("Comentario del administrador"));
                } else {
                    assertTrue(html.contains("&lt;script&gt;"));
                    assertTrue(plain.contains(comentario));
                }
                verify(sender).send(message);
            }
        }
    }

    @Test
    void avisarCambioPropagaMdcEnEjecutorAsincronoYNoLanzaExcepcionSiFallaRepositorio() {
        AdministradorRepository repo = mock(AdministradorRepository.class);
        JavaMailSender sender = mock(JavaMailSender.class);
        MimeMessage message = new MimeMessage(Session.getInstance(new Properties()));
        when(sender.createMimeMessage()).thenReturn(message);

        AtomicReference<String> correlationCapturado = new AtomicReference<String>();
        when(repo.consultarCorreoSolicitud("SA01", 77L)).thenAnswer(inv -> {
            correlationCapturado.set(MDC.get("correlationId"));
            return "aspirante@example.test";
        });

        NotificacionService service = new NotificacionService(repo, providerDe(sender), "sar@example.test", Runnable::run);
        MDC.put("correlationId", "req-notif-123");
        try {
            service.avisarCambio("SA01", 77L, NotificacionService.Evento.APROBACION, "Listo");
        } finally {
            MDC.clear();
        }
        assertEquals("req-notif-123", correlationCapturado.get());
        verify(sender).send(message);

        doThrow(new org.springframework.dao.DataAccessResourceFailureException("db caida"))
                .when(repo).consultarCorreoSolicitud("SA01", 78L);
        assertDoesNotThrow(() -> service.avisarCambio("SA01", 78L, NotificacionService.Evento.RECHAZO, "Motivo"));
    }

    @Test
    void fallaTecnicaEnConsultaDeDestinatarioGeneraUnErrorConTraza() {
        Logger logger = (Logger) org.slf4j.LoggerFactory.getLogger(NotificacionService.class);
        ListAppender<ILoggingEvent> appender = new ListAppender<ILoggingEvent>();
        appender.start();
        boolean additive = logger.isAdditive();
        logger.setAdditive(false);
        logger.addAppender(appender);
        try {
            AdministradorRepository repository = mock(AdministradorRepository.class);
            doThrow(new DataAccessResourceFailureException("Oracle no disponible"))
                    .when(repository).consultarCorreoSolicitud("SA01", 79L);
            NotificacionService service = new NotificacionService(repository, providerDe(null),
                    "sar@example.test", Runnable::run);

            assertDoesNotThrow(() -> service.avisarCambio("SA01", 79L, NotificacionService.Evento.APROBACION));

            assertEquals(1, appender.list.size());
            assertEquals(Level.ERROR, appender.list.get(0).getLevel());
            assertNotNull(appender.list.get(0).getThrowableProxy());
            assertTrue(appender.list.get(0).getFormattedMessage().contains("solicitud 79"));
        } finally {
            logger.detachAppender(appender);
            logger.setAdditive(additive);
            appender.stop();
        }
    }

    @Test
    void falloSmtpEsperadoGeneraUnSoloWarn() throws Exception {
        Logger logger = (Logger) org.slf4j.LoggerFactory.getLogger(NotificacionService.class);
        ListAppender<ILoggingEvent> appender = new ListAppender<ILoggingEvent>();
        appender.start();
        boolean additive = logger.isAdditive();
        logger.setAdditive(false);
        logger.addAppender(appender);
        try {
            JavaMailSender sender = mock(JavaMailSender.class);
            MimeMessage message = new MimeMessage(Session.getInstance(new Properties()));
            when(sender.createMimeMessage()).thenReturn(message);
            doThrow(new MailSendException("SMTP no disponible")).when(sender).send(message);
            NotificacionService service = new NotificacionService(
                    mock(AdministradorRepository.class), providerDe(sender), "sar@example.test", Runnable::run);

            assertFalse(service.enviarPlantilla(80L, "aspirante@example.test",
                    NotificacionService.Evento.RECHAZO, null));

            assertEquals(1, appender.list.size());
            assertEquals(Level.WARN, appender.list.get(0).getLevel());
            assertTrue(appender.list.get(0).getFormattedMessage().contains("Falló el aviso para solicitud 80"));
        } finally {
            logger.detachAppender(appender);
            logger.setAdditive(additive);
            appender.stop();
        }
    }

    @Test
    void errorInesperadoEnTareaAsincronaGeneraUnErrorConTraza() {
        Logger logger = (Logger) org.slf4j.LoggerFactory.getLogger(NotificacionService.class);
        ListAppender<ILoggingEvent> appender = new ListAppender<ILoggingEvent>();
        appender.start();
        boolean additive = logger.isAdditive();
        logger.setAdditive(false);
        logger.addAppender(appender);
        try {
            AdministradorRepository repository = mock(AdministradorRepository.class);
            doThrow(new IllegalStateException("Fallo inesperado"))
                    .when(repository).consultarCorreoSolicitud("SA01", 81L);
            NotificacionService service = new NotificacionService(repository, providerDe(null),
                    "sar@example.test", Runnable::run);

            assertDoesNotThrow(() -> service.avisarCambio("SA01", 81L, NotificacionService.Evento.RECHAZO));

            assertEquals(1, appender.list.size());
            assertEquals(Level.ERROR, appender.list.get(0).getLevel());
            assertNotNull(appender.list.get(0).getThrowableProxy());
            assertTrue(appender.list.get(0).getFormattedMessage().contains("Fallo inesperado"));
        } finally {
            logger.detachAppender(appender);
            logger.setAdditive(additive);
            appender.stop();
        }
    }

    private String content(Part part, String type) throws Exception {
        if (part.isMimeType(type)) return part.getContent().toString();
        if (part.isMimeType("multipart/*")) {
            Multipart parts = (Multipart) part.getContent();
            for (int i = 0; i < parts.getCount(); i++) {
                String found = content(parts.getBodyPart(i), type);
                if (!found.isEmpty()) return found;
            }
        }
        return "";
    }

    private ObjectProvider<JavaMailSender> providerDe(final JavaMailSender sender) {
        return new ObjectProvider<JavaMailSender>() {
            @Override
            public JavaMailSender getObject() {
                return sender;
            }

            @Override
            public JavaMailSender getObject(Object... args) {
                return sender;
            }

            @Override
            public JavaMailSender getIfAvailable() {
                return sender;
            }

            @Override
            public JavaMailSender getIfUnique() {
                return sender;
            }
        };
    }
}
