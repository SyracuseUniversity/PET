package com.atakmap.android.lingualinkledger.plugin;

import android.app.AlertDialog;
import android.content.Context;
import android.text.InputType;
import android.widget.EditText;
import android.widget.LinearLayout;

import com.atakmap.coremap.log.Log;

import java.io.File;
import java.io.IOException;
import java.util.ArrayList;
import java.util.List;

/**
 * Settings (D85, a): what the host's connection package set for the
 * gateway, and this phone's key. The key is entered by photographing the
 * QR code the PC shows for this phone (tools\ShowPhoneKeyQr.java), read by
 * the plugin's own decoder, or typed as the fallback. It is kept in ATAK's
 * private preferences and never shown. The photo of the code holds the
 * key, so it is read in the background and deleted at once.
 */
final class GatewaySettingsDialog {

    private static final String TAG = "LinguaLinkLedger.Settings";
    private static final String TITLE = "Settings";
    private static final String SCAN = "Scan key";

    private final Context pluginContext;

    GatewaySettingsDialog(Context pluginContext) {
        this.pluginContext = pluginContext;
    }

    void show() {
        final GatewaySettings gateway = GatewayPrefs.read();
        PetDialogs.builder(pluginContext, TITLE, PetDialogs.text(pluginContext, GatewayStatus.settings(gateway)))
                .setPositiveButton(SCAN, (d, w) -> scanKey())
                .setNeutralButton("Type key", (d, w) -> typeKey(gateway.key != null))
                .setNegativeButton("Close", null)
                .show();
    }

    // --- typed, the fallback

    private void typeKey(boolean keySet) {
        final EditText field = new EditText(pluginContext);
        field.setSingleLine(true);
        // shown while typed, so it can be checked, but never learned or suggested by the keyboard
        field.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD
                | InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS);
        field.setHint("16 to 128 letters and digits");
        LinearLayout box = new LinearLayout(pluginContext);
        box.setOrientation(LinearLayout.VERTICAL);
        box.addView(PetDialogs.text(pluginContext, "Type this phone's key exactly as the PC shows it."));
        int pad = PetDialogs.dp(pluginContext, 16);
        box.setPadding(0, 0, 0, pad);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        lp.setMargins(pad, 0, pad, 0);
        box.addView(field, lp);
        AlertDialog.Builder b = PetDialogs.builder(pluginContext, "Type key", box)
                .setPositiveButton("Save", (d, w) -> saveTyped(field.getText().toString()))
                .setNegativeButton("Cancel", null);
        if (keySet)
            b.setNeutralButton("Remove key", (d, w) -> done(GatewayPrefs.removeKey()
                    ? "This phone's key is removed." : "The key could not be removed. Try again."));
        b.show();
    }

    private void saveTyped(String typed) {
        String problem = GatewaySettings.keyProblem(typed);
        if (problem != null) {
            PetDialogs.builder(pluginContext, "Type key", PetDialogs.text(pluginContext, problem))
                    .setPositiveButton("Type again", (d, w) -> typeKey(GatewayPrefs.read().key != null))
                    .setNegativeButton("Close", null)
                    .show();
            return;
        }
        done(GatewayPrefs.saveKey(typed) ? "This phone's key is saved." : "The key could not be saved. Try again.");
    }

    // --- scanned from the PC's screen

    private void scanKey() {
        final PhotoSession session;
        try {
            session = PhotoSession.begin(CameraCapture.photoRoot());
        } catch (IOException e) {
            Log.w(TAG, "no folder for the photo", e);
            PetDialogs.showMessage(pluginContext, SCAN, "The phone could not make a folder for the photo. "
                    + "Check that it has free storage, then try again.");
            return;
        }
        CameraCapture.start(session, new CameraCapture.Callback() {
            @Override
            public void onPhoto(File photo, long returnedAtMs) {
                read(session, photo);
            }

            @Override
            public void onCancelled() {
                Log.d(TAG, "camera closed without a photo");
                session.end();
            }

            @Override
            public void onProblem(String message) {
                session.end();
                PetDialogs.showMessage(pluginContext, SCAN, message);
            }
        });
    }

    private void read(final PhotoSession session, final File photo) {
        final AlertDialog wait = PetDialogs.builder(pluginContext, SCAN,
                PetDialogs.text(pluginContext, "Reading the code..."))
                .setCancelable(false)
                .show();
        PetThreads.background("read the key code", () -> {
            GatewayKeyQr scan = null;
            try {
                PhotoPixels pixels = new PhotoPixels(photo);
                int[] size = pixels.size();
                List<String> texts = PhotoLabelReader.texts(size[0], size[1], pixels, new ArrayList<>());
                scan = texts == null ? null : GatewayKeyQr.of(texts);
                Log.d(TAG, "key code: " + (scan == null ? "photo unreadable" : scan.outcome)); // never the key
            } catch (Throwable t) {
                // anything thrown here would end ATAK's process: report it instead
                Log.e(TAG, "reading the key photo failed", t);
            } finally {
                session.end(); // the photo holds the key: it goes at once
            }
            final GatewayKeyQr result = scan;
            PetThreads.onMain(() -> {
                wait.dismiss();
                showScan(result);
            });
        });
    }

    private void showScan(GatewayKeyQr scan) {
        if (scan != null && scan.outcome == GatewayKeyQr.Outcome.KEY) {
            done(GatewayPrefs.saveKey(scan.key) ? "The key for " + scan.phone + " is saved on this phone."
                    : "The key could not be saved. Try again.");
            return;
        }
        String problem = scan == null ? "This photo could not be read. Take it again." : scan.problem();
        PetDialogs.builder(pluginContext, SCAN, PetDialogs.text(pluginContext,
                        problem + "\n\nThe photo has been deleted."))
                .setPositiveButton("Take again", (d, w) -> scanKey())
                .setNeutralButton("Type key", (d, w) -> typeKey(GatewayPrefs.read().key != null))
                .setNegativeButton("Close", null)
                .show();
    }

    private void done(String message) {
        PetDialogs.builder(pluginContext, TITLE, PetDialogs.text(pluginContext, message))
                .setPositiveButton("Close", null)
                .setNeutralButton(TITLE, (d, w) -> show())
                .show();
    }
}
