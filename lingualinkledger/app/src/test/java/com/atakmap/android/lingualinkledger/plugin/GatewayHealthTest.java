package com.atakmap.android.lingualinkledger.plugin;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertTrue;
import static org.junit.Assert.fail;

import org.junit.Test;

import java.io.IOException;
import java.net.ConnectException;
import java.net.InetAddress;
import java.net.Proxy;
import java.net.ServerSocket;
import java.net.Socket;
import java.net.SocketTimeoutException;
import java.net.URL;
import java.net.UnknownHostException;
import java.security.cert.CertificateExpiredException;

import javax.net.ssl.HttpsURLConnection;
import javax.net.ssl.SSLHandshakeException;
import javax.net.ssl.SSLPeerUnverifiedException;
import javax.net.ssl.X509TrustManager;

/**
 * A health check's result (D85, b): the gateway's real /health answer, the
 * answers that are not a reachable gateway, and a plain reason for each kind
 * of failure, real ones on 127.0.0.1 among them.
 */
public class GatewayHealthTest {

    /** The gateway's answer in B1's acceptance, 26 Oct (Corrections 3.22). */
    static final String HEALTH = "{\"account\":\"0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266\",\"chain_id\":31337,"
            + "\"chain_name\":\"Hardhat\",\"connected\":true,\"contract_address\":"
            + "\"0x5FbDB2315678afecb367f032d93F642f64180aa3\",\"eth_balance\":9999.997920690292,"
            + "\"eth_balance_formatted\":\"9999.997921 ETH\",\"latest_block\":1,\"status\":\"healthy\","
            + "\"total_records\":0}";

    @Test
    public void theGatewaysAnswerIsReachableWithItsChain() {
        GatewayHealth h = GatewayHealth.answered(HEALTH, 1000L);
        assertTrue(h.reachable);
        assertEquals(Long.valueOf(31337), h.chainId);
        assertEquals("Hardhat", h.chainName);
        assertNull(h.reason);
        assertEquals(1000L, h.checkedAtMs);
    }

    /** D94: the run of the chain and its records, from the gateway's own answer (GatewayAnswers). */
    @Test
    public void theRunOfTheChainAndItsRecords() {
        GatewayHealth h = GatewayHealth.answered(GatewayAnswers.HEALTH_200, 1000L);
        assertTrue(h.reachable);
        assertEquals("0xad3e08148f3042360ae5b9bac0c269d21b5181dbe8f5834e6eae46babe54f0a5", h.chainRun);
        assertEquals(0, h.totalRecords);
        assertFalse(h.chainRestarted);
        GatewayHealth older = GatewayHealth.answered(HEALTH, 1000L); // before D94: no run
        assertTrue(older.reachable);
        assertNull(older.chainRun);
        GatewayHealth upper = GatewayHealth.answered(GatewayAnswers.HEALTH_200.replace("0xad3e", "0xAD3E"), 0);
        assertTrue(upper.chainRun.startsWith("0xad3e"));
    }

    /** D94: a 503 saying the chain restarted under the gateway. */
    @Test
    public void aRestartedChainIsNotReachableAndSaysSo() {
        GatewayHealth h = GatewayHealth.httpError(503, GatewayAnswers.HEALTH_503, 1000L);
        assertFalse(h.reachable);
        assertTrue(h.chainRestarted);
        assertEquals(GatewayHealth.CHAIN_RESTARTED, h.reason);
        GatewayHealth other = GatewayHealth.httpError(503, "<html>busy</html>", 1000L);
        assertFalse(other.chainRestarted);
        assertEquals("it answered with HTTP 503.", other.reason);
        assertEquals("it answered with HTTP 500.", GatewayHealth.httpError(500, GatewayAnswers.HEALTH_503, 0).reason);
    }

    @Test
    public void otherAnswersAreNotReachable() {
        assertEquals(GatewayHealth.NOT_CONNECTED, GatewayHealth.answered(
                HEALTH.replace("\"connected\":true", "\"connected\":false"), 0).reason);
        assertEquals(GatewayHealth.NOT_CONNECTED,
                GatewayHealth.answered("{\"status\":\"error\",\"message\":\"x\"}", 0).reason);
        assertEquals(GatewayHealth.UNREADABLE, GatewayHealth.answered(
                HEALTH.replace("\"chain_id\":31337", "\"chain_id\":\"31337\""), 0).reason);
        for (String body : new String[] {null, "", "<html>hello</html>", "[1,2]", "{\"status\":"})
            assertEquals(String.valueOf(body), GatewayHealth.UNREADABLE, GatewayHealth.answered(body, 0).reason);
        GatewayHealth http = GatewayHealth.httpError(502, 0);
        assertFalse(http.reachable);
        assertEquals("it answered with HTTP 502.", http.reason);
    }

    @Test
    public void eachFailureHasAPlainReason() {
        assertEquals(GatewayHealth.CERT_NAME, GatewayHealth.reason(
                new SSLPeerUnverifiedException("Hostname 127.0.0.1 not verified")));
        SSLHandshakeException expired = new SSLHandshakeException("expired");
        expired.initCause(new CertificateExpiredException("NotAfter"));
        assertEquals(GatewayHealth.CERT_DATES, GatewayHealth.reason(expired));
        assertEquals(GatewayHealth.NO_ANSWER, GatewayHealth.reason(new ConnectException("refused")));
        assertEquals(GatewayHealth.TIMED_OUT, GatewayHealth.reason(new SocketTimeoutException("timeout")));
        assertEquals(GatewayHealth.NOT_FOUND, GatewayHealth.reason(new UnknownHostException("x")));
        assertEquals("a TLS error (SSLHandshakeException).",
                GatewayHealth.reason(new SSLHandshakeException("protocol")));
        assertEquals("a network error (IOException).", GatewayHealth.reason(new IOException("x")));
    }

    @Test
    public void aServerFromAnotherCaIsACertificateError() throws Exception {
        X509TrustManager trust = GatewayTls.trustOnly(GatewaySettingsTest.certificate("test-ca.pem"));
        try (GatewayTlsTest.OneRequestServer server = new GatewayTlsTest.OneRequestServer("server-other.p12")) {
            HttpsURLConnection c = (HttpsURLConnection) new URL("https://127.0.0.1:" + server.port + "/health")
                    .openConnection(Proxy.NO_PROXY);
            c.setSSLSocketFactory(GatewayTls.socketFactory(trust));
            c.setConnectTimeout(5000);
            c.setReadTimeout(5000);
            c.getResponseCode();
            fail("must be refused");
        } catch (IOException e) {
            assertEquals(GatewayHealth.CERT_CA, GatewayHealth.reason(e));
        }
    }

    @Test
    public void nothingListeningIsNoAnswer() throws Exception {
        int port;
        try (ServerSocket s = new ServerSocket(0, 1, InetAddress.getByName("127.0.0.1"))) {
            port = s.getLocalPort();
        } // closed: nothing listens there now
        try (Socket s = new Socket()) {
            s.connect(new java.net.InetSocketAddress("127.0.0.1", port), 5000);
            fail("must be refused");
        } catch (IOException e) {
            assertEquals(GatewayHealth.NO_ANSWER, GatewayHealth.reason(e));
        }
    }
}
