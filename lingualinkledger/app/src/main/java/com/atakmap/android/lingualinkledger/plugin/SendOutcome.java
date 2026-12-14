package com.atakmap.android.lingualinkledger.plugin;

import java.net.ConnectException;
import java.net.NoRouteToHostException;
import java.net.SocketTimeoutException;
import java.net.UnknownHostException;
import java.security.cert.CertificateException;
import java.util.Locale;
import java.util.Map;

import javax.net.ssl.SSLHandshakeException;
import javax.net.ssl.SSLPeerUnverifiedException;

/**
 * What one write to the gateway came to (D94; Corrections 3.37): SENT, with
 * the record's number, its transaction and the run of the chain it is on;
 * NOT_SENT, when nothing can have reached the chain, with the reason; or
 * UNKNOWN, when the request may have reached the chain but no clear answer
 * came back. A doubt is UNKNOWN, never NOT_SENT: the contract takes the
 * same fingerprint twice, so an UNKNOWN record is looked for on the chain
 * before it is sent again (Sender). A gateway error (HTTP 500) is UNKNOWN
 * too, as it can come after the transaction was sent. Plain Java, tested
 * on the PC with the gateway's own answers; BlockchainService makes the
 * request.
 */
final class SendOutcome {

    enum Kind {
        SENT, NOT_SENT, UNKNOWN
    }

    static final String KEY_REFUSED = "the gateway refused this phone's key (check Settings).";
    static final String CHAIN_RESTARTED = "the gateway's chain has restarted, so its records are gone: "
            + "the host must run ledger.sh up (or pet-mac.sh up) first.";
    static final String NO_ANSWER = "no answer came back from the gateway, so the record may be on its chain.";
    static final String ODD_ANSWER = "the gateway answered, but not as it should, so the record may be on its "
            + "chain.";
    static final String UNREACHABLE = "the gateway could not be reached: ";

    final Kind kind;
    /** SENT: the record's number on the chain; else -1. */
    final long recordId;
    /** SENT: the transaction, "0x" and hex; else null. */
    final String transaction;
    /** SENT: the run of the chain the record is on (the deploy block's hash, lower case); else null. */
    final String chainRun;
    /** NOT_SENT because the gateway's chain has restarted (HTTP 503, chain_restarted). */
    final boolean chainRestarted;
    /** NOT_SENT and UNKNOWN: why, in plain words; null when SENT. */
    final String reason;

    private SendOutcome(Kind kind, long recordId, String transaction, String chainRun, boolean chainRestarted,
                        String reason) {
        this.kind = kind;
        this.recordId = recordId;
        this.transaction = transaction;
        this.chainRun = chainRun;
        this.chainRestarted = chainRestarted;
        this.reason = reason;
    }

    static SendOutcome sent(long recordId, String transaction, String chainRun) {
        return new SendOutcome(Kind.SENT, recordId, transaction, chainRun, false, null);
    }

    static SendOutcome notSent(String reason) {
        return new SendOutcome(Kind.NOT_SENT, -1, null, null, false, reason);
    }

    static SendOutcome unknown(String reason) {
        return new SendOutcome(Kind.UNKNOWN, -1, null, null, false, reason);
    }

    /** No request was made: the settings refused it (GatewaySettings.writeRefusal), or TLS was not set up. */
    static SendOutcome refused(String why) {
        return notSent(why);
    }

    /** The gateway's answer to POST /create-record: its HTTP status and body. */
    static SendOutcome answered(int code, String body) {
        Map<?, ?> json = object(body);
        if (code >= 200 && code < 300) {
            if (json == null || !Boolean.TRUE.equals(json.get("success")))
                return unknown(ODD_ANSWER);
            Object id = json.get("record_id");
            Object run = json.get("chain_run");
            Object tx = json.get("transaction_hash");
            if (!(id instanceof Long) || (Long) id < 1 || !(run instanceof String) || ((String) run).isEmpty())
                return unknown(ODD_ANSWER);
            return sent((Long) id, tx instanceof String ? hex((String) tx) : null,
                    ((String) run).toLowerCase(Locale.ROOT));
        }
        if (code == 401)
            return notSent(KEY_REFUSED);
        if (code == 503 && json != null && "chain_restarted".equals(json.get("error")))
            return new SendOutcome(Kind.NOT_SENT, -1, null, null, true, CHAIN_RESTARTED);
        String said = json == null ? null : said(json);
        if (code >= 500)
            return unknown("the gateway answered with an error (HTTP " + code + (said != null ? ": " + said : "")
                    + "), so the record may be on its chain.");
        return notSent("the gateway refused the request (HTTP " + code + (said != null ? ": " + said : "") + ").");
    }

    /** The request failed (OkHttp threw): NOT_SENT only if it failed before it could leave the phone. */
    static SendOutcome failed(Throwable e) {
        if (beforeTheRequest(e))
            return notSent(UNREACHABLE + GatewayHealth.reason(e));
        return unknown(NO_ANSWER);
    }

    /**
     * Whether a failure came before the request could leave the phone: no
     * connection made (refused, no such host, no route, the connection timed
     * out), or the gateway's certificate refused during the handshake.
     * Anything else, a read timeout among them, may come after.
     */
    static boolean beforeTheRequest(Throwable e) {
        for (Throwable t = e; t != null; t = t.getCause()) {
            if (t instanceof SSLHandshakeException || t instanceof SSLPeerUnverifiedException
                    || t instanceof CertificateException)
                return true;
            if (t.getCause() == t)
                break;
        }
        if (e instanceof ConnectException || e instanceof UnknownHostException || e instanceof NoRouteToHostException)
            return true;
        if (e instanceof SocketTimeoutException) {
            // "connect timed out", or Android's "failed to connect to ... after 10000ms";
            // a read timeout says "timeout" or "Read timed out"
            String m = String.valueOf(e.getMessage()).toLowerCase(Locale.ROOT);
            return m.contains("connect");
        }
        return false;
    }

    /** The gateway gives transaction hashes without "0x" (GW-15): shown with it. */
    static String hex(String h) {
        String t = h.trim().toLowerCase(Locale.ROOT);
        return t.startsWith("0x") ? t : "0x" + t;
    }

    private static Map<?, ?> object(String body) {
        try {
            Object parsed = Json.parse(body == null ? "" : body);
            return parsed instanceof Map ? (Map<?, ?>) parsed : null;
        } catch (RuntimeException e) {
            return null;
        }
    }

    /** What the gateway said, if anything, cut to one short line. */
    private static String said(Map<?, ?> json) {
        Object m = json.get("message");
        if (!(m instanceof String) || ((String) m).isEmpty())
            m = json.get("error");
        if (!(m instanceof String) || ((String) m).trim().isEmpty())
            return null;
        String s = ((String) m).trim().replaceAll("\\s+", " ");
        return s.length() > 160 ? s.substring(0, 157) + "..." : s;
    }
}
