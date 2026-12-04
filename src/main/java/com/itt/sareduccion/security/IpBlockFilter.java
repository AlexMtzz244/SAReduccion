package com.itt.sareduccion.security;

import java.io.IOException;
import java.util.Map;

import javax.servlet.FilterChain;
import javax.servlet.ServletException;
import javax.servlet.http.HttpServletRequest;
import javax.servlet.http.HttpServletResponse;

import org.springframework.core.Ordered;
import org.springframework.core.annotation.Order;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

import com.fasterxml.jackson.databind.ObjectMapper;

/**
 * Aplica el bloqueo por IP de {@link IpBlockService}. Va antes de
 * {@link LoginRateLimitFilter}, asi que una IP bloqueada no consume fichas ni
 * llega al controller.
 *
 * <ul>
 *   <li>IP en la lista de denegacion: {@code 403 IP_BLOCKED} en toda la API.</li>
 *   <li>IP con bloqueo automatico vigente: {@code 429 IP_BLOCKED} con
 *       {@code Retry-After}, solo en los endpoints de inicio de sesion y
 *       captcha. Las sesiones ya iniciadas desde esa IP siguen funcionando:
 *       varias personas pueden compartir la IP (NAT) y el bloqueo busca
 *       frenar nuevos intentos de acceso, no expulsar a quien ya entro.</li>
 * </ul>
 */
@Component
@Order(Ordered.HIGHEST_PRECEDENCE + 20)
public class IpBlockFilter extends OncePerRequestFilter {

    private static final ObjectMapper MAPPER = new ObjectMapper();

    private final IpBlockService ipBlockService;

    public IpBlockFilter(IpBlockService ipBlockService) {
        this.ipBlockService = ipBlockService;
    }

    @Override
    protected boolean shouldNotFilter(HttpServletRequest request) {
        return !ipBlockService.isEnabled() || !LoginRateLimitFilter.ruta(request).startsWith("/api/");
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        String ip = request.getRemoteAddr();
        if (ipBlockService.isDenied(ip)) {
            ipBlockService.auditarDenegacion(ip, LoginRateLimitFilter.ruta(request));
            escribir(response, HttpStatus.FORBIDDEN, 0, "Acceso no permitido desde esta red.");
            return;
        }
        if (LoginRateLimitFilter.grupo(request) != null) {
            long espera = ipBlockService.retryAfterSeconds(ip);
            if (espera > 0) {
                escribir(response, HttpStatus.TOO_MANY_REQUESTS, espera,
                        "Se detectaron demasiados intentos desde su red. Intente más tarde.");
                return;
            }
        }
        chain.doFilter(request, response);
    }

    private static void escribir(HttpServletResponse response, HttpStatus status, long esperaSegundos,
            String mensaje) throws IOException {
        Map<String, Object> body = SecurityResponses.body(SecurityResponses.IP_BLOCKED, mensaje);
        if (esperaSegundos > 0) {
            body.put("retryAfterSeconds", esperaSegundos);
            response.setHeader(HttpHeaders.RETRY_AFTER, String.valueOf(esperaSegundos));
        }
        response.setStatus(status.value());
        response.setContentType("application/json");
        response.setCharacterEncoding("UTF-8");
        response.getWriter().write(MAPPER.writeValueAsString(body));
    }
}
