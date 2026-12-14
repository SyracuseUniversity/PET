package com.atakmap.android.lingualinkledger.plugin;

import java.io.IOException;
import java.util.Locale;
import java.util.Map;

/**
 * The gateway's answer to GET /get-record, for the check before a second
 * send (D94, d): the record's fingerprint, or none. Plain Java, tested on
 * the PC with the gateway's own answers.
 */
final class RecordAnswer {

    private RecordAnswer() {
    }

    /**
     * The record's fingerprint, lower-case hex without "0x"; null if the
     * chain has no such record (the gateway answers 500, with the contract's
     * "Record does not exist"). IOException for any other answer, so a check
     * that cannot be made sends nothing.
     */
    static String fingerprint(int code, String body) throws IOException {
        Object parsed;
        try {
            parsed = Json.parse(body == null ? "" : body);
        } catch (RuntimeException e) {
            throw new IOException("the gateway's answer to get-record (HTTP " + code + ") could not be read");
        }
        Map<?, ?> json = parsed instanceof Map ? (Map<?, ?>) parsed : null;
        if (code >= 200 && code < 300 && json != null && Boolean.TRUE.equals(json.get("success"))
                && json.get("record") instanceof Map) {
            Object hash = ((Map<?, ?>) json.get("record")).get("fileHash");
            if (hash instanceof String) {
                String h = ((String) hash).trim().toLowerCase(Locale.ROOT);
                if (h.startsWith("0x"))
                    h = h.substring(2);
                if (h.matches("[0-9a-f]{64}"))
                    return h;
            }
        }
        if (code == 500 && json != null && json.get("error") instanceof String
                && ((String) json.get("error")).contains("Record does not exist"))
            return null;
        throw new IOException("the gateway answered get-record with HTTP " + code);
    }
}
