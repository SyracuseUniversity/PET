package com.atakmap.android.lingualinkledger.plugin;

import java.util.Map;

/**
 * What the app says about the writes (D94; Corrections 3.37): after a save,
 * under each event in Saved batches, in Status, and after Send unsent.
 * Plain Java, so every text is tested on the PC.
 */
final class SendText {

    static final String SENDING = "Sending its SHA-256 to the gateway...";
    static final String NO_GATEWAY = "Kept on this phone only: no gateway is set up.";
    static final String BEFORE_GATEWAY = "Kept on this phone only: saved before this phone's gateway was set up.";
    static final String LATER = "It is saved on this phone; Send unsent, in Status, sends it once the gateway "
            + "is reachable.";
    static final String CHECKED_FIRST = "Send unsent, in Status, looks for it on the chain before sending it "
            + "again.";

    private SendText() {
    }

    /** The save dialog's last part, once the send is done; outcome null if the event was not sent. */
    static String afterSave(SendOutcome o, boolean gatewaySet) {
        if (o == null)
            return gatewaySet ? BEFORE_GATEWAY : NO_GATEWAY;
        switch (o.kind) {
            case SENT:
                return "Sent to the gateway: record " + o.recordId + " on its chain"
                        + (o.transaction != null ? ", transaction " + shortHex(o.transaction) : "") + ".";
            case NOT_SENT:
                return "Not sent: " + o.reason + " " + LATER;
            default:
                return "Sent, but " + o.reason + " " + CHECKED_FIRST;
        }
    }

    /** One event's line in Saved batches; null when no gateway is set up (nothing to say). */
    static String event(SendLog log, Map<String, Object> event) {
        if (log.address() == null)
            return null;
        Map<String, Object> e = log.entry(event);
        switch (log.state(event)) {
            case PHONE_ONLY:
                return "Gateway: kept on this phone only (saved before this gateway was set up).";
            case NOT_SENT_YET:
                return "Gateway: not sent yet.";
            case SENT:
                return "Gateway: on its chain, record " + e.get("record_id") + " (" + e.get("host") + ", "
                        + e.get("at_utc") + ").";
            case SEND_AGAIN:
                return "Gateway: needs sending again: the chain it was sent to (record " + e.get("record_id")
                        + ") has restarted since.";
            case UNKNOWN:
                return "Gateway: not known whether it reached the chain; it is looked for before it is sent "
                        + "again.";
            default:
                return "Gateway: not sent: " + e.get("reason");
        }
    }

    /** Status's and Saved batches' numbers: only events saved since the gateway was set up (D94, c). */
    static String counts(SendLog log, SendLog.Counts c) {
        if (log.address() == null)
            return "Nothing is sent: no gateway is set up.";
        StringBuilder sb = new StringBuilder("Saved since this gateway was set up: ").append(c.counted)
                .append(". On its chain: ").append(c.sent).append('.');
        if (c.notSent > 0)
            sb.append(" Not sent: ").append(c.notSent).append('.');
        if (c.sendAgain > 0)
            sb.append(" Need sending again, as the chain has restarted: ").append(c.sendAgain).append('.');
        if (c.unknown > 0)
            sb.append(" Not known whether they reached it: ").append(c.unknown).append('.');
        if (c.toSend() > 0)
            sb.append("\nSend unsent sends ").append(c.toSend() == 1 ? "it" : "them")
                    .append(", looking for each on the chain first.");
        sb.append("\nEarlier records, and the tools' records, stay on this phone only.");
        return sb.toString();
    }

    /** After Send unsent. */
    static String result(Sender.Result r) {
        if (r.found == 0 && r.sent == 0 && r.stopped == null)
            return "Nothing needed sending.";
        StringBuilder sb = new StringBuilder();
        if (r.sent > 0 || r.stopped == null)
            sb.append("Sent: ").append(r.sent).append('.');
        if (r.found > 0)
            sb.append(sb.length() > 0 ? " " : "").append("Already on the chain, so not sent again: ")
                    .append(r.found).append('.');
        if (r.stopped != null)
            sb.append(sb.length() > 0 ? "\n\n" : "").append("Stopped: ").append(r.stopped);
        return sb.toString();
    }

    /** "0x1234abcd...ef56": a transaction short enough to read. */
    static String shortHex(String h) {
        return h.length() <= 18 ? h : h.substring(0, 10) + "..." + h.substring(h.length() - 4);
    }
}
