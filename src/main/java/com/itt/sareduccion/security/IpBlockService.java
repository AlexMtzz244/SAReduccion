package com.itt.sareduccion.security;

import java.util.ArrayDeque;
import java.util.Deque;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.function.LongSupplier;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

/**
 * Bloqueo por IP de origen (Equipo 1), en memoria y sin dependencias externas.
 *
 * <p><b>Bloqueo automatico escalonado.</b> Cada vez que una IP provoca un
 * bloqueo temporal se le anota una <em>infraccion</em>:
 * <ul>
 *   <li>alcanza el limite de intentos fallidos por IP de {@code LoginAttemptLimiter}, o</li>
 *   <li>rebasa el limite de frecuencia de {@link LoginRateLimitFilter}.</li>
 * </ul>
 * Se cuenta como maximo una infraccion cada {@code min-strike-interval} por
 * IP, para que una sola rafaga no sume varias. Al reunir
 * {@code strikes-to-block} infracciones dentro de {@code strike-window} la IP
 * queda bloqueada para los endpoints de autenticacion. La duracion se duplica
 * con cada reincidencia ({@code base-block}, 2x, 4x...) hasta
 * {@code max-block}; el nivel de reincidencia se olvida tras
 * {@code escalation-reset} sin bloqueos.
 *
 * <p><b>Listas estaticas.</b> {@code denylist}: IPs o rangos CIDR sin acceso a
 * ninguna ruta de la API. {@code allowlist}: IPs o rangos que nunca se
 * bloquean automaticamente (por ejemplo, la IP de salida del campus si todo el
 * plantel navega detras de un mismo NAT); siguen sujetas al limite de
 * frecuencia y a los bloqueos temporales por usuario.
 *
 * <p>Igual que los demas contadores de seguridad, el estado vive en memoria:
 * se reinicia con el backend y no se comparte entre replicas.
 */
@Component
public class IpBlockService {

    private static final Logger LOG = LoggerFactory.getLogger(IpBlockService.class);
    private static final int PURGE_THRESHOLD = 10000;
    private static final long DENYLIST_AUDIT_INTERVAL_MILLIS = 10 * 60 * 1000L;

    private final boolean enabled;
    private final int strikesToBlock;
    private final long strikeWindowMillis;
    private final long minStrikeIntervalMillis;
    private final long baseBlockMillis;
    private final long maxBlockMillis;
    private final long escalationResetMillis;
    private final List<IpAddresses.Rango> denylist;
    private final List<IpAddresses.Rango> allowlist;
    private final SecurityAuditService auditService;
    private final LongSupplier clock;
    private final Map<String, Registro> registros = new ConcurrentHashMap<>();
    private final Map<String, Long> ultimaAuditoriaDenylist = new ConcurrentHashMap<>();

    @Autowired
    public IpBlockService(SecurityAuditService auditService,
            @Value("${sar.security.ip-block.enabled:true}") boolean enabled,
            @Value("${sar.security.ip-block.strikes-to-block:3}") int strikesToBlock,
            @Value("${sar.security.ip-block.strike-window-minutes:1440}") long strikeWindowMinutes,
            @Value("${sar.security.ip-block.min-strike-interval-seconds:300}") long minStrikeIntervalSeconds,
            @Value("${sar.security.ip-block.base-block-minutes:60}") long baseBlockMinutes,
            @Value("${sar.security.ip-block.max-block-minutes:1440}") long maxBlockMinutes,
            @Value("${sar.security.ip-block.escalation-reset-days:7}") long escalationResetDays,
            @Value("${sar.security.ip-block.denylist:}") String denylist,
            @Value("${sar.security.ip-block.allowlist:}") String allowlist) {
        this(auditService, enabled, strikesToBlock, strikeWindowMinutes * 60_000L, minStrikeIntervalSeconds * 1000L,
                baseBlockMinutes * 60_000L, maxBlockMinutes * 60_000L, escalationResetDays * 86_400_000L,
                denylist, allowlist, System::currentTimeMillis);
    }

    /** Constructor para pruebas: tiempos en milisegundos y reloj controlado. */
    public IpBlockService(SecurityAuditService auditService, boolean enabled, int strikesToBlock,
            long strikeWindowMillis, long minStrikeIntervalMillis, long baseBlockMillis, long maxBlockMillis,
            long escalationResetMillis, String denylist, String allowlist, LongSupplier clock) {
        if (strikesToBlock < 1 || baseBlockMillis < 1 || maxBlockMillis < baseBlockMillis) {
            throw new IllegalArgumentException("Configuracion de bloqueo por IP no valida");
        }
        this.auditService = auditService;
        this.enabled = enabled;
        this.strikesToBlock = strikesToBlock;
        this.strikeWindowMillis = strikeWindowMillis;
        this.minStrikeIntervalMillis = minStrikeIntervalMillis;
        this.baseBlockMillis = baseBlockMillis;
        this.maxBlockMillis = maxBlockMillis;
        this.escalationResetMillis = escalationResetMillis;
        this.denylist = IpAddresses.parseRangos(denylist);
        this.allowlist = IpAddresses.parseRangos(allowlist);
        this.clock = clock;
    }

    public boolean isEnabled() {
        return enabled;
    }

    /** {@code true} si la IP esta en la lista de denegacion permanente. */
    public boolean isDenied(String ip) {
        return enabled && IpAddresses.pertenece(ip, denylist);
    }

    /** Segundos que faltan para liberar la IP; 0 si no esta bloqueada. */
    public long retryAfterSeconds(String ip) {
        if (!enabled) {
            return 0;
        }
        Registro registro = registros.get(IpAddresses.clientKey(ip));
        if (registro == null) {
            return 0;
        }
        long restante;
        synchronized (registro) {
            restante = registro.bloqueadoHasta - clock.getAsLong();
        }
        return restante <= 0 ? 0 : Math.max(1L, (restante + 999L) / 1000L);
    }

    public boolean isBlocked(String ip) {
        return retryAfterSeconds(ip) > 0;
    }

    /**
     * Anota una infraccion de la IP y la bloquea si reune las necesarias.
     *
     * @param motivo texto breve para la auditoria (sin datos personales).
     * @return {@code true} si esta infraccion provoco un bloqueo nuevo.
     */
    public boolean registrarInfraccion(String ip, String motivo) {
        if (!enabled || IpAddresses.pertenece(ip, allowlist)) {
            return false;
        }
        final long now = clock.getAsLong();
        String clave = IpAddresses.clientKey(ip);
        Registro registro = registros.computeIfAbsent(clave, k -> new Registro());
        long duracion;
        int nivel;
        int infracciones;
        synchronized (registro) {
            if (registro.bloqueadoHasta > now) {
                // Ya esta bloqueada: el bloqueo vigente no se alarga.
                return false;
            }
            if (!registro.infracciones.isEmpty() && now - registro.infracciones.peekLast() < minStrikeIntervalMillis) {
                return false;
            }
            while (!registro.infracciones.isEmpty() && now - registro.infracciones.peekFirst() >= strikeWindowMillis) {
                registro.infracciones.pollFirst();
            }
            registro.infracciones.addLast(now);
            if (registro.infracciones.size() < strikesToBlock) {
                LOG.info("Infraccion {}/{} de la IP {} ({})", registro.infracciones.size(), strikesToBlock, ip,
                        motivo);
                return false;
            }
            if (registro.bloqueadoHasta > 0 && now - registro.bloqueadoHasta >= escalationResetMillis) {
                registro.nivel = 0;
            }
            duracion = duracionDelNivel(registro.nivel);
            registro.nivel++;
            registro.bloqueadoHasta = now + duracion;
            registro.infracciones.clear();
            nivel = registro.nivel;
            infracciones = strikesToBlock;
        }
        long minutos = duracion / 60_000L;
        LOG.warn("IP {} bloqueada {} min en autenticacion (bloqueo #{}, {} infracciones, ultima: {})", ip, minutos,
                nivel, infracciones, motivo);
        auditService.registrar(SecurityEvent.INTENTO_BLOQUEADO, null, null, ip,
                "IP bloqueada " + minutos + " min (bloqueo #" + nivel + "; " + motivo + ")");
        if (registros.size() > PURGE_THRESHOLD) {
            purgar(now);
        }
        return true;
    }

    /**
     * Audita el rechazo de una IP de la lista de denegacion, como maximo una
     * vez cada 10 minutos por IP para no inundar la bitacora.
     */
    public void auditarDenegacion(String ip, String ruta) {
        long now = clock.getAsLong();
        String clave = IpAddresses.clientKey(ip);
        Long anterior = ultimaAuditoriaDenylist.get(clave);
        if (anterior != null && now - anterior < DENYLIST_AUDIT_INTERVAL_MILLIS) {
            return;
        }
        ultimaAuditoriaDenylist.put(clave, now);
        if (ultimaAuditoriaDenylist.size() > PURGE_THRESHOLD) {
            ultimaAuditoriaDenylist.values().removeIf(t -> now - t >= DENYLIST_AUDIT_INTERVAL_MILLIS);
        }
        auditService.registrar(SecurityEvent.ACCESO_DENEGADO, null, null, ip, "IP en lista de denegacion: " + ruta);
    }

    /** Duracion del bloqueo segun la reincidencia: base, 2x, 4x... hasta el maximo. */
    long duracionDelNivel(int nivel) {
        long duracion = baseBlockMillis;
        for (int i = 0; i < nivel && duracion < maxBlockMillis; i++) {
            duracion *= 2;
        }
        return Math.min(duracion, maxBlockMillis);
    }

    /** Descarta registros sin bloqueo vigente, sin infracciones recientes y sin reincidencia que recordar. */
    private void purgar(long now) {
        registros.values().removeIf(registro -> {
            synchronized (registro) {
                boolean sinBloqueo = registro.bloqueadoHasta <= now;
                boolean sinInfracciones = registro.infracciones.isEmpty()
                        || now - registro.infracciones.peekLast() >= strikeWindowMillis;
                boolean sinReincidencia = registro.nivel == 0
                        || now - registro.bloqueadoHasta >= escalationResetMillis;
                return sinBloqueo && sinInfracciones && sinReincidencia;
            }
        });
    }

    private static final class Registro {
        private final Deque<Long> infracciones = new ArrayDeque<>();
        private long bloqueadoHasta;
        private int nivel;
    }
}
