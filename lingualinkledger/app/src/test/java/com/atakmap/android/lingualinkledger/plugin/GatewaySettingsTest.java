package com.atakmap.android.lingualinkledger.plugin;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNotNull;
import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertTrue;

import org.junit.Test;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.cert.CertificateFactory;
import java.security.cert.X509Certificate;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Date;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;

/**
 * The gateway's settings (A3a; GW-01's minimum, D72, 4): the address is
 * HTTPS only and nothing but a host and port, the retired hosts are refused
 * (D19, layer 4), this phone's key is needed for writes, and the CA must be
 * one certificate authority, valid now. Empty by default: nothing is sent.
 */
public class GatewaySettingsTest {

    private static final String KEY = "Ab3dEf6hIj9kLm2nOp5qRs8tUv1wXy4z"; // 32 letters and digits
    private static final String TEST_CA = resource("test-ca.pem");
    private static final Date NOW = new Date();

    private static GatewaySettings of(String address) {
        return GatewaySettings.of(address, KEY, TEST_CA, NOW);
    }

    private static void assertAddress(String expected, String given) {
        GatewaySettings s = of(given);
        assertNull(given + ": " + s.readRefusal(), s.readRefusal());
        assertEquals(given, expected, s.address);
    }

    private static void assertRefused(String given, String why) {
        GatewaySettings s = of(given);
        assertNull(given + " must be refused", s.address);
        assertEquals(given, why, s.readRefusal());
        assertEquals(given, why, s.writeRefusal());
    }

    // --- empty by default

    @Test
    public void nothingSetMeansNothingIsSent() {
        for (String empty : new String[] {null, "", "   "}) {
            GatewaySettings s = GatewaySettings.of(empty, null, null, NOW);
            assertEquals(GatewaySettings.NOT_SET, s.readRefusal());
            assertEquals(GatewaySettings.NOT_SET, s.writeRefusal());
            assertNull(s.address);
        }
    }

    @Test
    public void anAddressWithNothingElseIsStillNotEnough() {
        GatewaySettings s = GatewaySettings.of("https://127.0.0.1:5443", null, null, NOW);
        assertEquals(GatewaySettings.NO_CA, s.readRefusal());
        assertEquals(GatewaySettings.NO_CA, s.writeRefusal());
    }

    // --- the address

    @Test
    public void httpsAddressesAreAccepted() {
        assertAddress("https://127.0.0.1:5443", "https://127.0.0.1:5443");
        assertAddress("https://127.0.0.1:5443", "  https://127.0.0.1:5443/  ");
        assertAddress("https://localhost:5443", "HTTPS://LocalHost:5443");
        assertAddress("https://gateway.example.org", "https://gateway.example.org");
        assertAddress("https://gateway.example.org", "https://gateway.example.org./");
        assertAddress("https://192.168.8.20:5443", "https://192.168.8.20:5443");
        assertAddress("https://[::1]:5443", "https://[::1]:5443");
    }

    @Test
    public void cleartextAndOtherSchemesAreRefused() {
        assertRefused("http://127.0.0.1:5443", GatewaySettings.NOT_HTTPS);
        assertRefused("HTTP://127.0.0.1:5000", GatewaySettings.NOT_HTTPS);
        assertRefused("ftp://127.0.0.1", GatewaySettings.NOT_HTTPS);
        assertRefused("127.0.0.1:5443", GatewaySettings.NOT_HTTPS);
        assertRefused("//127.0.0.1:5443", GatewaySettings.NOT_HTTPS);
        assertRefused("https:127.0.0.1", GatewaySettings.NOT_HTTPS);
    }

    @Test
    public void anythingButAHostAndPortIsRefused() {
        for (String bad : new String[] {
                "https://user:pw@127.0.0.1:5443",
                "https://user@127.0.0.1:5443",
                "https://127.0.0.1:5443/create-record",
                "https://127.0.0.1:5443//",
                "https://127.0.0.1:5443/?x=1",
                "https://127.0.0.1:5443?x=1",
                "https://127.0.0.1:5443/#top",
                "https://127.0.0.1:0",
                "https://127.0.0.1:65536",
                "https://",
                "https:///create-record",
                "https://bad host:5443",
                "https://g\u00e4teway.example:5443",
                "https://127.0.0.1\n:5443",
                "https://127.0.0.1:54\u000043",
        }) {
            assertRefused(bad, GatewaySettings.BAD_ADDRESS);
        }
    }

    @Test
    public void theUrlForAPathIsTheAddressAndThePath() {
        assertEquals("https://127.0.0.1:5443/health", of("https://127.0.0.1:5443/").url("/health"));
    }

    // --- D19, layer 4: the retired hosts

    /** build.gradle's forbiddenHosts, passed in by the test task, so the names stay out of app/src. */
    private static List<String> retiredHosts() {
        String list = System.getProperty("pet.retiredHosts");
        assertNotNull("build.gradle must pass forbiddenHosts as pet.retiredHosts", list);
        List<String> hosts = new ArrayList<>(Arrays.asList(list.split(",")));
        assertEquals("two retired hosts (D19)", 2, hosts.size());
        return hosts;
    }

    @Test
    public void theHashesAreBuildGradlesForbiddenHosts() throws Exception {
        Set<String> expected = new HashSet<>();
        for (String host : retiredHosts())
            expected.add(sha256(host));
        assertEquals(expected, GatewaySettings.retiredHostHashes());
    }

    @Test
    public void theRetiredHostsAndTheirSubdomainsAreRefused() {
        for (String host : retiredHosts()) {
            for (String given : new String[] {
                    host, host.toUpperCase(Locale.ROOT), "www." + host, "a.b." + host, host + "."}) {
                assertRefused("https://" + given, GatewaySettings.RETIRED);
                assertRefused("https://" + given + ":5443/", GatewaySettings.RETIRED);
            }
        }
    }

    @Test
    public void namesThatOnlyLookLikeThemAreNot() {
        for (String host : retiredHosts()) {
            assertAddress("https://x" + host, "https://x" + host);
            assertAddress("https://" + host + ".example.org", "https://" + host + ".example.org");
        }
    }

    // --- this phone's key

    @Test
    public void readsNeedNoKeyButWritesDo() {
        GatewaySettings s = GatewaySettings.of("https://127.0.0.1:5443", null, TEST_CA, NOW);
        assertNull(s.readRefusal());
        assertEquals(GatewaySettings.NO_KEY, s.writeRefusal());
        assertNull(s.key);
    }

    @Test
    public void aKeyIs16To128LettersAndDigits() {
        String[] good = {KEY, "0123456789abcdef", repeat('k', 128), "\n  " + KEY + "\n"};
        String[] bad = {"short", "0123456789abcde", repeat('k', 129), KEY.substring(0, 10) + " " + KEY.substring(10),
                "Ab3dEf6h:j9kLm2nOp", "Ab3dEf6hIj9kLm2n\u00e9"};
        for (String k : good)
            assertNull(k, GatewaySettings.of("https://127.0.0.1:5443", k, TEST_CA, NOW).writeRefusal());
        for (String k : bad)
            assertEquals(k, GatewaySettings.BAD_KEY,
                    GatewaySettings.of("https://127.0.0.1:5443", k, TEST_CA, NOW).writeRefusal());
    }

    @Test
    public void theKeyIsNeverShownInText() {
        GatewaySettings s = of("https://127.0.0.1:5443");
        assertNull(s.writeRefusal());
        assertFalse(s.toString().contains(KEY));
        assertTrue(s.toString(), s.toString().contains("https://127.0.0.1:5443"));
    }

    // --- the CA

    @Test
    public void theTestCaIsAccepted() throws Exception {
        GatewaySettings s = of("https://127.0.0.1:5443");
        assertNull(s.writeRefusal());
        assertEquals(certificate("test-ca.pem"), s.ca);
        // as a .pref's entry may hold it: indented, with blank lines around
        String indented = "\n    " + TEST_CA.replace("\n", "\n    ") + "\n";
        assertEquals(certificate("test-ca.pem"),
                GatewaySettings.of("https://127.0.0.1:5443", KEY, indented, NOW).ca);
    }

    @Test
    public void aServerCertificateIsNotACa() {
        assertEquals(GatewaySettings.NOT_A_CA,
                GatewaySettings.of("https://127.0.0.1:5443", KEY, resource("leaf.pem"), NOW).readRefusal());
    }

    @Test
    public void anythingButOneCertificateIsRefused() {
        String two = TEST_CA + resource("other-ca.pem");
        String[] bad = {"not a certificate", two, TEST_CA.replace("M", "N"), "-----BEGIN CERTIFICATE-----\n-----END CERTIFICATE-----\n"};
        for (String pem : bad)
            assertEquals(pem, GatewaySettings.BAD_CA,
                    GatewaySettings.of("https://127.0.0.1:5443", KEY, pem, NOW).readRefusal());
    }

    @Test
    public void aCaOutsideItsDatesIsRefused() throws Exception {
        X509Certificate ca = certificate("test-ca.pem");
        Date after = new Date(ca.getNotAfter().getTime() + 1000);
        Date before = new Date(ca.getNotBefore().getTime() - 1000);
        assertEquals(GatewaySettings.CA_DATES,
                GatewaySettings.of("https://127.0.0.1:5443", KEY, TEST_CA, after).readRefusal());
        assertEquals(GatewaySettings.CA_DATES,
                GatewaySettings.of("https://127.0.0.1:5443", KEY, TEST_CA, before).readRefusal());
    }

    // --- helpers

    /** A PEM file made by TestTls. */
    static String resource(String name) {
        return TestTls.text(name);
    }

    static X509Certificate certificate(String name) throws Exception {
        return (X509Certificate) CertificateFactory.getInstance("X.509").generateCertificate(
                new java.io.ByteArrayInputStream(resource(name).getBytes(StandardCharsets.US_ASCII)));
    }

    private static String sha256(String s) throws Exception {
        byte[] d = MessageDigest.getInstance("SHA-256").digest(s.getBytes(StandardCharsets.US_ASCII));
        StringBuilder hex = new StringBuilder();
        for (byte b : d)
            hex.append(String.format(Locale.ROOT, "%02x", b & 0xff));
        return hex.toString();
    }

    private static String repeat(char c, int n) {
        char[] a = new char[n];
        Arrays.fill(a, c);
        return new String(a);
    }
}
