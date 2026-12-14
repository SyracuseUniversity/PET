package com.atakmap.android.lingualinkledger.plugin;

import java.io.IOException;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * The plugin's writes (D90, D94; Corrections 3.37). Each event the stage
 * flow saves is sent once, straight after the save, if it counts: saved
 * since this phone's gateway address was set (SendLog). Send unsent sends
 * the rest in the order saved, after looking for each one on the chain
 * first, since the contract takes the same fingerprint twice (D94, d); it
 * stops at the first that is not sent. Only the package's SHA-256 leaves
 * the phone. The tools' records are never given to it (D94, b).
 *
 * Plain Java, with the gateway behind an interface, so every case is
 * tested on the PC (SenderTest); the app runs it off the main thread
 * (SendFlow), with BlockchainService behind the interface (GatewayLink).
 */
final class Sender {

    /** The check reads at most this many of the chain's newest records. */
    static final int MAX_CHECKED = 500;

    /** The gateway, as the writes need it. Every call is synchronous. */
    interface Gateway {
        /** The gateway's address now, as usable (GatewaySettings.address); null if none is set up. */
        String address();

        /** Its host and port, kept with each outcome; null if none. */
        String host();

        /** Why nothing may be written now (GatewaySettings.writeRefusal); null if it may. */
        String writeRefusal();

        /** POST /create-record with this SHA-256. */
        SendOutcome create(String sha256);

        /** GET /health. */
        GatewayHealth health();

        /** Record id's fingerprint, lower-case hex with no "0x"; null if the chain has no such record. */
        String recordHash(long id) throws IOException;
    }

    /** What Send unsent did. */
    static final class Result {
        /** Found on the chain by the check, so not sent again. */
        final int found;
        /** Sent now. */
        final int sent;
        /** Why it stopped before the end; null if everything went. */
        final String stopped;

        Result(int found, int sent, String stopped) {
            this.found = found;
            this.sent = sent;
            this.stopped = stopped;
        }
    }

    private Sender() {
    }

    /**
     * At the start of a stage flow, and when Status or Saved batches opens:
     * the address now, and the last event saved (D94, c). A .pref import
     * changes the address without telling the plugin, so it is looked at
     * before anything is counted or sent.
     */
    static SendLog observe(Gateway g, SendStore store, long lastSeq) throws IOException {
        final String address = g.address();
        return store.update(log -> log.observe(address, lastSeq));
    }

    /**
     * Straight after a save (D94, a): the event is sent once if it counts.
     * Null if it does not: no gateway is set up, or it was saved before this
     * one was. If the address changed during the flow, counting starts with
     * this event, which was saved under the new one.
     */
    static SendOutcome afterSave(Gateway g, SendStore store, final Map<String, Object> event, final long nowMs)
            throws IOException {
        final String address = g.address();
        final long seq = SendLog.seq(event);
        SendLog log = store.update(l -> l.observe(address, seq - 1));
        if (!log.counted(event))
            return null;
        String refusal = g.writeRefusal();
        final SendOutcome o = refusal != null ? SendOutcome.refused(refusal) : g.create(SendLog.sha(event));
        final String host = g.host();
        store.update(l -> {
            l.record(event, o, host, nowMs);
            return true;
        });
        return o;
    }

    /**
     * Send unsent (D94, d): every counted event not on the chain's current
     * run, in the order saved: never sent, not sent, unknown, or sent on a
     * run that is gone. The health check first, for the run and the number
     * of records; then the check, over the newest MAX_CHECKED records;
     * then each event found is marked sent, and each other one sent.
     */
    static Result sendUnsent(Gateway g, SendStore store, List<Map<String, Object>> events, final long nowMs)
            throws IOException {
        String refusal = g.writeRefusal();
        if (refusal != null)
            return new Result(0, 0, refusal);
        GatewayHealth h = g.health();
        if (h.chainRestarted)
            store.update(SendLog::runGone);
        if (!h.reachable)
            return new Result(0, 0, "the gateway is not reachable: " + h.reason);
        final String run = h.chainRun;
        if (run == null)
            return new Result(0, 0, "the gateway does not name its chain's run; it may be an older gateway.");
        SendLog log = store.update(l -> l.seeRun(run));
        List<Map<String, Object>> todo = log.toSend(events);
        if (todo.isEmpty())
            return new Result(0, 0, null);

        Map<String, Long> onChain = new HashMap<>();
        try {
            for (long id = h.totalRecords; id >= 1 && id > h.totalRecords - MAX_CHECKED; id--) {
                String hash = g.recordHash(id);
                if (hash != null)
                    onChain.put(hash, id); // newest last: the lowest number for a fingerprint sent twice
            }
        } catch (IOException e) {
            return new Result(0, 0, "the gateway's records could not be read for the check ("
                    + e.getMessage() + "), so nothing was sent.");
        }

        final String host = g.host();
        int found = 0;
        int sent = 0;
        for (final Map<String, Object> event : todo) {
            final Long id = onChain.get(SendLog.sha(event));
            if (id != null) {
                store.update(l -> {
                    l.found(event, id, run, host, nowMs);
                    return true;
                });
                found++;
                continue;
            }
            final SendOutcome o = g.create(SendLog.sha(event));
            store.update(l -> {
                l.record(event, o, host, nowMs);
                return true;
            });
            if (o.kind != SendOutcome.Kind.SENT)
                return new Result(found, sent, o.reason);
            sent++;
        }
        return new Result(found, sent, null);
    }
}
