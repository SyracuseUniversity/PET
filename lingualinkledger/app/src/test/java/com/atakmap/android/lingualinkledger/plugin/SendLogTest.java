package com.atakmap.android.lingualinkledger.plugin;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNotNull;
import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertTrue;

import org.junit.After;
import org.junit.Before;
import org.junit.Rule;
import org.junit.Test;
import org.junit.rules.TemporaryFolder;

import java.io.File;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.StandardCopyOption;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * D94 (Corrections 3.37, 3.38 B): sends.json. Only events saved since the
 * phone's gateway address was set count (c); another address, or none,
 * starts again; a record sent on a run of the chain that is gone needs
 * sending again; the file is written whole and read back, and a damaged one
 * is set aside, never deleted.
 */
public class SendLogTest {

    static final String GW = "https://127.0.0.1:5443";
    static final String MAC = "https://192.0.2.10:5443";
    static final String RUN1 = "0xad3e08148f3042360ae5b9bac0c269d21b5181dbe8f5834e6eae46babe54f0a5";
    static final String RUN2 = "0xdbfa41bfca35e54518cc52485233575339362020ff43df60267c18bb840f5bac";
    static final long T = 1793555923000L;

    @Rule
    public TemporaryFolder tmp = new TemporaryFolder();

    @Before
    public void setUp() {
        AtomicFile.renamer = (from, to) -> {
            try {
                Files.move(from.toPath(), to.toPath(), StandardCopyOption.REPLACE_EXISTING,
                        StandardCopyOption.ATOMIC_MOVE);
                return true;
            } catch (IOException e) {
                return false;
            }
        };
    }

    @After
    public void tearDown() {
        AtomicFile.renamer = File::renameTo;
    }

    /** An event as the ledger holds it: its number and its package's SHA-256. */
    static Map<String, Object> event(long seq) {
        Map<String, Object> e = new LinkedHashMap<>();
        e.put("seq", seq);
        e.put("package_sha256", String.format("%064x", seq * 7919));
        return e;
    }

    static List<Map<String, Object>> events(int n) {
        List<Map<String, Object>> list = new ArrayList<>();
        for (int i = 1; i <= n; i++)
            list.add(event(i));
        return list;
    }

    static SendOutcome sent(long id, String run) {
        return SendOutcome.sent(id, "0x" + String.format("%064x", id), run);
    }

    @Test
    public void onlyEventsSavedSinceTheAddressWasSetCount() {
        SendLog log = SendLog.empty();
        List<Map<String, Object>> ev = events(5);
        assertFalse("nothing counts with no gateway", log.counted(ev.get(4)));
        assertTrue(log.observe(GW, 3)); // the team test's three were saved before
        assertFalse(log.counted(ev.get(2)));
        assertTrue(log.counted(ev.get(3)));
        assertEquals(SendLog.State.PHONE_ONLY, log.state(ev.get(0)));
        assertEquals(SendLog.State.NOT_SENT_YET, log.state(ev.get(4)));
        SendLog.Counts c = log.counts(ev);
        assertEquals(2, c.counted);
        assertEquals(2, c.toSend());
        assertEquals(2, log.toSend(ev).size());
        assertEquals(4L, log.toSend(ev).get(0).get("seq"));
    }

    @Test
    public void theSameAddressAgainChangesNothing() {
        SendLog log = SendLog.empty();
        log.observe(GW, 3);
        log.record(event(4), sent(1, RUN1), "127.0.0.1:5443", T);
        assertFalse(log.observe(GW, 9));
        assertEquals(3, log.sinceSeq());
        assertEquals(SendLog.State.SENT, log.state(event(4)));
    }

    @Test
    public void anotherAddressStartsAgainAndTheOldEntriesGo() {
        SendLog log = SendLog.empty();
        log.observe(GW, 3);
        log.record(event(4), sent(1, RUN1), "127.0.0.1:5443", T);
        assertTrue(log.observe(MAC, 6)); // the meeting: the Mac's gateway
        assertEquals(MAC, log.address());
        assertEquals(6, log.sinceSeq());
        assertNull(log.currentRun());
        assertNull(log.entry(event(4)));
        assertEquals(SendLog.State.PHONE_ONLY, log.state(event(4)));
        assertEquals(SendLog.State.NOT_SENT_YET, log.state(event(7)));
    }

    @Test
    public void noAddressThenOneAgainStartsAfterTheEventsSavedMeanwhile() {
        SendLog log = SendLog.empty();
        log.observe(GW, 0);
        assertTrue(log.observe(null, 4)); // the address cleared
        assertFalse(log.counted(event(5)));
        assertTrue(log.observe(GW, 5)); // set again
        assertFalse("saved while none was set", log.counted(event(5)));
        assertTrue(log.counted(event(6)));
    }

    @Test
    public void eachOutcomeIsKeptAsItsState() {
        SendLog log = SendLog.empty();
        log.observe(GW, 0);
        log.record(event(1), sent(1, RUN1), "127.0.0.1:5443", T);
        log.record(event(2), SendOutcome.notSent(SendOutcome.KEY_REFUSED), "127.0.0.1:5443", T);
        log.record(event(3), SendOutcome.unknown(SendOutcome.NO_ANSWER), "127.0.0.1:5443", T);
        assertEquals(SendLog.State.SENT, log.state(event(1)));
        assertEquals(SendLog.State.NOT_SENT, log.state(event(2)));
        assertEquals(SendLog.State.UNKNOWN, log.state(event(3)));
        assertEquals(SendLog.State.NOT_SENT_YET, log.state(event(4)));
        assertEquals(RUN1, log.currentRun());
        Map<String, Object> e = log.entry(event(1));
        assertEquals(1L, e.get("record_id"));
        assertEquals(RUN1, e.get("chain_run"));
        assertEquals("127.0.0.1:5443", e.get("host"));
        assertEquals(UtcTime.format(T), e.get("at_utc"));
        assertEquals(SendOutcome.KEY_REFUSED, log.entry(event(2)).get("reason"));
        SendLog.Counts c = log.counts(events(4));
        assertEquals(4, c.counted);
        assertEquals(1, c.sent);
        assertEquals(2, c.notSent); // not sent, and not sent yet
        assertEquals(1, c.unknown);
        assertEquals(0, c.sendAgain);
        assertEquals(3, c.toSend());
    }

    @Test
    public void aNewRunOfTheChainMeansSendingAgain() {
        SendLog log = SendLog.empty();
        log.observe(GW, 0);
        log.record(event(1), sent(1, RUN1), "127.0.0.1:5443", T);
        log.record(event(2), sent(2, RUN1), "127.0.0.1:5443", T);
        assertFalse(log.seeRun(RUN1));
        assertTrue(log.seeRun(RUN2.toUpperCase().replace("0X", "0x")));
        assertEquals(RUN2, log.currentRun());
        assertEquals(SendLog.State.SEND_AGAIN, log.state(event(1)));
        SendLog.Counts c = log.counts(events(2));
        assertEquals(2, c.sendAgain);
        assertEquals(2, c.toSend());
        // sent again on the new run: on the chain again
        log.record(event(1), sent(1, RUN2), "127.0.0.1:5443", T);
        assertEquals(SendLog.State.SENT, log.state(event(1)));
        assertEquals(SendLog.State.SEND_AGAIN, log.state(event(2)));
    }

    @Test
    public void aRestartedChainNotYetDeployedAgainMeansSendingAgainToo() {
        SendLog log = SendLog.empty();
        log.observe(GW, 0);
        log.record(event(1), sent(1, RUN1), "127.0.0.1:5443", T);
        log.record(event(2), SendOutcome.answered(503, GatewayAnswers.CREATE_503), "127.0.0.1:5443", T);
        assertEquals("", log.currentRun());
        assertEquals(SendLog.State.SEND_AGAIN, log.state(event(1)));
        assertEquals(SendLog.State.NOT_SENT, log.state(event(2)));
        assertFalse(log.runGone());
        assertTrue(log.seeRun(RUN2));
        assertEquals(SendLog.State.SEND_AGAIN, log.state(event(1)));
    }

    @Test
    public void foundByTheCheckIsSent() {
        SendLog log = SendLog.empty();
        log.observe(GW, 0);
        log.record(event(1), SendOutcome.unknown(SendOutcome.NO_ANSWER), "127.0.0.1:5443", T);
        log.seeRun(RUN1);
        log.found(event(1), 4, RUN1, "127.0.0.1:5443", T);
        assertEquals(SendLog.State.SENT, log.state(event(1)));
        assertEquals(4L, log.entry(event(1)).get("record_id"));
        assertEquals(Boolean.TRUE, log.entry(event(1)).get("found_by_check"));
    }

    @Test
    public void theLogIsWrittenWholeAndReadBack() throws Exception {
        File folder = tmp.newFolder("lingualinkledger");
        SendStore store = new SendStore(folder);
        assertEquals("missing: an empty log", null, store.read().address());
        store.update(l -> l.observe(GW, 2));
        store.update(l -> {
            l.record(event(3), sent(1, RUN1), "127.0.0.1:5443", T);
            l.record(event(4), SendOutcome.notSent("the gateway could not be reached: x"), "127.0.0.1:5443", T);
            return true;
        });
        SendLog back = new SendStore(folder).read();
        assertEquals(GW, back.address());
        assertEquals(2, back.sinceSeq());
        assertEquals(RUN1, back.currentRun());
        assertEquals(SendLog.State.SENT, back.state(event(3)));
        assertEquals(SendLog.State.NOT_SENT, back.state(event(4)));
        assertFalse(AtomicFile.tempFor(store.file()).exists());
        String json = new String(Files.readAllBytes(store.file().toPath()), StandardCharsets.UTF_8);
        assertTrue(json, json.startsWith("{\"format\":\"pet-sends-1\",\"address\":\"" + GW + "\",\"since_seq\":2,"));
        // an unchanged log is not written again
        long modified = store.file().lastModified();
        store.update(l -> l.observe(GW, 9));
        assertEquals(modified, store.file().lastModified());
    }

    @Test
    public void aDamagedLogIsSetAsideAndTheUserIsToldOnce() throws Exception {
        File folder = tmp.newFolder("lingualinkledger");
        SendStore store = new SendStore(folder);
        Files.write(store.file().toPath(), "{\"format\":\"pet-sends-1\",\"since_seq\":\"x\"".getBytes(StandardCharsets.UTF_8));
        SendLog log = store.read();
        assertNull(log.address());
        assertFalse(store.file().exists());
        File[] aside = folder.listFiles((d, n) -> n.startsWith("sends.damaged-") && n.endsWith(".json"));
        assertNotNull(aside);
        assertEquals(1, aside.length);
        String notice = store.takeNotice();
        assertTrue(notice, notice.contains(aside[0].getName()));
        assertNull(store.takeNotice());
    }

    @Test
    public void anUnfinishedWriteIsIgnored() throws Exception {
        File folder = tmp.newFolder("lingualinkledger");
        SendStore store = new SendStore(folder);
        store.update(l -> l.observe(GW, 1));
        Files.write(AtomicFile.tempFor(store.file()).toPath(), "{\"half".getBytes(StandardCharsets.UTF_8));
        assertEquals(GW, store.read().address());
        assertFalse(AtomicFile.tempFor(store.file()).exists());
    }

    @Test
    public void notALogIsRefused() {
        for (String text : new String[] {"[]", "{}", "{\"format\":\"pet-ledger-1\"}",
                "{\"format\":\"pet-sends-1\",\"address\":null,\"since_seq\":-1,\"current_run\":null,\"sends\":{}}",
                "{\"format\":\"pet-sends-1\",\"address\":null,\"since_seq\":0,\"current_run\":null,\"sends\":[]}"}) {
            try {
                SendLog.fromJson(Json.parse(text));
                throw new AssertionError("accepted " + text);
            } catch (IllegalArgumentException expected) {
                // refused
            }
        }
    }
}
