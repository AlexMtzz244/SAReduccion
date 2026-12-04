package com.itt.sareduccion.security;

import java.net.InetAddress;
import java.net.UnknownHostException;
import java.util.Locale;

/** Utilidades para tratar la IP de origen de una peticion. */
public final class IpAddresses {

    private static final String DESCONOCIDA = "unknown";

    private IpAddresses() {
    }

    /**
     * Clave con la que se agrupan las peticiones de un mismo cliente.
     *
     * <p>IPv4 se usa tal cual. En IPv6 se usa el prefijo {@code /64}: un
     * proveedor asigna normalmente un /64 completo a cada cliente, asi que
     * rotar entre direcciones del mismo /64 no debe servir para evadir los
     * limites.
     */
    public static String clientKey(String ip) {
        if (ip == null || ip.trim().isEmpty()) {
            return DESCONOCIDA;
        }
        String valor = ip.trim();
        if (valor.indexOf(':') < 0) {
            return valor;
        }
        byte[] bytes = parseLiteral(valor);
        if (bytes == null) {
            return valor.toLowerCase(Locale.ROOT);
        }
        if (bytes.length == 4) {
            // IPv4 mapeada en IPv6 (::ffff:a.b.c.d): misma clave que la IPv4.
            return (bytes[0] & 0xff) + "." + (bytes[1] & 0xff) + "." + (bytes[2] & 0xff) + "." + (bytes[3] & 0xff);
        }
        StringBuilder prefijo = new StringBuilder();
        for (int i = 0; i < 8; i += 2) {
            prefijo.append(Integer.toHexString(((bytes[i] & 0xff) << 8) | (bytes[i + 1] & 0xff))).append(':');
        }
        return prefijo.append(":/64").toString();
    }

    /**
     * Convierte una IP literal (IPv4 o IPv6) en bytes sin consultar DNS.
     *
     * @return los bytes de la direccion, o {@code null} si no es una IP literal.
     */
    static byte[] parseLiteral(String ip) {
        if (ip == null) {
            return null;
        }
        String valor = ip.trim();
        if (valor.startsWith("[") && valor.endsWith("]")) {
            valor = valor.substring(1, valor.length() - 1);
        }
        int zona = valor.indexOf('%');
        if (zona >= 0) {
            valor = valor.substring(0, zona);
        }
        if (valor.isEmpty()) {
            return null;
        }
        if (valor.indexOf(':') < 0 && !valor.matches("\\d{1,3}(\\.\\d{1,3}){3}")) {
            // Ni IPv4 ni IPv6 literal: nunca se resuelve como nombre de host.
            return null;
        }
        try {
            return InetAddress.getByName(valor).getAddress();
        } catch (UnknownHostException | SecurityException exception) {
            return null;
        }
    }
}
