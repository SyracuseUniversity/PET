package com.atakmap.android.lingualinkledger.plugin;

import com.atakmap.coremap.log.Log;

import java.io.IOException;
import java.util.Map;

/**
 * The writes on the phone (D94): Sender with the plugin's own files
 * (PetFolders) and the gateway (GatewayLink). Every call here does file or
 * network work, so callers run it off the main thread (PetThreads).
 */
final class SendFlow {

    private static final String TAG = "LinguaLinkLedger.Send";

    private SendFlow() {
    }

    /** The gateway address now, against the last event saved (D94, c); the log after. */
    static SendLog observe() throws IOException {
        return Sender.observe(new GatewayLink(), PetFolders.sends(), PetFolders.ledger().eventCount());
    }

    /** At the start of a stage flow: observe, in the background, so the save that follows counts. */
    static void observeInBackground() {
        PetThreads.background("gateway address", () -> {
            try {
                observe();
            } catch (IOException e) {
                Log.w(TAG, "the gateway's address could not be noted: " + e.getMessage());
            }
        });
    }

    /** Straight after a save (D94, a); null if the event does not count. */
    static SendOutcome afterSave(Map<String, Object> event) throws IOException {
        return Sender.afterSave(new GatewayLink(), PetFolders.sends(), event, System.currentTimeMillis());
    }

    /** Send unsent (D94, d). */
    static Sender.Result sendUnsent() throws IOException {
        return Sender.sendUnsent(new GatewayLink(), PetFolders.sends(), PetFolders.ledger().ledger().events(),
                System.currentTimeMillis());
    }

    /** A health check's news for the log: the run it names, or that the chain restarted. */
    static SendLog noteHealth(final GatewayHealth h) throws IOException {
        return PetFolders.sends().update(log -> h.chainRestarted ? log.runGone()
                : h.reachable && log.seeRun(h.chainRun));
    }
}
