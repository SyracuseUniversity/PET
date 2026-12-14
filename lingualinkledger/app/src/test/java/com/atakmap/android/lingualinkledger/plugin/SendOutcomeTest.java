package com.atakmap.android.lingualinkledger.plugin;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertTrue;
import static org.junit.Assert.fail;

import org.junit.Test;

import java.io.IOException;
import java.net.ConnectException;
import java.net.NoRouteToHostException;
import java.net.SocketException;
import java.net.SocketTimeoutException;
import java.net.UnknownHostException;
import java.security.cert.CertificateException;

import javax.net.ssl.SSLHandshakeException;
import javax.net.ssl.SSLPeerUnverifiedException;

/**
 * D94 (Corrections 3.37): what one write came to, judged from the gateway's
 * own answers (GatewayAnswers) and from the ways a request fails. Nothing
 * that may have reached the chain is ever NOT_SENT: the contract takes a
 * fingerprint twice, so a doubt must be checked before a second send.
 */
public class SendOutcomeTest {

    private static final String RUN = "0xad3e08148f3042360ae5b9bac0c269d21b5181dbe8f5834e6eae46babe54f0a5";

    @Test
    public void aWriteTheGatewayMadeIsSentWithItsRecordTransactionAndRun() {
        SendOutcome o = SendOutcome.answered(200, GatewayAnswers.CREATE_200);
        assertEquals(SendOutcome.Kind.SENT, o.kind);
        assertEquals(1, o.recordId);
        assertEquals(RUN, o.chainRun);
        // the gateway gives the transaction without 0x (GW-15)
        assertEquals("0x4396821c8dd592852811a9c943dadcb556133b87c7c64f162503889b8ee2481d", o.transaction);
        assertNull(o.reason);
        SendOutcome again = SendOutcome.answered(200, GatewayAnswers.CREATE_200_RUN2);
        assertEquals(SendOutcome.Kind.SENT, again.kind);
        assertFalse("a new run of the chain", RUN.equals(again.chainRun));
    }

    @Test
    public void theKeyRefusedIsNotSent() {
        SendOutcome o = SendOutcome.answered(401, GatewayAnswers.CREATE_401);
        assertEquals(SendOutcome.Kind.NOT_SENT, o.kind);
        assertEquals(SendOutcome.KEY_REFUSED, o.reason);
        assertFalse(o.chainRestarted);
    }

    @Test
    public void aRestartedChainIsNotSentAndSaysSo() {
        SendOutcome o = SendOutcome.answered(503, GatewayAnswers.CREATE_503);
        assertEquals(SendOutcome.Kind.NOT_SENT, o.kind);
        assertTrue(o.chainRestarted);
        assertEquals(SendOutcome.CHAIN_RESTARTED, o.reason);
    }

    @Test
    public void aGatewayErrorMayHaveReachedTheChain() {
        // a 500 can come after the transaction was sent (a receipt that never came)
        SendOutcome o = SendOutcome.answered(500, "{\"error\":\"Transaction not in the chain after 120 seconds\","
                + "\"success\":false}");
        assertEquals(SendOutcome.Kind.UNKNOWN, o.kind);
        assertTrue(o.reason, o.reason.contains("HTTP 500: Transaction not in the chain after 120 seconds"));
        assertTrue(o.reason, o.reason.endsWith("so the record may be on its chain."));
        assertEquals(SendOutcome.Kind.UNKNOWN, SendOutcome.answered(503, "<html>busy</html>").kind);
        assertEquals(SendOutcome.Kind.UNKNOWN, SendOutcome.answered(502, null).kind);
        // what the gateway said is cut to one short line
        String longError = GatewayAnswers.GET_RECORD_MISSING;
        assertTrue(SendOutcome.answered(500, longError).reason.length() < 260);
    }

    @Test
    public void anOddSuccessIsUnknown() {
        for (String body : new String[] {null, "", "not json", "[]", "{\"success\":false}",
                "{\"success\":true,\"record_id\":1}",
                "{\"success\":true,\"record_id\":0,\"chain_run\":\"0xab\"}",
                "{\"success\":true,\"record_id\":\"1\",\"chain_run\":\"0xab\"}",
                "{\"success\":true,\"record_id\":1,\"chain_run\":\"\"}"}) {
            SendOutcome o = SendOutcome.answered(200, body);
            assertEquals(String.valueOf(body), SendOutcome.Kind.UNKNOWN, o.kind);
            assertEquals(SendOutcome.ODD_ANSWER, o.reason);
        }
    }

    @Test
    public void aRefusalByTheRequestIsNotSent() {
        SendOutcome o = SendOutcome.answered(400, "{\"error\":\"bad request\"}");
        assertEquals(SendOutcome.Kind.NOT_SENT, o.kind);
        assertEquals("the gateway refused the request (HTTP 400: bad request).", o.reason);
        assertEquals(SendOutcome.Kind.NOT_SENT, SendOutcome.refused(GatewaySettings.NO_KEY).kind);
    }

    @Test
    public void failuresBeforeTheRequestLeftAreNotSent() {
        Throwable[] before = {
                new ConnectException("Failed to connect to /127.0.0.1:5443"),
                new UnknownHostException("gateway.invalid"),
                new NoRouteToHostException("no route"),
                new SocketTimeoutException("connect timed out"),
                new SocketTimeoutException("failed to connect to /192.0.2.10 (port 5443) after 10000ms"),
                new SSLHandshakeException("PKIX path building failed"),
                new SSLPeerUnverifiedException("Hostname 127.0.0.1 not verified"),
                new IOException("wrapped", new CertificateException("not from the CA")),
        };
        for (Throwable t : before) {
            SendOutcome o = SendOutcome.failed(t);
            assertEquals(t.toString(), SendOutcome.Kind.NOT_SENT, o.kind);
            assertTrue(o.reason, o.reason.startsWith(SendOutcome.UNREACHABLE));
        }
        assertEquals(SendOutcome.UNREACHABLE + GatewayHealth.NO_ANSWER,
                SendOutcome.failed(new ConnectException("refused")).reason);
    }

    @Test
    public void failuresThatMayComeAfterTheRequestAreUnknown() {
        Throwable[] after = {
                new SocketTimeoutException("timeout"),
                new SocketTimeoutException("Read timed out"),
                new SocketException("Connection reset"),
                new IOException("unexpected end of stream on http://127.0.0.1:5443/..."),
                new IOException(),
        };
        for (Throwable t : after) {
            SendOutcome o = SendOutcome.failed(t);
            assertEquals(t.toString(), SendOutcome.Kind.UNKNOWN, o.kind);
            assertEquals(SendOutcome.NO_ANSWER, o.reason);
        }
    }

    @Test
    public void aRecordReadBackGivesItsFingerprint() throws Exception {
        assertEquals("03dcfd46bc35483e6d525ee945ada8ac84cc72ff3db32ccfbfbc94e351107314",
                RecordAnswer.fingerprint(200, GatewayAnswers.GET_RECORD_200));
        assertEquals("03dcfd46bc35483e6d525ee945ada8ac84cc72ff3db32ccfbfbc94e351107314",
                RecordAnswer.fingerprint(200, GatewayAnswers.GET_RECORD_200.replace(
                        "\"fileHash\":\"03dc", "\"fileHash\":\"0x03DC")));
    }

    @Test
    public void noSuchRecordIsNone() throws Exception {
        assertNull(RecordAnswer.fingerprint(500, GatewayAnswers.GET_RECORD_MISSING));
    }

    @Test
    public void anyOtherAnswerToGetRecordStopsTheCheck() {
        Object[][] cases = {
                {500, "{\"error\":\"connection refused\",\"success\":false}"},
                {503, GatewayAnswers.HEALTH_503},
                {200, "{\"success\":true,\"record\":{\"fileHash\":\"short\"}}"},
                {200, "not json"},
                {404, ""},
        };
        for (Object[] c : cases) {
            try {
                RecordAnswer.fingerprint((Integer) c[0], (String) c[1]);
                fail("expected IOException for HTTP " + c[0] + " " + c[1]);
            } catch (IOException expected) {
                assertTrue(expected.getMessage(), expected.getMessage().contains("get-record"));
            }
        }
    }
}
