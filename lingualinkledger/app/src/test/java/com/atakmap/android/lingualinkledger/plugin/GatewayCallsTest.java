package com.atakmap.android.lingualinkledger.plugin;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

import org.junit.Test;

import java.io.File;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * BlockchainService on Track B (A3a; GW-01's minimum, D72, 4). Its address,
 * CA and key come only from GatewaySettings, read on every call; with none
 * set, every call refuses before a request, as App v1 did (D45). Writes send
 * this phone's key, reads do not; every request trusts only the CA and
 * follows no redirect (a redirect would carry X-PET-Key elsewhere). Status
 * calls checkHealth (D85, b); the writes (D94) call createRecord, health
 * and recordHash, only through GatewayLink. Read from the source, since its
 * OkHttp comes from ATAK at run time.
 */
public class GatewayCallsTest {

    private static final Pattern PUBLIC_CALL = Pattern.compile(
            "public static (?:void|SendOutcome|GatewayHealth|String) (\\w+)\\([^)]*\\)(?: throws \\w+)?\\s*\\{");
    private static final List<String> READS = java.util.Arrays.asList("checkHealth", "health", "recordHash");

    @Test
    public void theAddressComesOnlyFromTheSettings() throws Exception {
        String src = source("BlockchainService.java");
        assertFalse("no address in the code", src.contains("http://") || src.contains("https://"));
        assertFalse(src.contains("GATEWAY_BASE_URL"));
    }

    @Test
    public void everyPublicCallReadsTheSettingsAndRefusesFirst() throws Exception {
        Map<String, String> calls = publicCalls(source("BlockchainService.java"));
        assertEquals("[createRecord, health, recordHash, verifyRecord, checkHealth]", calls.keySet().toString());
        for (Map.Entry<String, String> call : calls.entrySet()) {
            String refusal = READS.contains(call.getKey()) ? "readRefusal" : "writeRefusal";
            String start = "GatewaySettings gateway = GatewayPrefs.read();\n"
                    + "if (gateway." + refusal + "() != null) {";
            assertTrue(call.getKey() + " must read the settings and refuse first",
                    squeezed(call.getValue()).startsWith(start));
        }
    }

    @Test
    public void writesSendThePhonesKeyAndReadsDoNot() throws Exception {
        Map<String, String> calls = publicCalls(source("BlockchainService.java"));
        String header = ".addHeader(KEY_HEADER, gateway.key)";
        assertTrue(calls.get("createRecord").contains(header));
        assertTrue(calls.get("verifyRecord").contains(header));
        for (String read : READS)
            assertFalse(read, calls.get(read).contains("KEY_HEADER"));
        assertTrue(source("BlockchainService.java").contains("KEY_HEADER = \"X-PET-Key\";"));
    }

    @Test
    public void everyRequestTrustsOnlyTheCaAndFollowsNoRedirect() throws Exception {
        String src = source("BlockchainService.java");
        Map<String, String> calls = publicCalls(src);
        for (Map.Entry<String, String> call : calls.entrySet()) {
            String body = call.getValue();
            assertTrue(call.getKey(), body.contains("https = clientFor(gateway);"));
            assertTrue(call.getKey(), body.contains("https.newCall(request)"));
            assertFalse(call.getKey(), body.contains("client.newCall("));
        }
        assertTrue(src.contains(".sslSocketFactory(GatewayTls.socketFactory(trust), trust)"));
        assertTrue(src.contains("GatewayTls.trustOnly(gateway.ca)"));
        assertTrue(src.contains(".followRedirects(false)"));
        assertTrue(src.contains(".followSslRedirects(false)"));
    }

    @Test
    public void theKeyIsNeverLogged() throws Exception {
        for (String line : source("BlockchainService.java").split("\n")) {
            if (line.contains("Log."))
                assertFalse(line.trim(), line.contains("gateway.key") || line.contains("KEY_HEADER")
                        || line.contains("gateway)") || line.contains("request.headers"));
        }
    }

    /** D85: Status's health check; D94: the writes, only through GatewayLink. */
    @Test
    public void onlyStatusAndTheWritesCallIt() throws Exception {
        assertEquals("[GatewayLink.java:createRecord, GatewayLink.java:health, GatewayLink.java:recordHash, "
                + "LinguaLinkLedger.java:checkHealth]", callers("BlockchainService").toString());
    }

    /**
     * D94, b and a: only the stage flow sends after a save, so the tools'
     * records never reach the gateway; Status and Saved batches read what
     * was sent and offer Send unsent.
     */
    @Test
    public void onlyTheStageFlowSendsAfterASave() throws Exception {
        assertEquals("[LinguaLinkLedger.java:noteHealth, LinguaLinkLedger.java:observe, "
                + "LinguaLinkLedger.java:sendUnsent, RecordStage.java:afterSave, RecordStage.java:observeInBackground, "
                + "SavedBatches.java:observe]", callers("SendFlow").toString());
        String tools = source("ToolFlows.java");
        assertFalse(tools.contains("SendFlow") || tools.contains("Sender.") || tools.contains("createRecord"));
    }

    /** Every call of cls's static methods outside cls, as "File.java:method", sorted, each once. */
    private static List<String> callers(String cls) throws Exception {
        File dir = new File(sourceDir(), "com/atakmap/android/lingualinkledger/plugin".replace('/', File.separatorChar));
        File[] files = dir.listFiles((d, n) -> n.endsWith(".java") && !n.equals(cls + ".java"));
        assertTrue(files != null && files.length > 10);
        Pattern call = Pattern.compile("\\b" + cls + "\\.(\\w+)\\(");
        java.util.TreeSet<String> found = new java.util.TreeSet<>();
        for (File f : files) {
            Matcher m = call.matcher(new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8));
            while (m.find())
                found.add(f.getName() + ":" + m.group(1));
        }
        return new ArrayList<>(found);
    }

    /** Each public static method's body, by name, in order. */
    private static Map<String, String> publicCalls(String src) {
        Map<String, String> calls = new LinkedHashMap<>();
        Matcher m = PUBLIC_CALL.matcher(src);
        List<int[]> starts = new ArrayList<>();
        List<String> names = new ArrayList<>();
        while (m.find()) {
            names.add(m.group(1));
            starts.add(new int[] {m.end()});
        }
        for (int i = 0; i < names.size(); i++) {
            int from = starts.get(i)[0];
            int depth = 1;
            int at = from;
            while (depth > 0) {
                char c = src.charAt(at++);
                if (c == '{')
                    depth++;
                else if (c == '}')
                    depth--;
            }
            calls.put(names.get(i), src.substring(from, at - 1));
        }
        return calls;
    }

    /** Lines trimmed, comments and blank lines dropped. */
    private static String squeezed(String body) {
        StringBuilder sb = new StringBuilder();
        for (String line : body.split("\n")) {
            String t = line.replaceAll("//.*$", "").trim();
            if (!t.isEmpty())
                sb.append(t).append('\n');
        }
        return sb.toString();
    }

    private static String source(String name) throws Exception {
        File f = new File(sourceDir(), ("com/atakmap/android/lingualinkledger/plugin/" + name)
                .replace('/', File.separatorChar));
        return new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8).replace("\r\n", "\n");
    }

    /** app\src\main\java, found by walking up from the test's working folder. */
    private static File sourceDir() {
        String rel = "src" + File.separator + "main" + File.separator + "java";
        for (File d = new File(System.getProperty("user.dir")).getAbsoluteFile(); d != null;
                d = d.getParentFile()) {
            for (File candidate : new File[] {new File(d, rel), new File(d, "app" + File.separator + rel)}) {
                if (new File(candidate, "com").isDirectory())
                    return candidate;
            }
        }
        throw new IllegalStateException(rel + " not found above " + System.getProperty("user.dir"));
    }
}
