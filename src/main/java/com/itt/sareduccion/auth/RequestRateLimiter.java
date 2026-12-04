package com.itt.sareduccion.auth;

import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.function.LongSupplier;

/**
 * Limitador de frecuencia de peticiones por clave con el algoritmo
 * <em>token bucket</em>, en memoria y sin dependencias externas.
 *
 * <p>Cada clave tiene una cubeta de {@code capacity} fichas que se rellena de
 * forma continua a razon de {@code refillPerMinute} fichas por minuto. Cada
 * peticion consume una ficha; sin fichas la peticion se rechaza. Asi se
 * admiten rafagas cortas (varias personas de un laboratorio entrando a la vez
 * detras de la misma IP) pero se limita el ritmo sostenido.
 *
 * <p>A diferencia de {@link LoginAttemptLimiter}, que cuenta solo los fallos,
 * este limitador cuenta todas las peticiones, exitosas o no: protege a Oracle
 * y al generador de captcha contra rafagas de peticiones automatizadas.
 */
public class RequestRateLimiter {

    private static final int PURGE_THRESHOLD = 10000;

    private final int capacity;
    private final double tokensPerMilli;
    private final LongSupplier clock;
    private final Map<String, Bucket> buckets = new ConcurrentHashMap<>();

    public RequestRateLimiter(int capacity, int refillPerMinute) {
        this(capacity, refillPerMinute, System::currentTimeMillis);
    }

    /** Constructor para pruebas: permite controlar el reloj. */
    public RequestRateLimiter(int capacity, int refillPerMinute, LongSupplier clock) {
        if (capacity < 1 || refillPerMinute < 1) {
            throw new IllegalArgumentException("capacity y refillPerMinute deben ser positivos");
        }
        this.capacity = capacity;
        this.tokensPerMilli = refillPerMinute / 60000.0;
        this.clock = clock;
    }

    /**
     * Intenta consumir una ficha de la clave.
     *
     * @return la decision: si se admite y, si no, cuantos segundos esperar.
     */
    public Decision tryConsume(String key) {
        final long now = clock.getAsLong();
        final Decision[] decision = new Decision[1];
        buckets.compute(key, (k, existing) -> {
            Bucket bucket = existing == null ? new Bucket(capacity, now) : existing;
            bucket.refill(now, capacity, tokensPerMilli);
            if (bucket.tokens >= 1.0) {
                bucket.tokens -= 1.0;
                bucket.throttled = false;
                decision[0] = Decision.ALLOWED;
            } else {
                double faltanteMs = (1.0 - bucket.tokens) / tokensPerMilli;
                long espera = Math.max(1L, (long) Math.ceil(faltanteMs / 1000.0));
                decision[0] = new Decision(false, espera, !bucket.throttled);
                bucket.throttled = true;
            }
            return bucket;
        });
        if (buckets.size() > PURGE_THRESHOLD) {
            purgarCubetasLlenas(now);
        }
        return decision[0];
    }

    /** Fichas disponibles de la clave (para pruebas y diagnostico). */
    public double availableTokens(String key) {
        Bucket bucket = buckets.get(key);
        if (bucket == null) {
            return capacity;
        }
        synchronized (bucket) {
            long elapsed = Math.max(0L, clock.getAsLong() - bucket.lastRefill);
            return Math.min(capacity, bucket.tokens + elapsed * tokensPerMilli);
        }
    }

    /** Una cubeta que ya se relleno por completo equivale a no tener registro. */
    private void purgarCubetasLlenas(long now) {
        long msParaLlenar = (long) Math.ceil(capacity / tokensPerMilli);
        buckets.values().removeIf(bucket -> now - bucket.lastRefill >= msParaLlenar);
    }

    private static final class Bucket {
        private double tokens;
        private long lastRefill;
        /** Ya se rechazo al menos una peticion desde la ultima admitida. */
        private boolean throttled;

        private Bucket(double tokens, long now) {
            this.tokens = tokens;
            this.lastRefill = now;
        }

        private synchronized void refill(long now, int capacity, double tokensPerMilli) {
            long elapsed = now - lastRefill;
            if (elapsed > 0) {
                tokens = Math.min(capacity, tokens + elapsed * tokensPerMilli);
                lastRefill = now;
            }
        }
    }

    /** Resultado de {@link #tryConsume(String)}. */
    public static final class Decision {
        static final Decision ALLOWED = new Decision(true, 0L, false);

        private final boolean allowed;
        private final long retryAfterSeconds;
        private final boolean firstRejection;

        Decision(boolean allowed, long retryAfterSeconds, boolean firstRejection) {
            this.allowed = allowed;
            this.retryAfterSeconds = retryAfterSeconds;
            this.firstRejection = firstRejection;
        }

        public boolean isAllowed() {
            return allowed;
        }

        /** Segundos (al menos 1) hasta la siguiente ficha; 0 si se admitio. */
        public long getRetryAfterSeconds() {
            return retryAfterSeconds;
        }

        /**
         * {@code true} solo en el primer rechazo de una racha: sirve para
         * auditar una vez por episodio y no una vez por peticion rechazada.
         */
        public boolean isFirstRejection() {
            return firstRejection;
        }
    }
}
