package com.atakmap.android.lingualinkledger.plugin;

import static com.atakmap.android.maps.MapView.getMapView;

import android.app.AlertDialog;
import android.content.Context;

import java.io.IOException;
import java.util.ArrayList;
import java.util.List;

/**
 * Saved batches (V1.7; Day 3 step 13): every batch this phone has recorded,
 * then the tools' records (T3), in a list; one tapped shows its detail
 * (BatchView), with a way back to the list. Read off the main thread; every
 * dialog against ATAK's activity, scrolling (D46). Records nothing.
 */
final class SavedBatches {

    private static final String TITLE = "Saved batches";

    private final Context pluginContext;

    SavedBatches(Context pluginContext) {
        this.pluginContext = pluginContext;
    }

    void show() {
        PetThreads.background("saved batches", () -> {
            Ledger found = null;
            SendLog log = null;
            String problem = null;
            try {
                found = PetFolders.ledger().ledger();
                log = SendFlow.observe(); // D94: what was sent, from the gateway address now
            } catch (IOException e) {
                if (found == null)
                    problem = e.getMessage();
            }
            final Ledger ledger = found;
            final SendLog sends = log;
            final String p = problem;
            PetThreads.onMain(() -> {
                if (p != null)
                    PetDialogs.showMessage(pluginContext, TITLE, p);
                else
                    list(ledger, sends);
            });
        });
    }

    private void list(final Ledger ledger, final SendLog sends) {
        final List<Ledger.Batch> batches = new ArrayList<>(ledger.batches());
        final int tools = ledger.toolRecords().size();
        if (batches.isEmpty() && tools == 0) {
            PetDialogs.showMessage(pluginContext, TITLE, "Nothing is saved on this phone yet. Record a stage "
                    + "with the buttons under RECORD A STAGE, or use the tools.");
            return;
        }
        // D94, c: a first line with the gateway's numbers, counting only the
        // events saved since it was set up; none when no gateway is
        final boolean gateway = sends != null && sends.address() != null;
        final int first = gateway ? 1 : 0;
        String[] labels = new String[first + batches.size() + (tools > 0 ? 1 : 0)];
        if (gateway) {
            SendLog.Counts c = sends.counts(ledger.events());
            labels[0] = "Gateway: " + c.sent + " of " + c.counted + " on its chain (saved since it was set up)";
        }
        for (int i = 0; i < batches.size(); i++)
            labels[first + i] = BatchView.line(batches.get(i));
        if (tools > 0)
            labels[labels.length - 1] = "Records from the tools (" + tools + ")";
        new AlertDialog.Builder(getMapView().getContext())
                .setTitle(TITLE + " (" + batches.size() + ")")
                .setItems(labels, (d, which) -> {
                    String title;
                    String text;
                    if (which < first) {
                        title = "Gateway";
                        text = SendText.counts(sends, sends.counts(ledger.events()));
                    } else if (which - first < batches.size()) {
                        Ledger.Batch b = batches.get(which - first);
                        title = b.id;
                        text = BatchView.detail(ledger, b, sends);
                    } else {
                        title = "Records from the tools";
                        text = BatchView.tools(ledger);
                    }
                    PetDialogs.builder(pluginContext, title, PetDialogs.text(pluginContext, text))
                            .setNegativeButton("Close", null)
                            .setPositiveButton("Back to the list", (d2, w2) -> list(ledger, sends))
                            .show();
                })
                .setNegativeButton("Close", null)
                .show();
    }
}
