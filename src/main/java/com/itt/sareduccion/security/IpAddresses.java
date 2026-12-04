package com.itt.sareduccion.security;

import java.net.InetAddress;
import java.net.UnknownHostException;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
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

    /**
     * Interpreta una lista separada por comas de IPs o rangos CIDR
     * ({@code 10.0.0.0/8}, {@code 2001:db8::/32}). Una entrada invalida es un
     * error de configuracion y detiene el arranque.
     */
    public static List<Rango> parseRangos(String lista) {
        if (lista == null || lista.trim().isEmpty()) {
            return Collections.emptyList();
        }
        List<Rango> rangos = new ArrayList<>();
        for (String entrada : lista.split(",")) {
            String valor = entrada.trim();
            if (!valor.isEmpty() && !valor.startsWith("#")) {
                rangos.add(Rango.parse(valor));
            }
        }
        return Collections.unmodifiableList(rangos);
    }

    /** {@code true} si la IP pertenece a alguno de los rangos. */
    public static boolean pertenece(String ip, List<Rango> rangos) {
        if (rangos.isEmpty()) {
            return false;
        }
        byte[] bytes = parseLiteral(ip);
        if (bytes == null) {
            return false;
        }
        for (Rango rango : rangos) {
            if (rango.contiene(bytes)) {
                return true;
            }
        }
        return false;
    }

    /** Rango de direcciones en notacion CIDR (una IP sola es /32 o /128). */
    public static final class Rango {
        private final byte[] red;
        private final int prefijo;
        private final String texto;

        private Rango(byte[] red, int prefijo, String texto) {
            this.red = red;
            this.prefijo = prefijo;
            this.texto = texto;
        }

        static Rango parse(String valor) {
            int barra = valor.indexOf('/');
            String ip = barra < 0 ? valor : valor.substring(0, barra);
            byte[] bytes = parseLiteral(ip);
            if (bytes == null) {
                throw new IllegalArgumentException("IP o rango CIDR no valido: " + valor);
            }
            int maximo = bytes.length * 8;
            int prefijo = maximo;
            if (barra >= 0) {
                try {
                    prefijo = Integer.parseInt(valor.substring(barra + 1).trim());
                } catch (NumberFormatException exception) {
                    throw new IllegalArgumentException("Prefijo CIDR no valido: " + valor);
                }
                if (prefijo < 0 || prefijo > maximo) {
                    throw new IllegalArgumentException("Prefijo CIDR fuera de rango: " + valor);
                }
            }
            return new Rango(bytes, prefijo, valor);
        }

        boolean contiene(byte[] direccion) {
            if (direccion.length != red.length) {
                return false;
            }
            int bytesCompletos = prefijo / 8;
            for (int i = 0; i < bytesCompletos; i++) {
                if (direccion[i] != red[i]) {
                    return false;
                }
            }
            int bitsRestantes = prefijo % 8;
            if (bitsRestantes == 0) {
                return true;
            }
            int mascara = (0xff << (8 - bitsRestantes)) & 0xff;
            return (direccion[bytesCompletos] & mascara) == (red[bytesCompletos] & mascara);
        }

        @Override
        public String toString() {
            return texto;
        }
    }
}
