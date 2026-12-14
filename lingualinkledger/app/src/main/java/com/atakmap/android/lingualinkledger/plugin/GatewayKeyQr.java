package com.atakmap.android.lingualinkledger.plugin;

import java.util.List;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * This phone's gateway key, read from a QR code shown on the PC's screen
 * (D85, a; lingualinkledger\tools\ShowPhoneKeyQr.java), by the plugin's own
 * decoder. The code's text is "pet-gateway-key:1:" then the phone's name
 * (as in the gateway's PET_GATEWAY_PHONE_KEYS), ":" and the key. Exactly one
 * code must be in the photo; anything else, a batch label among it, is
 * refused. No message ever holds the key.
 */
final class GatewayKeyQr {

    /** ShowPhoneKeyQr.java writes the same (GatewayKeyQrTest checks it). */
    static final String PREFIX = "pet-gateway-key:1:";

    private static final Pattern TEXT = Pattern.compile(
            Pattern.quote(PREFIX) + "([A-Za-z0-9_-]{1,32}):([^:]*)");

    enum Outcome {
        /** One code, holding a usable key. */
        KEY,
        /** One code, but not a PET gateway key. */
        NOT_A_KEY,
        /** One PET gateway key code, but the key is not usable. */
        BAD_KEY,
        /** No code could be read. */
        NO_CODE,
        /** Two or more codes. */
        SEVERAL_CODES
    }

    final Outcome outcome;
    /** The phone's name, when the code is a PET gateway key; else null. */
    final String phone;
    /** The key, only when outcome is KEY; else null. */
    final String key;
    private final int codesFound;

    private GatewayKeyQr(Outcome outcome, String phone, String key, int codesFound) {
        this.outcome = outcome;
        this.phone = phone;
        this.key = key;
        this.codesFound = codesFound;
    }

    /** From the texts QrDecoder found in one photo. */
    static GatewayKeyQr of(List<String> texts) {
        if (texts.isEmpty())
            return new GatewayKeyQr(Outcome.NO_CODE, null, null, 0);
        if (texts.size() > 1)
            return new GatewayKeyQr(Outcome.SEVERAL_CODES, null, null, texts.size());
        Matcher m = TEXT.matcher(texts.get(0));
        if (!m.matches())
            return new GatewayKeyQr(Outcome.NOT_A_KEY, null, null, 1);
        if (GatewaySettings.keyProblem(m.group(2)) != null || !m.group(2).equals(m.group(2).trim()))
            return new GatewayKeyQr(Outcome.BAD_KEY, m.group(1), null, 1);
        return new GatewayKeyQr(Outcome.KEY, m.group(1), m.group(2), 1);
    }

    /** What to tell the user when no key was read; null when one was. */
    String problem() {
        switch (outcome) {
            case NO_CODE:
                return "No QR code could be read in this photo. Fill the photo with the code on the "
                        + "PC's screen, square on and without glare, then take it again.";
            case SEVERAL_CODES:
                return "This photo shows " + codesFound + " QR codes. Photograph only the key's code.";
            case NOT_A_KEY:
                return "This QR code is not a PET gateway key. Show this phone's key on the PC "
                        + "(ShowPhoneKeyQr), then take the photo again.";
            case BAD_KEY:
                return "This is a PET gateway key code, but the key in it is not usable: "
                        + GatewaySettings.BAD_KEY;
            default:
                return null;
        }
    }
}
