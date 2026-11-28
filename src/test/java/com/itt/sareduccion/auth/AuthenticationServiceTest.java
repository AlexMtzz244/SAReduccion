package com.itt.sareduccion.auth;

import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertSame;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import java.sql.SQLException;

import org.junit.jupiter.api.Test;
import org.springframework.dao.DataAccessResourceFailureException;

import com.itt.sareduccion.auth.OracleCredentialValidator.AuthenticationUnavailableException;
import com.itt.sareduccion.model.ApplicantIdentity;
import com.itt.sareduccion.repository.AdministradorRepository;
import com.itt.sareduccion.repository.ApplicantRepository;
import com.itt.sareduccion.repository.EstudianteRepository;

class AuthenticationServiceTest {

    @Test
    void preservaLaCausaCuandoLaConsultaDeAspiranteFalla() {
        ApplicantRepository applicantRepository = mock(ApplicantRepository.class);
        DataAccessResourceFailureException causa = new DataAccessResourceFailureException("Oracle no disponible");
        when(applicantRepository.validar("F2026A001", "MOPA080512MDFRNN01")).thenThrow(causa);
        AuthenticationService service = new AuthenticationService(mock(OracleCredentialValidator.class),
                mock(EstudianteRepository.class), mock(AdministradorRepository.class), applicantRepository);

        AuthenticationUnavailableException exception = assertThrows(AuthenticationUnavailableException.class,
                () -> service.authenticateApplicant("F2026A001", "MOPA080512MDFRNN01"));

        assertSame(causa, exception.getCause());
    }

    @Test
    void preservaLaSQLExceptionCuandoNoSePuedeConectarConOracle() {
        OracleCredentialValidator validator = new OracleCredentialValidator("jdbc:sin-driver:test");

        AuthenticationUnavailableException exception = assertThrows(AuthenticationUnavailableException.class,
                () -> validator.authenticate("SA01", "no-se-registra"));

        assertNotNull(exception.getCause());
        assertTrue(exception.getCause() instanceof SQLException);
    }
}
