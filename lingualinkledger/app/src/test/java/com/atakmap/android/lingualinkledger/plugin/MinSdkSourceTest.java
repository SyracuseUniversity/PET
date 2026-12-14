package com.atakmap.android.lingualinkledger.plugin;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertTrue;

import org.junit.Test;

import java.io.File;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.ArrayList;
import java.util.List;

/**
 * minSdk 21: java.nio.file and File.toPath() are API 26. The APK's API
 * check (tools\api_level_check.py) finds them after a build; this finds them
 * in the sources first, on the PC (D94: SendStore used them once, and the
 * API check failed on its APK). The unit tests may use them: they run on
 * the PC's Java.
 */
public class MinSdkSourceTest {

    @Test
    public void noPluginSourceUsesApi26FileCalls() throws IOException {
        File dir = new File(sourceDir(), "com/atakmap/android/lingualinkledger/plugin".replace('/', File.separatorChar));
        File[] files = dir.listFiles((d, n) -> n.endsWith(".java"));
        assertTrue(files != null && files.length > 10);
        List<String> found = new ArrayList<>();
        for (File f : files) {
            String src = new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8);
            // imports and calls, not a comment that names the package
            if (src.contains("import java.nio.file") || src.contains("java.nio.file.Files.")
                    || src.contains("java.nio.file.Paths.") || src.contains(".toPath()"))
                found.add(f.getName());
        }
        assertEquals("[]", found.toString());
    }

    /** app\src\main\java, found by walking up from the test's working folder. */
    private static File sourceDir() {
        String rel = "src" + File.separator + "main" + File.separator + "java";
        for (File d = new File(System.getProperty("user.dir")).getAbsoluteFile(); d != null; d = d.getParentFile()) {
            for (File candidate : new File[] {new File(d, rel), new File(d, "app" + File.separator + rel)}) {
                if (new File(candidate, "com").isDirectory())
                    return candidate;
            }
        }
        throw new IllegalStateException(rel + " not found above " + System.getProperty("user.dir"));
    }
}
