package com.itt.sareduccion.security;

import java.io.IOException;
import java.util.Arrays;
import java.util.Collections;
import java.util.HashSet;
import java.util.Map;
import java.util.Set;

import javax.servlet.FilterChain;
import javax.servlet.ServletException;
import javax.servlet.http.HttpServletRequest;
import javax.servlet.http.HttpServletResponse;

import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.Ordered;
import org.springframework.core.annotation.Order;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.itt.sareduccion.auth.RequestRateLimiter;

/**
 * Limita la frecuencia de peticiones por IP a los endpoints de
 * autenticacion, antes de que lleguen al controller (y por tanto antes de
 * crear sesiones, generar captchas o abrir conexiones contra Oracle).
 *
 * <p>Dos grupos con cubetas independientes:
 * <ul>
 *   <li><b>login</b>: {@code POST /api/auth/login}, {@code /login/aspirante},
 *       {@code /login/aspirante/otp} y {@code /login/aspirante/otp/reenviar}.
 *       Cada intento valida credenciales contra Oracle, que es lo mas caro.</li>
 *   <li><b>captcha</b>: {@code GET /api/auth/captcha}. Genera una imagen en
 *       cada llamada (uso de CPU).</li>
 * </ul>
 * {@code /api/auth/me} y {@code /api/auth/logout} no se limitan.
 *
 * <p>Complementa a {@code LoginAttemptLimiter}: aquel cuenta fallos de
 * credenciales; este cuenta toda peticion, exitosa o no. Al rebasar el limite
 * responde {@code 429 TOO_MANY_ATTEMPTS} con {@code Retry-After}, el mismo
 * contrato que ya maneja el frontend. Cada racha rechazada cuenta ademas
 * como infraccion para el bloqueo por IP ({@link IpBlockService}).
 */
@Component
@Order(Ordered.HIGHEST_PRECEDENCE + 30)
public class LoginRateLimitFilter extends OncePerRequestFilter {

    static final String GRUPO_LOGIN = "login";
    static final String GRUPO_CAPTCHA = "captcha";

    private static final Set<String> RUTAS_LOGIN = Collections.unmodifiableSet(new HashSet<>(Arrays.asList(
            "/api/auth/login", "/api/auth/login/aspirante", "/api/auth/login/aspirante/otp",
            "/api/auth/login/aspirante/otp/reenviar")));
    private static final String RUTA_CAPTCHA = "/api/auth/captcha";

    private static final ObjectMapper MAPPER = new ObjectMapper();

    private final boolean enabled;
    private final RequestRateLimiter loginLimiter;
    private final RequestRateLimiter captchaLimiter;
    private final SecurityAuditService auditService;
    private final IpBlockService ipBlockService;

    @Autowired
    public LoginRateLimitFilter(SecurityAuditService auditService, IpBlockService ipBlockService,
            @Value("${sar.auth.rate-limit.enabled:true}") boolean enabled,
            @Value("${sar.auth.rate-limit.login.capacity:20}") int loginCapacity,
            @Value("${sar.auth.rate-limit.login.per-minute:20}") int loginPerMinute,
            @Value("${sar.auth.rate-limit.captcha.capacity:30}") int captchaCapacity,
            @Value("${sar.auth.rate-limit.captcha.per-minute:30}") int captchaPerMinute) {
        this(auditService, ipBlockService, enabled, new RequestRateLimiter(loginCapacity, loginPerMinute),
                new RequestRateLimiter(captchaCapacity, captchaPerMinute));
    }

    /** Constructor para pruebas: permite inyectar limitadores con reloj controlado. */
    public LoginRateLimitFilter(SecurityAuditService auditService, IpBlockService ipBlockService, boolean enabled,
            RequestRateLimiter loginLimiter, RequestRateLimiter captchaLimiter) {
        this.auditService = auditService;
        this.ipBlockService = ipBlockService;
        this.enabled = enabled;
        this.loginLimiter = loginLimiter;
        this.captchaLimiter = captchaLimiter;
    }

    @Override
    protected boolean shouldNotFilter(HttpServletRequest request) {
        return !enabled || grupo(request) == null;
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        String grupo = grupo(request);
        String ip = request.getRemoteAddr();
        RequestRateLimiter limiter = GRUPO_CAPTCHA.equals(grupo) ? captchaLimiter : loginLimiter;
        RequestRateLimiter.Decision decision = limiter.tryConsume(IpAddresses.clientKey(ip));
        if (decision.isAllowed()) {
            chain.doFilter(request, response);
            return;
        }
        if (decision.isFirstRejection()) {
            // Una entrada por racha, no una por peticion rechazada: una rafaga
            // automatizada no debe inundar la bitacora de Oracle.
            auditService.registrar(SecurityEvent.INTENTO_BLOQUEADO, null, null, ip,
                    "Limite de frecuencia (" + grupo + ")");
            // Cada racha cuenta para el bloqueo escalonado de la IP.
            ipBlockService.registrarInfraccion(ip, "limite de frecuencia " + grupo);
        }
        escribirRechazo(response, decision.getRetryAfterSeconds());
    }

    static void escribirRechazo(HttpServletResponse response, long esperaSegundos) throws IOException {
        Map<String, Object> body = SecurityResponses.body(SecurityResponses.TOO_MANY_ATTEMPTS,
                "Demasiados intentos. Intente más tarde.");
        body.put("retryAfterSeconds", esperaSegundos);
        response.setStatus(HttpStatus.TOO_MANY_REQUESTS.value());
        response.setHeader(HttpHeaders.RETRY_AFTER, String.valueOf(esperaSegundos));
        response.setContentType("application/json");
        response.setCharacterEncoding("UTF-8");
        response.getWriter().write(MAPPER.writeValueAsString(body));
    }

    static String grupo(HttpServletRequest request) {
        String ruta = ruta(request);
        String metodo = request.getMethod();
        if ("POST".equalsIgnoreCase(metodo) && RUTAS_LOGIN.contains(ruta)) {
            return GRUPO_LOGIN;
        }
        if ("GET".equalsIgnoreCase(metodo) && RUTA_CAPTCHA.equals(ruta)) {
            return GRUPO_CAPTCHA;
        }
        return null;
    }

    /** Ruta sin contexto ni barra final, para que {@code /login/} no evada el limite. */
    static String ruta(HttpServletRequest request) {
        String uri = request.getRequestURI();
        String contexto = request.getContextPath();
        if (uri == null) {
            return "";
        }
        if (contexto != null && !contexto.isEmpty() && uri.startsWith(contexto)) {
            uri = uri.substring(contexto.length());
        }
        int parametros = uri.indexOf(';');
        if (parametros >= 0) {
            uri = uri.substring(0, parametros);
        }
        while (uri.length() > 1 && uri.endsWith("/")) {
            uri = uri.substring(0, uri.length() - 1);
        }
        return uri;
    }
}
