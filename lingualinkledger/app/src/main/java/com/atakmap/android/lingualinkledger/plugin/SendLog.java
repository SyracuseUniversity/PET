package com.atakmap.android.lingualinkledger.plugin;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Objects;

/**
 * What this phone has sent to the gateway (D94; Corrections 3.37), kept in
 * sends.json beside ledger.json and apart from it, so the ledger's rules,
 * its format and its rebuild from the packages are untouched. For each
 * event's package, by its SHA-256, the last outcome: sent (the record's
 * number, the transaction, the run of the chain, the gateway's host and
 * when), not sent (why), or unknown.
 *
 * Only events saved since the phone's gateway address was set are sent,
 * counted or offered (D94, c): the log keeps that address and the number of
 * the last event saved before it (since_seq). Another address, or none,
 * moves that start (observe), and the old address's entries go; events
 * saved before it stay on the phone only. The tools' records are never sent
 * (D94, b): only the ledger's events are given to it.
 *
 * The run of the chain (D94): the gateway names its chain's current run,
 * the deploy block's hash. The log keeps the last run the gateway reported;
 * a record sent on another run is gone from the chain and needs sending
 * again (3.38, B). A restarted chain not yet deployed again is a run that is
 * gone ("" here): every record sent before needs sending again.
 * Plain Java, tested on the PC.
 */
final class SendLog {

    static final String FILE = "sends.json";
    static final String FORMAT = "pet-sends-1";

    /** An event, as the gateway sees it. */
    enum State {
        /** Saved before this gateway address was set, or with none set: never sent (D94, c). */
        PHONE_ONLY,
        /** Counted, with no attempt yet (the app was closed before it, for example). */
        NOT_SENT_YET,
        /** On the chain's current run. */
        SENT,
        /** The last attempt reached nothing. */
        NOT_SENT,
        /** The last attempt may have reached the chain: looked for before it is sent again. */
        UNKNOWN,
        /** Sent on a run of the chain that is gone (the chain restarted). */
        SEND_AGAIN
    }

    /** Status's and Saved batches' numbers: only events saved since the gateway was set (D94, c). */
    static final class Counts {
        final int counted;
        final int sent;
        final int notSent;
        final int unknown;
        final int sendAgain;

        Counts(int counted, int sent, int notSent, int unknown, int sendAgain) {
            this.counted = counted;
            this.sent = sent;
            this.notSent = notSent;
            this.unknown = unknown;
            this.sendAgain = sendAgain;
        }

        /** What Send unsent would take: everything counted but sent. */
        int toSend() {
            return counted - sent;
        }
    }

    private String address;
    private long sinceSeq;
    private String currentRun;
    private final Map<String, Map<String, Object>> sends = new LinkedHashMap<>();

    private SendLog() {
    }

    static SendLog empty() {
        return new SendLog();
    }

    /** A log read back from sends.json; IllegalArgumentException if it is not one. */
    @SuppressWarnings("unchecked")
    static SendLog fromJson(Object parsed) {
        if (!(parsed instanceof Map) || !FORMAT.equals(((Map<?, ?>) parsed).get("format")))
            throw new IllegalArgumentException("not a " + FORMAT + " file");
        Map<?, ?> m = (Map<?, ?>) parsed;
        SendLog log = new SendLog();
        Object a = m.get("address");
        Object since = m.get("since_seq");
        Object run = m.get("current_run");
        Object all = m.get("sends");
        if ((a != null && !(a instanceof String)) || !(since instanceof Long) || (Long) since < 0
                || (run != null && !(run instanceof String)) || !(all instanceof Map))
            throw new IllegalArgumentException("sends.json is malformed");
        log.address = (String) a;
        log.sinceSeq = (Long) since;
        log.currentRun = (String) run;
        for (Map.Entry<?, ?> e : ((Map<?, ?>) all).entrySet()) {
            if (!(e.getKey() instanceof String) || !(e.getValue() instanceof Map))
                throw new IllegalArgumentException("sends.json is malformed");
            log.sends.put((String) e.getKey(), new LinkedHashMap<>((Map<String, Object>) e.getValue()));
        }
        return log;
    }

    Map<String, Object> toJson() {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("format", FORMAT);
        m.put("address", address);
        m.put("since_seq", sinceSeq);
        m.put("current_run", currentRun);
        m.put("sends", new LinkedHashMap<String, Object>(sends));
        return m;
    }

    /** The gateway address the counting starts from; null when none was set. */
    String address() {
        return address;
    }

    /** The last event saved before that address was set: later events count. */
    long sinceSeq() {
        return sinceSeq;
    }

    /** The run the gateway last reported; "" if it said its chain restarted; null if not known yet. */
    String currentRun() {
        return currentRun;
    }

    /**
     * D94, c: the gateway address now (null when none is set up) and the
     * number of the last event saved. If the address is not the one the log
     * counts from, counting starts again after that event, and the old
     * entries go. True if the log changed.
     */
    boolean observe(String addressNow, long lastSeq) {
        if (Objects.equals(addressNow, address))
            return false;
        address = addressNow;
        sinceSeq = Math.max(0, lastSeq);
        currentRun = null;
        sends.clear();
        return true;
    }

    /** The gateway reported its chain's run. True if it is a new one. */
    boolean seeRun(String run) {
        if (run == null || run.isEmpty())
            return false;
        String r = run.toLowerCase(Locale.ROOT);
        if (r.equals(currentRun))
            return false;
        currentRun = r;
        return true;
    }

    /** The gateway said its chain has restarted: every record sent before is gone. True if that is news. */
    boolean runGone() {
        if ("".equals(currentRun))
            return false;
        currentRun = "";
        return true;
    }

    /** Whether this event is counted, sent and offered (D94, c). */
    boolean counted(Map<String, Object> event) {
        return address != null && seq(event) > sinceSeq;
    }

    State state(Map<String, Object> event) {
        if (!counted(event))
            return State.PHONE_ONLY;
        Map<String, Object> e = sends.get(sha(event));
        if (e == null)
            return State.NOT_SENT_YET;
        Object s = e.get("state");
        if ("sent".equals(s))
            return currentRun != null && !currentRun.equals(e.get("chain_run")) ? State.SEND_AGAIN : State.SENT;
        return "unknown".equals(s) ? State.UNKNOWN : State.NOT_SENT;
    }

    /** The event's last outcome as kept (record_id, transaction, chain_run, host, at_utc, reason); null if none. */
    Map<String, Object> entry(Map<String, Object> event) {
        Map<String, Object> e = sends.get(sha(event));
        return e == null ? null : new LinkedHashMap<>(e);
    }

    /** One attempt's outcome. A record sent tells the log the chain's current run. */
    void record(Map<String, Object> event, SendOutcome o, String host, long nowMs) {
        Map<String, Object> e = new LinkedHashMap<>();
        e.put("seq", seq(event));
        switch (o.kind) {
            case SENT:
                e.put("state", "sent");
                e.put("record_id", o.recordId);
                e.put("transaction", o.transaction);
                e.put("chain_run", o.chainRun);
                seeRun(o.chainRun);
                break;
            case NOT_SENT:
                e.put("state", "not_sent");
                e.put("reason", o.reason);
                if (o.chainRestarted)
                    runGone();
                break;
            default:
                e.put("state", "unknown");
                e.put("reason", o.reason);
        }
        e.put("host", host);
        e.put("at_utc", UtcTime.format(nowMs));
        sends.put(sha(event), e);
    }

    /** The check found the event's fingerprint on the chain's current run, as record recordId: sent. */
    void found(Map<String, Object> event, long recordId, String run, String host, long nowMs) {
        Map<String, Object> e = new LinkedHashMap<>();
        e.put("seq", seq(event));
        e.put("state", "sent");
        e.put("record_id", recordId);
        e.put("chain_run", run == null ? null : run.toLowerCase(Locale.ROOT));
        e.put("found_by_check", true);
        e.put("host", host);
        e.put("at_utc", UtcTime.format(nowMs));
        sends.put(sha(event), e);
    }

    /** The numbers over these events (the ledger's, in order). */
    Counts counts(List<Map<String, Object>> events) {
        int counted = 0, sent = 0, notSent = 0, unknown = 0, again = 0;
        for (Map<String, Object> ev : events) {
            switch (state(ev)) {
                case PHONE_ONLY:
                    continue;
                case SENT:
                    sent++;
                    break;
                case UNKNOWN:
                    unknown++;
                    break;
                case SEND_AGAIN:
                    again++;
                    break;
                default:
                    notSent++;
            }
            counted++;
        }
        return new Counts(counted, sent, notSent, unknown, again);
    }

    /** What Send unsent takes, in the order saved: every counted event not on the chain's current run. */
    List<Map<String, Object>> toSend(List<Map<String, Object>> events) {
        List<Map<String, Object>> out = new ArrayList<>();
        for (Map<String, Object> ev : events) {
            State s = state(ev);
            if (s != State.PHONE_ONLY && s != State.SENT)
                out.add(ev);
        }
        return out;
    }

    static long seq(Map<String, Object> event) {
        Object s = event.get("seq");
        return s instanceof Number ? ((Number) s).longValue() : -1;
    }

    static String sha(Map<String, Object> event) {
        Object s = event.get("package_sha256");
        return s == null ? "" : s.toString().toLowerCase(Locale.ROOT);
    }
}
