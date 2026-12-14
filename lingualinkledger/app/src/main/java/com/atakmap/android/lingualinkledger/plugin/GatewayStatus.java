package com.atakmap.android.lingualinkledger.plugin;

import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.Locale;
import java.util.TimeZone;

/**
 * The text of Status and of Settings' gateway part (D85, b). Plain Java, so
 * every case is tested on the PC. Neither ever shows the key: only whether
 * one is set.
 */
final class GatewayStatus {

    static final String NOT_SET_UP = "Gateway: not set up yet.";
    static final String CHECKING = "Checking that it answers...";

    private GatewayStatus() {
    }

    /**
     * Status: the gateway (not set up; or its host and the health check's
     * result and time, health null while the check runs), what is kept on
     * the phone, what was sent of it (D94: sends, SendText.counts), and the
     * app's version.
     */
    static String status(GatewaySettings gateway, GatewayHealth health, String saved, String sends,
                         String version, TimeZone zone) {
        StringBuilder sb = new StringBuilder();
        if (GatewaySettings.NOT_SET.equals(gateway.readRefusal())) {
            sb.append(NOT_SET_UP).append(" Records are kept on this phone ").append(saved);
        } else {
            sb.append("Gateway: ").append(gateway.host() != null ? gateway.host() : "the address is not usable")
                    .append('\n');
            if (health == null)
                sb.append(CHECKING);
            else if (health.reachable)
                sb.append("Reachable: chain ID ").append(health.chainId)
                        .append(health.chainName != null ? " (" + health.chainName + ")" : "").append('.');
            else
                sb.append("Not reachable: ").append(health.reason);
            if (health != null)
                sb.append("\nChecked at ").append(time(health.checkedAtMs, zone)).append('.');
            sb.append("\nThis phone's key: ").append(gateway.key != null ? "set." : "not set (see Settings).");
            sb.append("\n\nRecords are kept on this phone ").append(saved);
            if (sends != null)
                sb.append('\n').append(sends);
        }
        sb.append("\n\nSend Data Package uses ATAK's own sending.\n\nApp version: ").append(version);
        return sb.toString();
    }

    /** Settings' gateway part: what the connection package set, and whether the key is. */
    static String settings(GatewaySettings gateway) {
        StringBuilder sb = new StringBuilder("GATEWAY (set by the host's connection package)\n");
        if (GatewaySettings.NOT_SET.equals(gateway.readRefusal())) {
            sb.append("Not set up yet: import the host's connection package in ATAK.\n");
        } else {
            sb.append("Address: ").append(gateway.address != null ? gateway.address : "not usable").append('\n');
            sb.append("Certificate authority: ").append(gateway.ca != null
                    ? gateway.ca.getSubjectX500Principal().getName() + ", valid until "
                            + UtcTime.format(gateway.ca.getNotAfter().getTime()).substring(0, 10)
                    : "not usable").append('\n');
            if (gateway.readRefusal() != null)
                sb.append(gateway.readRefusal()).append('\n');
        }
        sb.append("\nTHIS PHONE'S KEY\n").append(gateway.key != null ? "Set." : "Not set.")
                .append(" Scan the QR code the PC shows for this phone, or type the key. "
                        + "It is kept in ATAK's private settings and never shown.");
        return sb.toString();
    }

    private static String time(long ms, TimeZone zone) {
        SimpleDateFormat f = new SimpleDateFormat("HH:mm:ss z", Locale.US);
        f.setTimeZone(zone);
        return f.format(new Date(ms));
    }
}
