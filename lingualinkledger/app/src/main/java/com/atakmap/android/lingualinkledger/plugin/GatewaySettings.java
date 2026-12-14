package com.atakmap.android.lingualinkledger.plugin;

import java.io.ByteArrayInputStream;
import java.net.URI;
import java.net.URISyntaxException;
import java.nio.charset.StandardCharsets;
import java.security.cert.Certificate;
import java.security.cert.CertificateException;
import java.security.cert.CertificateFactory;
import java.security.cert.X509Certificate;
import java.util.Arrays;
import java.util.Collection;
import java.util.Collections;
import java.util.Date;
import java.util.HashSet;
import java.util.Locale;
import java.util.Set;
import java.util.regex.Pattern;

/**
 * The gateway's settings (A3a; GW-01's minimum, D72, 4; Handoff 2 Section
 * 9, THE PHONE AND THE GATEWAY): its address, this phone's key and the demo
 * CA's certificate. Plain Java, so every rule is tested on the PC;
 * GatewayPrefs reads the values from ATAK's default preferences, where a
 * host's connection package can set them (Corrections 3.25).
 *
 * Empty by default, and then nothing is sent (D45). The address is HTTPS
 * only and nothing but a host and port; the retired hosts and their
 * subdomains are refused (D19, layer 4). A read needs the address and the
 * CA; a write also needs this phone's key, sent in X-PET-Key.
 */
final class GatewaySettings {

    /** Keys in ATAK's default preferences (a .pref's com.atakmap.app_preferences block). */
    static final String PREF_ADDRESS = "pet_gateway_address";
    static final String PREF_KEY = "pet_gateway_key";
    static final String PREF_CA = "pet_gateway_ca";

    static final String NOT_SET = "No gateway is set up yet: records stay on this phone.";
    static final String NOT_HTTPS = "The gateway address must start with https://";
    static final String BAD_ADDRESS = "The gateway address must be https:// and a host, "
            + "with a port if needed, and nothing else.";
    static final String RETIRED = "The gateway address names a retired host, so it is refused.";
    static final String NO_CA = "The gateway's certificate authority is not set up.";
    static final String BAD_CA = "The gateway's certificate authority is not one readable certificate.";
    static final String NOT_A_CA = "The gateway's certificate authority is a server certificate, not a CA.";
    static final String CA_DATES = "The gateway's certificate authority has expired or is not valid yet.";
    static final String NO_KEY = "This phone's gateway key is not set up, so nothing can be sent.";
    static final String BAD_KEY = "This phone's gateway key must be 16 to 128 letters and digits.";

    /**
     * D19, layer 4: the SHA-256 of each retired host's name, so neither name
     * is in the sources or the APK (layer 1's build gate and layer 3's scan
     * look for them). GatewaySettingsTest checks these against build.gradle's
     * forbiddenHosts.
     */
    private static final Set<String> RETIRED_HOSTS = Collections.unmodifiableSet(new HashSet<>(Arrays.asList(
            "e086b74fd928e37ac3493cc2883f9550077ad37dfa1463beec5ea87fedc5d10c",
            "ac8a393c29875febef08b3f2f9c19bb1365254360dbebcf4aafa329e23e02796")));

    /** The gateway refuses a key under 16 characters; PET's are 32 letters and digits. */
    private static final Pattern KEY = Pattern.compile("[A-Za-z0-9]{16,128}");

    /** "https://host" or "https://host:port", with no trailing slash; null unless usable. */
    final String address;
    /** This phone's key; null unless usable. */
    final String key;
    /** The only CA the gateway's certificate may come from; null unless usable. */
    final X509Certificate ca;
    private final String readRefusal;
    private final String writeRefusal;

    private GatewaySettings(String address, String key, X509Certificate ca,
                            String readRefusal, String writeRefusal) {
        this.address = address;
        this.key = key;
        this.ca = ca;
        this.readRefusal = readRefusal;
        this.writeRefusal = writeRefusal;
    }

    /** The settings as given (each value may be null), with the CA's dates judged at now. */
    static GatewaySettings of(String address, String key, String caPem, Date now) {
        String addressProblem = null;
        String usableAddress = null;
        String a = trimmed(address);
        if (a == null) {
            addressProblem = NOT_SET;
        } else {
            try {
                usableAddress = normalizeAddress(a);
            } catch (IllegalArgumentException e) {
                addressProblem = e.getMessage();
            }
        }

        String caProblem = null;
        X509Certificate usableCa = null;
        String pem = trimmed(caPem);
        if (pem == null) {
            caProblem = NO_CA;
        } else {
            try {
                usableCa = readCa(pem, now);
            } catch (IllegalArgumentException e) {
                caProblem = e.getMessage();
            }
        }

        String k = trimmed(key);
        String keyProblem = keyProblem(k);

        String read = addressProblem != null ? addressProblem : caProblem;
        String write = read != null ? read : keyProblem;
        return new GatewaySettings(addressProblem == null ? usableAddress : null,
                keyProblem == null ? k : null, caProblem == null ? usableCa : null, read, write);
    }

    /** Why nothing may be read from the gateway, or null when it may. */
    String readRefusal() {
        return readRefusal;
    }

    /** Why nothing may be written to the gateway, or null when it may. */
    String writeRefusal() {
        return writeRefusal;
    }

    /** The address and path, e.g. url("/health"). Only once the address is usable. */
    String url(String path) {
        if (address == null)
            throw new IllegalStateException(readRefusal);
        return address + path;
    }

    /** The address's host and port, as Status shows it; null unless usable. */
    String host() {
        return address == null ? null : address.substring("https://".length());
    }

    /** Why key cannot be this phone's key (NO_KEY, BAD_KEY), or null when it can. Trimmed first. */
    static String keyProblem(String key) {
        String k = trimmed(key);
        if (k == null)
            return NO_KEY;
        return KEY.matcher(k).matches() ? null : BAD_KEY;
    }

    static Set<String> retiredHostHashes() {
        return RETIRED_HOSTS;
    }

    /** Never shows the key. */
    @Override
    public String toString() {
        return "GatewaySettings[address=" + (address != null ? address : "not usable")
                + ", key=" + (key != null ? "set" : "not usable")
                + ", ca=" + (ca != null ? ca.getSubjectX500Principal().getName() : "not usable") + "]";
    }

    private static String normalizeAddress(String given) {
        if (!given.toLowerCase(Locale.ROOT).startsWith("https://"))
            throw new IllegalArgumentException(NOT_HTTPS);
        for (int i = 0; i < given.length(); i++) {
            char c = given.charAt(i);
            if (c < 0x21 || c > 0x7e) // spaces, control characters, anything not ASCII
                throw new IllegalArgumentException(BAD_ADDRESS);
        }
        URI uri;
        try {
            uri = new URI(given);
        } catch (URISyntaxException e) {
            throw new IllegalArgumentException(BAD_ADDRESS);
        }
        String path = uri.getRawPath();
        if (uri.getHost() == null || uri.getRawUserInfo() != null || uri.getRawQuery() != null
                || uri.getRawFragment() != null || given.contains("?") || given.contains("#")
                || !(path == null || path.isEmpty() || path.equals("/")))
            throw new IllegalArgumentException(BAD_ADDRESS);
        int port = uri.getPort();
        if (port != -1 && (port < 1 || port > 65535))
            throw new IllegalArgumentException(BAD_ADDRESS);
        String host = uri.getHost().toLowerCase(Locale.ROOT);
        if (host.endsWith("."))
            host = host.substring(0, host.length() - 1);
        if (host.isEmpty() || host.endsWith("."))
            throw new IllegalArgumentException(BAD_ADDRESS);
        if (isRetired(host))
            throw new IllegalArgumentException(RETIRED);
        return "https://" + host + (port != -1 ? ":" + port : "");
    }

    /** The host itself, or any name it is a subdomain of, is a retired host. */
    private static boolean isRetired(String host) {
        for (String name = host; ; ) {
            if (RETIRED_HOSTS.contains(ToolRecords.sha256(name.getBytes(StandardCharsets.US_ASCII))))
                return true;
            int dot = name.indexOf('.');
            if (dot < 0)
                return false;
            name = name.substring(dot + 1);
        }
    }

    private static X509Certificate readCa(String pem, Date now) {
        // A .pref entry may indent the PEM; every line is trimmed, so the
        // JVM's and Android's certificate factories read the same text
        StringBuilder canonical = new StringBuilder();
        for (String line : pem.split("\r?\n|\r")) {
            if (!line.trim().isEmpty())
                canonical.append(line.trim()).append('\n');
        }
        Collection<? extends Certificate> certs;
        try {
            certs = CertificateFactory.getInstance("X.509").generateCertificates(
                    new ByteArrayInputStream(canonical.toString().getBytes(StandardCharsets.US_ASCII)));
        } catch (CertificateException | RuntimeException e) {
            throw new IllegalArgumentException(BAD_CA);
        }
        if (certs.size() != 1 || !(certs.iterator().next() instanceof X509Certificate))
            throw new IllegalArgumentException(BAD_CA);
        X509Certificate ca = (X509Certificate) certs.iterator().next();
        if (ca.getBasicConstraints() < 0)
            throw new IllegalArgumentException(NOT_A_CA);
        try {
            ca.checkValidity(now);
        } catch (CertificateException e) {
            throw new IllegalArgumentException(CA_DATES);
        }
        return ca;
    }

    private static String trimmed(String s) {
        if (s == null)
            return null;
        String t = s.trim();
        return t.isEmpty() ? null : t;
    }
}
