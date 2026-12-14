package com.atakmap.android.lingualinkledger.plugin;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertTrue;

import org.junit.Test;

/**
 * D94 (Corrections 3.37): what the app says after a save, under each event
 * in Saved batches, in Status (counting only events saved since the gateway
 * was set up, c), and after Send unsent.
 */
public class SendTextTest {

    private static final long T = SendLogTest.T;

    @Test
    public void afterASave() {
        assertEquals(SendText.NO_GATEWAY, SendText.afterSave(null, false));
        assertEquals(SendText.BEFORE_GATEWAY, SendText.afterSave(null, true));
        assertEquals("Sent to the gateway: record 1 on its chain, transaction 0x4396821c...481d.",
                SendText.afterSave(SendOutcome.answered(200, GatewayAnswers.CREATE_200), true));
        String refused = SendText.afterSave(SendOutcome.answered(401, GatewayAnswers.CREATE_401), true);
        assertEquals("Not sent: " + SendOutcome.KEY_REFUSED + " " + SendText.LATER, refused);
        String unknown = SendText.afterSave(SendOutcome.failed(new java.net.SocketTimeoutException("timeout")), true);
        assertEquals("Sent, but " + SendOutcome.NO_ANSWER + " " + SendText.CHECKED_FIRST, unknown);
    }

    @Test
    public void underEachEvent() {
        SendLog log = SendLog.empty();
        assertNull("no gateway: nothing to say", SendText.event(log, SendLogTest.event(1)));
        log.observe(SendLogTest.GW, 1);
        assertEquals("Gateway: kept on this phone only (saved before this gateway was set up).",
                SendText.event(log, SendLogTest.event(1)));
        assertEquals("Gateway: not sent yet.", SendText.event(log, SendLogTest.event(2)));
        log.record(SendLogTest.event(2), SendLogTest.sent(7, SendLogTest.RUN1), "127.0.0.1:5443", T);
        assertEquals("Gateway: on its chain, record 7 (127.0.0.1:5443, " + UtcTime.format(T) + ").",
                SendText.event(log, SendLogTest.event(2)));
        log.record(SendLogTest.event(3), SendOutcome.notSent(SendOutcome.KEY_REFUSED), "127.0.0.1:5443", T);
        assertEquals("Gateway: not sent: " + SendOutcome.KEY_REFUSED, SendText.event(log, SendLogTest.event(3)));
        log.record(SendLogTest.event(4), SendOutcome.unknown(SendOutcome.NO_ANSWER), "127.0.0.1:5443", T);
        assertTrue(SendText.event(log, SendLogTest.event(4)).startsWith("Gateway: not known whether it reached"));
        log.seeRun(SendLogTest.RUN2);
        assertEquals("Gateway: needs sending again: the chain it was sent to (record 7) has restarted since.",
                SendText.event(log, SendLogTest.event(2)));
    }

    @Test
    public void statusCountsOnlyWhatWasSavedSinceTheGateway() {
        SendLog log = SendLog.empty();
        assertEquals("Nothing is sent: no gateway is set up.", SendText.counts(log, log.counts(SendLogTest.events(3))));
        log.observe(SendLogTest.GW, 10);
        String none = SendText.counts(log, log.counts(SendLogTest.events(10)));
        assertTrue(none, none.startsWith("Saved since this gateway was set up: 0. On its chain: 0.\n"));
        assertFalse(none, none.contains("Send unsent"));
        assertTrue(none, none.endsWith("Earlier records, and the tools' records, stay on this phone only."));
        log.record(SendLogTest.event(11), SendLogTest.sent(1, SendLogTest.RUN1), "h", T);
        log.record(SendLogTest.event(12), SendOutcome.notSent("x"), "h", T);
        log.record(SendLogTest.event(13), SendOutcome.unknown("y"), "h", T);
        String some = SendText.counts(log, log.counts(SendLogTest.events(14)));
        assertEquals("Saved since this gateway was set up: 4. On its chain: 1. Not sent: 2. Not known whether "
                + "they reached it: 1.\nSend unsent sends them, looking for each on the chain first.\n"
                + "Earlier records, and the tools' records, stay on this phone only.", some);
        log.seeRun(SendLogTest.RUN2);
        String again = SendText.counts(log, log.counts(SendLogTest.events(14)));
        assertTrue(again, again.contains("On its chain: 0. Not sent: 2. Need sending again, as the chain has "
                + "restarted: 1."));
    }

    @Test
    public void afterSendUnsent() {
        assertEquals("Nothing needed sending.", SendText.result(new Sender.Result(0, 0, null)));
        assertEquals("Sent: 3. Already on the chain, so not sent again: 1.",
                SendText.result(new Sender.Result(1, 3, null)));
        assertEquals("Sent: 1.\n\nStopped: " + SendOutcome.NO_ANSWER,
                SendText.result(new Sender.Result(0, 1, SendOutcome.NO_ANSWER)));
        assertEquals("Stopped: the gateway is not reachable: x",
                SendText.result(new Sender.Result(0, 0, "the gateway is not reachable: x")));
    }
}
