package com.atakmap.android.lingualinkledger.plugin;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

import org.junit.Test;

import java.util.Date;
import java.util.TimeZone;

/**
 * Status and Settings' gateway text (D85, b): "not set up yet" with no
 * address; otherwise the host, the health check's result and its time; the
 * key never shown, only whether it is set.
 */
public class GatewayStatusTest {

    private static final String KEY = "Ab3dEf6hIj9kLm2nOp5qRs8tUv1wXy4z";
    private static final String CA = GatewaySettingsTest.resource("test-ca.pem");
    private static final TimeZone NEW_YORK = TimeZone.getTimeZone("America/New_York");
    /** 31 Oct 2026, 18:05:31 UTC: 14:05:31 EDT. */
    private static final long AT = 1793469931000L;
    private static final String SAVED = "(3 saved).";
    /** D94: Status's numbers, as SendText.counts gives them. */
    private static final String SENDS = "Saved since this gateway was set up: 1. On its chain: 1.";

    private static GatewaySettings set(String key) {
        return GatewaySettings.of("https://127.0.0.1:5443", key, CA, new Date());
    }

    @Test
    public void noAddressIsNotSetUpYet() {
        String s = GatewayStatus.status(GatewaySettings.of(null, KEY, CA, new Date()), null, SAVED, SENDS, "1.0", NEW_YORK);
        assertTrue(s, s.startsWith("Gateway: not set up yet. Records are kept on this phone (3 saved)."));
        assertFalse(s.contains("Checking"));
        assertTrue(s.endsWith("App version: 1.0"));
    }

    @Test
    public void whileTheCheckRunsTheHostIsShown() {
        String s = GatewayStatus.status(set(KEY), null, SAVED, SENDS, "1.0", NEW_YORK);
        assertTrue(s, s.startsWith("Gateway: 127.0.0.1:5443\n" + GatewayStatus.CHECKING + "\n"));
        assertFalse(s.contains("Checked at"));
    }

    @Test
    public void reachableShowsTheChainAndTheTime() {
        GatewayHealth h = GatewayHealth.answered(GatewayHealthTest.HEALTH, AT);
        String s = GatewayStatus.status(set(KEY), h, SAVED, SENDS, "1.0", NEW_YORK);
        assertTrue(s, s.startsWith("Gateway: 127.0.0.1:5443\nReachable: chain ID 31337 (Hardhat).\n"
                + "Checked at 14:05:31 EDT.\nThis phone's key: set.\n"));
        assertTrue(s, s.contains("Records are kept on this phone (3 saved).\n" + SENDS));
    }

    @Test
    public void notReachableShowsTheReasonAndTheTime() {
        GatewayHealth h = GatewayHealth.notReachable(GatewayHealth.CERT_CA, AT);
        String s = GatewayStatus.status(set(null), h, SAVED, SENDS, "1.0", NEW_YORK);
        assertTrue(s, s.startsWith("Gateway: 127.0.0.1:5443\nNot reachable: " + GatewayHealth.CERT_CA
                + "\nChecked at 14:05:31 EDT.\nThis phone's key: not set (see Settings).\n"));
    }

    @Test
    public void unusableSettingsAreNotReachableWithTheirReason() {
        GatewaySettings noCa = GatewaySettings.of("https://127.0.0.1:5443", KEY, null, new Date());
        String s = GatewayStatus.status(noCa, GatewayHealth.notReachable(noCa.readRefusal(), AT), SAVED, SENDS, "1.0",
                NEW_YORK);
        assertTrue(s, s.startsWith("Gateway: 127.0.0.1:5443\nNot reachable: " + GatewaySettings.NO_CA));
        GatewaySettings cleartext = GatewaySettings.of("http://127.0.0.1:5000", KEY, CA, new Date());
        s = GatewayStatus.status(cleartext, GatewayHealth.notReachable(cleartext.readRefusal(), AT), SAVED, SENDS,
                "1.0", NEW_YORK);
        assertTrue(s, s.startsWith("Gateway: the address is not usable\nNot reachable: "
                + GatewaySettings.NOT_HTTPS));
    }

    @Test
    public void theKeyIsNeverShown() {
        GatewayHealth h = GatewayHealth.answered(GatewayHealthTest.HEALTH, AT);
        for (String s : new String[] {
                GatewayStatus.status(set(KEY), h, SAVED, SENDS, "1.0", NEW_YORK),
                GatewayStatus.status(set(KEY), null, SAVED, SENDS, "1.0", NEW_YORK),
                GatewayStatus.settings(set(KEY)),
                GatewayStatus.settings(GatewaySettings.of(null, KEY, null, new Date()))}) {
            assertFalse(s, s.contains(KEY));
            assertFalse(s, s.contains(KEY.substring(0, 8)));
        }
    }

    @Test
    public void settingsShowWhatThePackageSet() {
        String s = GatewayStatus.settings(set(null));
        assertTrue(s, s.contains("Address: https://127.0.0.1:5443\n"));
        assertTrue(s, s.contains("Certificate authority: CN=PET unit-test CA (TEST ONLY), valid until 20"));
        assertTrue(s, s.contains("THIS PHONE'S KEY\nNot set."));
        assertTrue(GatewayStatus.settings(GatewaySettings.of(null, null, null, new Date()))
                .contains("Not set up yet: import the host's connection package in ATAK."));
        assertTrue(GatewayStatus.settings(set(KEY)).contains("THIS PHONE'S KEY\nSet."));
    }

    @Test
    public void theTimeIsThePhonesOwnZone() {
        GatewayHealth h = GatewayHealth.notReachable(GatewayHealth.NO_ANSWER, AT);
        assertTrue(GatewayStatus.status(set(KEY), h, SAVED, SENDS, "1.0", TimeZone.getTimeZone("UTC"))
                .contains("Checked at 18:05:31 UTC."));
        assertEquals(1793469931000L, AT);
    }
}
