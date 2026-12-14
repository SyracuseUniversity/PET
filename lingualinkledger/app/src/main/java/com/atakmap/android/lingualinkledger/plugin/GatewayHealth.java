package com.atakmap.android.lingualinkledger.plugin;

import java.net.ConnectException;
import java.net.NoRouteToHostException;
import java.net.SocketTimeoutException;
import java.net.UnknownHostException;
import java.security.cert.CertPathValidatorException;
import java.security.cert.CertificateException;
import java.security.cert.CertificateExpiredException;
import java.security.cert.CertificateNotYetValidException;
import java.util.Locale;
import java.util.Map;

import javax.net.ssl.SSLException;
import javax.net.ssl.SSLPeerUnverifiedException;

/**
 * What one health check found (D85, b): the gateway reachable, with its
 * chain ID and name, or not reachable, with a plain reason; and when.
 * Plain Java, so every reason is tested on the PC; BlockchainService makes
 * the request. The gateway's /health answer is read with the plugin's own
 * Json reader (org.json is a stub in unit tests). D94: also the run of the
 * gateway's chain and how many records it holds (for the check before a
 * second send), and whether the gateway said its chain has restarted.
 */
final class GatewayHealth {

    static final String CERT_NAME = "certificate error: the gateway's certificate does not name this address.";
    static final String CERT_DATES = "certificate error: the gateway's certificate has expired or is not valid yet.";
    static final String CERT_CA = "certificate error: the gateway's certificate is not from this phone's "
            + "certificate authority.";
    static final String NO_ANSWER = "nothing answered at that address and port.";
    static final String TIMED_OUT = "it did not answer in time.";
    static final String NOT_FOUND = "the address was not found.";
    static final String NO_ROUTE = "this phone has no route to that address.";
    static final String UNREADABLE = "it answered, but not as a PET gateway does.";
    static final String NOT_CONNECTED = "it answered, but it is not connected to its chain.";
    static final String CHAIN_RESTARTED = "its chain has restarted, so its records are gone: the host must run "
            + "ledger.sh up (or pet-mac.sh up).";

    final boolean reachable;
    /** The chain's ID and name when reachable; else null. */
    final Long chainId;
    final String chainName;
    /** D94: the run of the chain when reachable (the deploy block's hash, lower case); else null. */
    final String chainRun;
    /** D94: how many records the chain holds when reachable; else -1. */
    final long totalRecords;
    /** D94: the gateway said its chain has restarted (HTTP 503, chain_restarted). */
    final boolean chainRestarted;
    /** Why it is not reachable; null when it is. */
    final String reason;
    final long checkedAtMs;

    private GatewayHealth(boolean reachable, Long chainId, String chainName, String chainRun, long totalRecords,
                          boolean chainRestarted, String reason, long checkedAtMs) {
        this.reachable = reachable;
        this.chainId = chainId;
        this.chainName = chainName;
        this.chainRun = chainRun;
        this.totalRecords = totalRecords;
        this.chainRestarted = chainRestarted;
        this.reason = reason;
        this.checkedAtMs = checkedAtMs;
    }

    /** From the body of a 2xx answer to GET /health. */
    static GatewayHealth answered(String body, long nowMs) {
        Object parsed;
        try {
            parsed = Json.parse(body == null ? "" : body);
        } catch (RuntimeException e) {
            return notReachable(UNREADABLE, nowMs);
        }
        if (!(parsed instanceof Map))
            return notReachable(UNREADABLE, nowMs);
        Map<?, ?> health = (Map<?, ?>) parsed;
        Object id = health.get("chain_id");
        if (!Boolean.TRUE.equals(health.get("connected")) || !"healthy".equals(health.get("status")))
            return notReachable(NOT_CONNECTED, nowMs);
        if (!(id instanceof Long))
            return notReachable(UNREADABLE, nowMs);
        Object name = health.get("chain_name");
        Object run = health.get("chain_run");
        Object total = health.get("total_records");
        return new GatewayHealth(true, (Long) id, name instanceof String ? (String) name : null,
                run instanceof String && !((String) run).isEmpty() ? ((String) run).toLowerCase(Locale.ROOT) : null,
                total instanceof Long ? (Long) total : -1, false, null, nowMs);
    }

    /** An answer other than 2xx. */
    static GatewayHealth httpError(int code, long nowMs) {
        return notReachable("it answered with HTTP " + code + ".", nowMs);
    }

    /** An answer other than 2xx, with its body: D94's 503 says the chain has restarted. */
    static GatewayHealth httpError(int code, String body, long nowMs) {
        if (code == 503) {
            try {
                Object parsed = Json.parse(body == null ? "" : body);
                if (parsed instanceof Map && "chain_restarted".equals(((Map<?, ?>) parsed).get("status")))
                    return new GatewayHealth(false, null, null, null, -1, true, CHAIN_RESTARTED, nowMs);
            } catch (RuntimeException e) {
                // not the gateway's JSON: an ordinary HTTP error
            }
        }
        return httpError(code, nowMs);
    }

    /** The request failed (OkHttp's onFailure). */
    static GatewayHealth failed(Throwable e, long nowMs) {
        return notReachable(reason(e), nowMs);
    }

    /** No request was made: the settings refused it, or TLS could not be set up. */
    static GatewayHealth notReachable(String reason, long nowMs) {
        return new GatewayHealth(false, null, null, null, -1, false, reason, nowMs);
    }

    /** A plain reason for a failed request; certificate errors first, wherever they are in the causes. */
    static String reason(Throwable e) {
        for (Throwable t = e; t != null; t = t.getCause()) {
            if (t instanceof SSLPeerUnverifiedException)
                return CERT_NAME; // OkHttp: the certificate does not name the host
            if (t instanceof CertificateExpiredException || t instanceof CertificateNotYetValidException)
                return CERT_DATES;
            if (t instanceof CertPathValidatorException || t instanceof CertificateException)
                return CERT_CA;
            if (t.getCause() == t)
                break;
        }
        if (e instanceof SSLException)
            return "a TLS error (" + e.getClass().getSimpleName() + ").";
        if (e instanceof ConnectException)
            return NO_ANSWER;
        if (e instanceof SocketTimeoutException)
            return TIMED_OUT;
        if (e instanceof UnknownHostException)
            return NOT_FOUND;
        if (e instanceof NoRouteToHostException)
            return NO_ROUTE;
        return "a network error (" + (e == null ? "unknown" : e.getClass().getSimpleName()) + ").";
    }
}
