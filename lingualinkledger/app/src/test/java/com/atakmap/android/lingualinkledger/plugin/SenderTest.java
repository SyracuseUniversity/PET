package com.atakmap.android.lingualinkledger.plugin;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertTrue;

import org.junit.After;
import org.junit.Before;
import org.junit.Rule;
import org.junit.Test;
import org.junit.rules.TemporaryFolder;

import java.io.File;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.StandardCopyOption;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;

/**
 * D94 (Corrections 3.37, 3.38 B): the writes, against a gateway kept in
 * memory, whose chain can be restarted. Straight after a save the event is
 * sent once, if it counts (a, c); Send unsent looks for each event on the
 * chain before sending it (d), sends the rest in order, stops at the first
 * not sent, and sends again what a restart lost.
 */
public class SenderTest {

    private static final String GW = SendLogTest.GW;
    private static final long T = SendLogTest.T;

    @Rule
    public TemporaryFolder tmp = new TemporaryFolder();

    private SendStore store;
    private FakeGateway gateway;

    /** A gateway and its chain, in memory. */
    static final class FakeGateway implements Sender.Gateway {
        String address = GW;
        String refusal;
        int run = 1;
        boolean restartedNotDeployed;
        boolean reachable = true;
        final List<String> chain = new ArrayList<>(); // fingerprints, record 1 first
        final List<String> creates = new ArrayList<>();
        int reads;
        /** create() answers with this instead, when set. */
        SendOutcome next;

        String runHash() {
            return String.format("0x%064x", run);
        }

        /** The chain restarted and deployed again: its records are gone, and it is a new run. */
        void restart() {
            chain.clear();
            run++;
        }

        @Override
        public String address() {
            return address;
        }

        @Override
        public String host() {
            return address == null ? null : address.substring("https://".length());
        }

        @Override
        public String writeRefusal() {
            return address == null ? GatewaySettings.NOT_SET : refusal;
        }

        @Override
        public SendOutcome create(String sha256) {
            creates.add(sha256);
            if (next != null)
                return next;
            if (restartedNotDeployed)
                return SendOutcome.answered(503, GatewayAnswers.CREATE_503);
            chain.add(sha256);
            return SendOutcome.sent(chain.size(), "0x" + sha256, runHash());
        }

        @Override
        public GatewayHealth health() {
            if (restartedNotDeployed)
                return GatewayHealth.httpError(503, GatewayAnswers.HEALTH_503, T);
            if (!reachable)
                return GatewayHealth.notReachable(GatewayHealth.NO_ANSWER, T);
            return GatewayHealth.answered(GatewayAnswers.HEALTH_200
                    .replace(SendLogTest.RUN1, runHash())
                    .replace("\"total_records\":0", "\"total_records\":" + chain.size()), T);
        }

        @Override
        public String recordHash(long id) throws IOException {
            reads++;
            return id >= 1 && id <= chain.size() ? chain.get((int) id - 1) : null;
        }
    }

    @Before
    public void setUp() throws IOException {
        AtomicFile.renamer = (from, to) -> {
            try {
                Files.move(from.toPath(), to.toPath(), StandardCopyOption.REPLACE_EXISTING,
                        StandardCopyOption.ATOMIC_MOVE);
                return true;
            } catch (IOException e) {
                return false;
            }
        };
        store = new SendStore(tmp.newFolder("lingualinkledger"));
        gateway = new FakeGateway();
    }

    @After
    public void tearDown() {
        AtomicFile.renamer = File::renameTo;
    }

    private static Map<String, Object> event(long seq) {
        return SendLogTest.event(seq);
    }

    private static String sha(long seq) {
        return SendLog.sha(event(seq));
    }

    @Test
    public void aSaveUnderTheGatewayIsSentOnce() throws Exception {
        Sender.observe(gateway, store, 3); // the flow starts: three saved before the gateway
        SendOutcome o = Sender.afterSave(gateway, store, event(4), T);
        assertEquals(SendOutcome.Kind.SENT, o.kind);
        assertEquals(1, o.recordId);
        assertEquals(1, gateway.creates.size());
        assertEquals(sha(4), gateway.creates.get(0));
        assertEquals(SendLog.State.SENT, store.read().state(event(4)));
    }

    @Test
    public void noGatewayMeansNothingIsSentOrCounted() throws Exception {
        gateway.address = null;
        Sender.observe(gateway, store, 0);
        assertNull(Sender.afterSave(gateway, store, event(1), T));
        assertTrue(gateway.creates.isEmpty());
        assertEquals(SendLog.State.PHONE_ONLY, store.read().state(event(1)));
        assertEquals(0, store.read().counts(SendLogTest.events(1)).counted);
    }

    @Test
    public void eventsSavedBeforeTheGatewayWasSetAreNeverSentOrOffered() throws Exception {
        Sender.observe(gateway, store, 10); // the S21+'s team-test records
        Sender.afterSave(gateway, store, event(11), T);
        Sender.Result r = Sender.sendUnsent(gateway, store, SendLogTest.events(11), T);
        assertEquals(0, r.sent);
        assertNull(r.stopped);
        assertEquals(1, gateway.creates.size());
        SendLog.Counts c = store.read().counts(SendLogTest.events(11));
        assertEquals(1, c.counted);
        assertEquals(1, c.sent);
    }

    @Test
    public void anAddressSetDuringTheFlowCountsFromTheEventSaved() throws Exception {
        gateway.address = null;
        Sender.observe(gateway, store, 4); // the flow starts with no gateway
        gateway.address = GW; // the package imported meanwhile
        SendOutcome o = Sender.afterSave(gateway, store, event(5), T);
        assertEquals(SendOutcome.Kind.SENT, o.kind);
        assertEquals(4, store.read().sinceSeq());
    }

    @Test
    public void aRefusedWriteIsNotSentAndKeptWithItsReason() throws Exception {
        gateway.refusal = GatewaySettings.NO_KEY;
        Sender.observe(gateway, store, 0);
        SendOutcome o = Sender.afterSave(gateway, store, event(1), T);
        assertEquals(SendOutcome.Kind.NOT_SENT, o.kind);
        assertTrue(gateway.creates.isEmpty());
        assertEquals(GatewaySettings.NO_KEY, store.read().entry(event(1)).get("reason"));
    }

    @Test
    public void sendUnsentSendsInOrderAndStopsAtTheFirstNotSent() throws Exception {
        Sender.observe(gateway, store, 0);
        gateway.next = SendOutcome.notSent(SendOutcome.UNREACHABLE + GatewayHealth.NO_ANSWER);
        for (long s = 1; s <= 3; s++)
            Sender.afterSave(gateway, store, event(s), T);
        assertEquals(3, store.read().counts(SendLogTest.events(3)).notSent);
        // the gateway answers again; the second write fails once more
        gateway.next = null;
        List<String> before = new ArrayList<>(gateway.creates);
        FakeGateway g = gateway;
        Sender.Gateway flaky = new Sender.Gateway() {
            int n;

            @Override
            public String address() {
                return g.address();
            }

            @Override
            public String host() {
                return g.host();
            }

            @Override
            public String writeRefusal() {
                return g.writeRefusal();
            }

            @Override
            public SendOutcome create(String sha256) {
                return ++n == 2 ? SendOutcome.unknown(SendOutcome.NO_ANSWER) : g.create(sha256);
            }

            @Override
            public GatewayHealth health() {
                return g.health();
            }

            @Override
            public String recordHash(long id) throws IOException {
                return g.recordHash(id);
            }
        };
        Sender.Result r = Sender.sendUnsent(flaky, store, SendLogTest.events(3), T);
        assertEquals(1, r.sent);
        assertEquals(SendOutcome.NO_ANSWER, r.stopped);
        SendLog log = store.read();
        assertEquals(SendLog.State.SENT, log.state(event(1)));
        assertEquals(SendLog.State.UNKNOWN, log.state(event(2)));
        assertEquals(SendLog.State.NOT_SENT, log.state(event(3)));
        assertEquals(before.size() + 1, gateway.creates.size());
    }

    @Test
    public void theCheckFindsWhatReachedTheChainSoItIsNotSentTwice() throws Exception {
        Sender.observe(gateway, store, 0);
        // the write reached the chain, but no answer came back
        gateway.chain.add(sha(1));
        gateway.next = SendOutcome.unknown(SendOutcome.NO_ANSWER);
        Sender.afterSave(gateway, store, event(2), T);
        gateway.chain.add(sha(2)); // ...it did reach it
        gateway.next = null;
        int created = gateway.creates.size();
        Sender.Result r = Sender.sendUnsent(gateway, store, SendLogTest.events(2), T);
        assertEquals(2, r.found); // event 1 (never tried here) and event 2 (unknown): both on the chain
        assertEquals(0, r.sent);
        assertNull(r.stopped);
        assertEquals(created, gateway.creates.size());
        SendLog log = store.read();
        assertEquals(SendLog.State.SENT, log.state(event(2)));
        assertEquals(2L, log.entry(event(2)).get("record_id"));
    }

    @Test
    public void aRestartIsNoticedAndWhatItLostIsSentAgain() throws Exception {
        Sender.observe(gateway, store, 0);
        for (long s = 1; s <= 3; s++)
            Sender.afterSave(gateway, store, event(s), T);
        String run1 = gateway.runHash();
        // the chain restarts under the gateway: writes refused until ledger.sh up
        gateway.restartedNotDeployed = true;
        gateway.chain.clear();
        SendOutcome o = Sender.afterSave(gateway, store, event(4), T);
        assertTrue(o.chainRestarted);
        assertEquals(4, store.read().counts(SendLogTest.events(4)).toSend());
        Sender.Result stopped = Sender.sendUnsent(gateway, store, SendLogTest.events(4), T);
        assertTrue(stopped.stopped, stopped.stopped.contains(GatewayHealth.CHAIN_RESTARTED));
        // ledger.sh up: deployed again, a new run
        gateway.restartedNotDeployed = false;
        gateway.restart();
        Sender.Result r = Sender.sendUnsent(gateway, store, SendLogTest.events(4), T);
        assertEquals(4, r.sent);
        assertNull(r.stopped);
        SendLog log = store.read();
        assertEquals(gateway.runHash(), log.currentRun());
        assertTrue(!run1.equals(log.currentRun()));
        assertEquals(4, log.counts(SendLogTest.events(4)).sent);
        assertEquals(1L, log.entry(event(1)).get("record_id"));
    }

    @Test
    public void aRestartNoticedByTheHealthCheckAlone() throws Exception {
        Sender.observe(gateway, store, 0);
        Sender.afterSave(gateway, store, event(1), T);
        gateway.restart(); // restarted and deployed again, nothing sent since
        Sender.Result r = Sender.sendUnsent(gateway, store, SendLogTest.events(1), T);
        assertEquals(1, r.sent);
        assertEquals(1, gateway.chain.size());
    }

    @Test
    public void theCheckReadsAtMostTheNewestFiveHundred() throws Exception {
        Sender.observe(gateway, store, 0);
        for (int i = 0; i < 620; i++)
            gateway.chain.add(String.format("%064x", 1_000_000 + i));
        Sender.sendUnsent(gateway, store, SendLogTest.events(1), T);
        assertEquals(Sender.MAX_CHECKED, gateway.reads);
    }

    @Test
    public void nothingIsSentWhenTheGatewayCannotBeReachedOrRefuses() throws Exception {
        Sender.observe(gateway, store, 0);
        gateway.reachable = false;
        Sender.Result r = Sender.sendUnsent(gateway, store, SendLogTest.events(2), T);
        assertEquals("the gateway is not reachable: " + GatewayHealth.NO_ANSWER, r.stopped);
        gateway.reachable = true;
        gateway.refusal = GatewaySettings.NO_KEY;
        assertEquals(GatewaySettings.NO_KEY, Sender.sendUnsent(gateway, store, SendLogTest.events(2), T).stopped);
        assertTrue(gateway.creates.isEmpty());
    }

    @Test
    public void aCheckThatCannotBeMadeSendsNothing() throws Exception {
        Sender.observe(gateway, store, 0);
        gateway.chain.add(sha(9));
        FakeGateway g = gateway;
        Sender.Gateway broken = new Sender.Gateway() {
            @Override
            public String address() {
                return g.address();
            }

            @Override
            public String host() {
                return g.host();
            }

            @Override
            public String writeRefusal() {
                return null;
            }

            @Override
            public SendOutcome create(String sha256) {
                return g.create(sha256);
            }

            @Override
            public GatewayHealth health() {
                return g.health();
            }

            @Override
            public String recordHash(long id) throws IOException {
                throw new IOException("the gateway answered get-record with HTTP 502");
            }
        };
        Sender.Result r = Sender.sendUnsent(broken, store, SendLogTest.events(1), T);
        assertTrue(r.stopped, r.stopped.contains("HTTP 502"));
        assertTrue(gateway.creates.isEmpty());
    }
}
