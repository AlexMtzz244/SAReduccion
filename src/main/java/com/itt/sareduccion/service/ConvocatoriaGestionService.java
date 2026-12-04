
package com.itt.sareduccion.service;

import java.math.BigDecimal;
import java.sql.SQLException;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import java.util.LinkedHashMap;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.dao.DataAccessException;
import org.springframework.stereotype.Service;

import com.itt.sareduccion.repository.ConvocatoriaGestionRepository;
import com.itt.sareduccion.security.logging.SensitiveDataMasker;

@Service
public class ConvocatoriaGestionService {

    private static final Logger LOG = LoggerFactory.getLogger(ConvocatoriaGestionService.class);

    private final ConvocatoriaGestionRepository repository;

    public ConvocatoriaGestionService(
            ConvocatoriaGestionRepository repository) {
        this.repository = repository;
    }

    public List<Map<String, Object>> listarConvocatorias(
        String idAdministrador) {

        if (idAdministrador == null
                || idAdministrador.trim().isEmpty()) {
            throw rechazo("listar_convocatorias", "ADMIN_INVALIDO",
                    "No se proporciono un administrador valido.");
        }

        try {
            List<Map<String, Object>> convocatorias =
                    repository.listarConvocatorias(idAdministrador);

            LocalDate hoy = LocalDate.now();
            for (Map<String, Object> convocatoria : convocatorias) {
                LocalDate inicio = (LocalDate) convocatoria.get("fechaInicio");
                LocalDate fin = (LocalDate) convocatoria.get("fechaFin");
                String estado = calcularEstado(inicio, fin, hoy);
                convocatoria.put("estado", estado);
                convocatoria.put("activa", "ACTIVA".equals(estado));
                convocatoria.put("puedeEliminar",
                        Boolean.FALSE.equals(convocatoria.get("tieneSolicitudes")));
            }

            return convocatorias;

        } catch (DataAccessException exception) {
            throw traducirErrorOracle(exception, "listar_convocatorias");
        }
    }

    private String calcularEstado(LocalDate inicio, LocalDate fin, LocalDate hoy) {
        if (inicio == null || fin == null || inicio.isAfter(fin)) {
            return "SIN_DEFINIR";
        }
        if (hoy.isBefore(inicio)) {
            return "PROXIMA";
        }
        if (hoy.isAfter(fin)) {
            return "CERRADA";
        }
        return "ACTIVA";
    }

    public Map<String, Object> consultarConvocatoria(
        String idAdministrador,
        Long idConvocatoria) {

        if (idAdministrador == null
                || idAdministrador.trim().isEmpty()) {
            throw rechazo("consultar_convocatoria", "ADMIN_INVALIDO",
                    "No se proporciono un administrador valido.");
        }

        if (idConvocatoria == null || idConvocatoria <= 0) {
            throw rechazo("consultar_convocatoria", "ID_CONVOCATORIA_INVALIDO",
                    "El identificador de la convocatoria no es valido.");
        }

        List<Map<String, Object>> convocatorias =
                listarConvocatorias(idAdministrador);

        Map<String, Object> convocatoriaEncontrada = null;

        for (Map<String, Object> convocatoria : convocatorias) {

            Number id = (Number) convocatoria.get("idConvocatoria");

            if (id != null
                    && id.longValue() == idConvocatoria.longValue()) {

                convocatoriaEncontrada =
                        new LinkedHashMap<String, Object>(convocatoria);

                break;
            }
        }

        if (convocatoriaEncontrada == null) {
            LOG.warn("OPERACION_RECHAZADA operacion=consultar_convocatoria motivo=CONVOCATORIA_NO_ENCONTRADA idConvocatoria={}",
                    idConvocatoria);
            return null;
        }

        try {
            List<Map<String, Object>> montos =
                    repository.consultarMontosConvocatoria(
                            idAdministrador,
                            idConvocatoria);

            convocatoriaEncontrada.put("montos", montos);

            LocalDate hoy = LocalDate.now();
            LocalDate limiteAplicacion = (LocalDate)
                    convocatoriaEncontrada.get("fechaLimiteAplicacion");
            LocalDate limiteAutorizacion = (LocalDate)
                    convocatoriaEncontrada.get("fechaLimiteAutorizacion");
            convocatoriaEncontrada.put("puedeEditarFechas",
                    limiteAplicacion != null && !hoy.isAfter(limiteAplicacion));
            convocatoriaEncontrada.put("puedeEditarMontos",
                    limiteAutorizacion != null && !hoy.isAfter(limiteAutorizacion));

            return convocatoriaEncontrada;

        } catch (DataAccessException exception) {
            throw traducirErrorOracle(exception, "consultar_montos_convocatoria");
        }
    }

    public Long crearConvocatoria(
            String idAdministrador,
            Integer periodo,
            Integer anio,
            LocalDate fechaInicio,
            LocalDate fechaFin,
            LocalDate fechaLimiteAutorizacion,
            LocalDate fechaLimiteAplicacion,
            BigDecimal montoTrabajador,
            BigDecimal montoHomologado) {

        if (periodo == null || periodo <= 0) {
            throw rechazo("crear_convocatoria", "PERIODO_INVALIDO",
                    "Debe seleccionar un periodo valido.");
        }

        if (anio == null || anio < 2000 || anio > 2200) {
            throw rechazo("crear_convocatoria", "ANIO_INVALIDO",
                    "El anio debe estar entre 2000 y 2200.");
        }

        if (fechaInicio == null || fechaFin == null
                || fechaLimiteAutorizacion == null
                || fechaLimiteAplicacion == null) {
            throw rechazo("crear_convocatoria", "FECHAS_REQUERIDAS",
                    "Debe completar todas las fechas.");
        }

        if (fechaInicio.isAfter(fechaFin)
                || fechaFin.isAfter(fechaLimiteAutorizacion)
                || fechaLimiteAutorizacion.isAfter(fechaLimiteAplicacion)) {
            throw rechazo("crear_convocatoria", "ORDEN_FECHAS_INVALIDO",
                    "Las fechas deben mantener el orden: "
                    + "inicio, fin, autorizacion y aplicacion.");
        }

        if (fechaLimiteAutorizacion.isBefore(LocalDate.now())) {
            throw rechazo("crear_convocatoria", "PLAZO_AUTORIZACION_VENCIDO",
                    "No se puede crear una convocatoria "
                    + "con el plazo de autorizacion vencido.");
        }

        validarMonto(montoTrabajador, "trabajadores", "crear_convocatoria");
        validarMonto(montoHomologado, "homologados", "crear_convocatoria");

        try {
            Long idCreada = repository.crearConvocatoria(
                    idAdministrador,
                    periodo,
                    anio,
                    fechaInicio,
                    fechaFin,
                    fechaLimiteAutorizacion,
                    fechaLimiteAplicacion,
                    montoTrabajador,
                    montoHomologado);
            LOG.info("CONVOCATORIA_CREADA idConvocatoria={} periodo={} anio={}", idCreada, periodo, anio);
            return idCreada;

        } catch (DataAccessException exception) {
            throw traducirErrorOracle(exception, "crear_convocatoria");
        }
    }

    public Map<String, Object> actualizarConvocatoria(
            String idAdministrador,
            Long idConvocatoria,
            LocalDate fechaInicio,
            LocalDate fechaFin,
            LocalDate fechaLimiteAutorizacion,
            LocalDate fechaLimiteAplicacion,
            BigDecimal montoTrabajador,
            BigDecimal montoHomologado) {

        if (idAdministrador == null || idAdministrador.trim().isEmpty()) {
            throw rechazo("actualizar_convocatoria", "ADMIN_INVALIDO",
                    "No se proporciono un administrador valido.");
        }
        if (idConvocatoria == null || idConvocatoria <= 0) {
            throw rechazo("actualizar_convocatoria", "ID_CONVOCATORIA_INVALIDO",
                    "El identificador de la convocatoria no es valido.");
        }
        if (fechaInicio == null || fechaFin == null
                || fechaLimiteAutorizacion == null
                || fechaLimiteAplicacion == null) {
            throw rechazo("actualizar_convocatoria", "FECHAS_REQUERIDAS",
                    "Debe completar todas las fechas.");
        }
        if (fechaInicio.isAfter(fechaFin)
                || fechaFin.isAfter(fechaLimiteAutorizacion)
                || fechaLimiteAutorizacion.isAfter(fechaLimiteAplicacion)) {
            throw rechazo("actualizar_convocatoria", "ORDEN_FECHAS_INVALIDO",
                    "Las fechas deben mantener el orden: "
                    + "inicio, fin, autorizacion y aplicacion.");
        }

        validarMonto(montoTrabajador, "trabajadores", "actualizar_convocatoria");
        validarMonto(montoHomologado, "homologados", "actualizar_convocatoria");

        try {
            Map<String, Object> resultado = repository.actualizarConvocatoria(
                    idAdministrador,
                    idConvocatoria,
                    fechaInicio,
                    fechaFin,
                    fechaLimiteAutorizacion,
                    fechaLimiteAplicacion,
                    montoTrabajador,
                    montoHomologado);
            LOG.info("CONVOCATORIA_ACTUALIZADA idConvocatoria={} huboCambios={}",
                    idConvocatoria, resultado.get("huboCambios"));
            return resultado;
        } catch (DataAccessException exception) {
            throw traducirErrorOracle(exception, "actualizar_convocatoria");
        }
    }

    public List<Map<String, Object>> listarHistorialConvocatoria(
            String idAdministrador, Long idConvocatoria) {
        if (idAdministrador == null || idAdministrador.trim().isEmpty()) {
            throw rechazo("listar_historial_convocatoria", "ADMIN_INVALIDO",
                    "No se proporciono un administrador valido.");
        }
        if (idConvocatoria == null || idConvocatoria <= 0) {
            throw rechazo("listar_historial_convocatoria", "ID_CONVOCATORIA_INVALIDO",
                    "Debe seleccionar una convocatoria valida.");
        }
        try {
            return repository.listarHistorialConvocatoria(idAdministrador, idConvocatoria);
        } catch (DataAccessException exception) {
            throw traducirErrorOracle(exception, "listar_historial_convocatoria");
        }
    }

    public void eliminarConvocatoria(String idAdministrador, Long idConvocatoria) {
        if (idAdministrador == null || idAdministrador.trim().isEmpty()) {
            throw rechazo("eliminar_convocatoria", "ADMIN_INVALIDO",
                    "No se proporciono un administrador valido.");
        }
        if (idConvocatoria == null || idConvocatoria <= 0) {
            throw rechazo("eliminar_convocatoria", "ID_CONVOCATORIA_INVALIDO",
                    "El identificador de la convocatoria no es valido.");
        }

        try {
            repository.eliminarConvocatoria(idAdministrador, idConvocatoria);
            LOG.info("CONVOCATORIA_ELIMINADA idConvocatoria={} admin={}", idConvocatoria,
                    SensitiveDataMasker.identifier(idAdministrador));
        } catch (DataAccessException exception) {
            throw traducirErrorOracle(exception, "eliminar_convocatoria");
        }
    }

    /**
     * Consulta el historial de cambios de montos oficiales (Equipo 4).
     * Valida que haya un administrador y que el id de la convocatoria sea
     * mayor a 0; luego llama al repositorio y, si Oracle responde con error,
     * lo convierte en un mensaje entendible con traducirErrorOracle.
     */
    public List< Map< String, Object > > listarHistorialMontos(
            String idAdministrador, Long idConvocatoria) {
        if (idAdministrador == null || idAdministrador.trim().isEmpty()) {
            throw new ReglaNegocioException("No se proporciono un administrador valido.");
        }
        if (idConvocatoria == null || idConvocatoria <= 0) {
            throw new ReglaNegocioException("Debe seleccionar una convocatoria valida.");
        }
        try {
            return repository.listarHistorialMontos(idAdministrador, idConvocatoria);
        } catch (DataAccessException exception) {
            throw traducirErrorOracle(exception, "listar_historial_montos");
        }
    }

    private void validarMonto(BigDecimal monto, String tipo, String operacion) {
        if (monto == null
                || monto.signum() < 0
                || monto.compareTo(
                        new BigDecimal("100000000")) >= 0
                || monto.stripTrailingZeros().scale() > 2) {
            throw rechazo(operacion, "MONTO_INVALIDO",
                    "El monto para " + tipo
                    + " debe ser positivo o cero, "
                    + "menor a 100000000 y tener "
                    + "maximo dos decimales.");
        }
    }

    private ReglaNegocioException rechazo(String operacion, String motivo, String mensaje) {
        LOG.warn("OPERACION_RECHAZADA operacion={} motivo={}", operacion, motivo);
        return new ReglaNegocioException(mensaje);
    }

    private RuntimeException traducirErrorOracle(DataAccessException exception, String operacion) {

        Integer codigo = obtenerCodigoOracle(exception);

        if (codigo == null) {
            return exception;
        }

        int error = Math.abs(codigo);
        RuntimeException traducida = traducirCodigoOracle(error);
        if (traducida == null) {
            return exception;
        }
        LOG.warn("ORACLE_RECHAZO convocatoria operacion={} codigoOracle={} respuesta={}",
                operacion, error, traducida.getClass().getSimpleName());
        return traducida;
    }

    private RuntimeException traducirCodigoOracle(int error) {
        switch (error) {
            case 20910:
                return new ReglaNegocioException(
                        "El periodo o anio seleccionado no es valido.");

            case 20911:
                return new ReglaNegocioException(
                        "Las fechas de la convocatoria no son validas.");

            case 20912:
                return new ReglaNegocioException(
                        "El plazo de autorizacion ya vencio.");

            case 20913:
                return new ReglaNegocioException(
                        "Los montos de deduccion no son validos.");

            case 20914:
                return new ReglaNegocioException(
                        "El catalogo de tipos de solicitud esta incompleto.");

            case 20915:
                return new ConvocatoriaNoEncontradaException(
                        "No se encontro la convocatoria solicitada.");

            case 20916:
                return new ReglaNegocioException(
                        "Ya existe una convocatoria para ese periodo y anio.");

            case 20917:
                return new ReglaNegocioException(
                        "Las fechas se superponen con otra convocatoria.");
            case 20918:
                return new ReglaNegocioException(
                        "No se puede eliminar una convocatoria con solicitudes registradas.");
            case 20919:
                // Codigo de la regla anterior (historial bloqueaba la baja). Se
                // conserva para bases que aun no reaplican el paquete PL/SQL.
                return new ReglaNegocioException(
                        "No se pudo eliminar la convocatoria: la base de datos aun aplica la regla anterior.");

            case 20870:
            case 20073:
                return new ReglaNegocioException(
                        "El plazo de autorizacion para modificar montos ya vencio.");
            case 20882:
            case 20074:
                return new ReglaNegocioException(
                        "La convocatoria supero su fecha limite de aplicacion.");
            case 20883:
                return new ReglaNegocioException(
                        "El orden de las fechas no es valido.");
            case 20884:
                return new ReglaNegocioException(
                        "Las nuevas fechas excluirian solicitudes ya registradas.");
            case 20885:
                return new ReglaNegocioException(
                        "Las nuevas fechas excluirian movimientos historicos.");
            case 20886:
                return new ReglaNegocioException(
                        "El monto proporcionado no es valido.");
            case 20887:
                return new ReglaNegocioException(
                        "El tipo de solicitud no esta configurado en la convocatoria.");
            case 20075:
                return new ReglaNegocioException(
                        "Las fechas se superponen con otra convocatoria.");
            default:
                return null;
        }
    }

    private Integer obtenerCodigoOracle(
            DataAccessException exception) {

        for (Throwable causa = exception;
                causa != null;
                causa = causa.getCause()) {

            if (causa instanceof SQLException) {
                return ((SQLException) causa).getErrorCode();
            }
        }

        return null;
    }
}



