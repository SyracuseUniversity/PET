package com.atakmap.android.lingualinkledger.plugin;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;

/**
 * The unit tests' TLS files (GatewaySettingsTest, GatewayTlsTest): two
 * throwaway CAs, each with a server certificate for 127.0.0.1 only, made
 * with the JDK's keytool in app\build\test-tls the first time a test needs
 * them. Made at test time, so no key or certificate is ever in git
 * (.gitignore's *.p12 and *.pem, PL-01), and each CA's keystore is deleted
 * once its server certificate is signed. TEST ONLY: not the demo CA.
 *
 *   test-ca.pem, other-ca.pem       the two CAs' certificates
 *   server.p12, server-other.p12    a server key and certificate from each
 *   leaf.pem                        server.p12's certificate (not a CA)
 */
final class TestTls {

    static final String PASSWORD = "unit-test";
    private static final String DAYS = "7300";
    private static File dir;

    private TestTls() {
    }

    static synchronized File file(String name) {
        if (dir == null)
            dir = make();
        return new File(dir, name);
    }

    static String text(String name) {
        try {
            return new String(Files.readAllBytes(file(name).toPath()), StandardCharsets.US_ASCII);
        } catch (IOException e) {
            throw new IllegalStateException(e);
        }
    }

    private static File make() {
        File base = new File(System.getProperty("user.dir")).getAbsoluteFile();
        if (new File(base, "app" + File.separator + "build.gradle").isFile())
            base = new File(base, "app");
        File d = new File(base, "build" + File.separator + "test-tls");
        File done = new File(d, "done");
        if (done.isFile())
            return d;
        try {
            if (d.isDirectory()) {
                for (File f : d.listFiles())
                    Files.delete(f.toPath());
            }
            Files.createDirectories(d.toPath());
            ca(d, "test-ca", "CN=PET unit-test CA (TEST ONLY)");
            ca(d, "other-ca", "CN=PET unit-test other CA (TEST ONLY)");
            server(d, "server", "test-ca");
            server(d, "server-other", "other-ca");
            Files.copy(new File(d, "server.crt").toPath(), new File(d, "leaf.pem").toPath());
            for (String f : new String[] {"test-ca.ca.p12", "other-ca.ca.p12", "server.csr",
                    "server.crt", "server-other.csr", "server-other.crt"})
                Files.delete(new File(d, f).toPath());
            Files.write(done.toPath(), new byte[0]);
            return d;
        } catch (IOException | InterruptedException e) {
            throw new IllegalStateException("could not make the test TLS files in " + d, e);
        }
    }

    private static void ca(File d, String name, String dname) throws IOException, InterruptedException {
        keytool(d, "-genkeypair", "-alias", "ca", "-keyalg", "EC", "-groupname", "secp256r1",
                "-dname", dname, "-validity", DAYS,
                "-ext", "bc:c=ca:true,pathlen:0", "-ext", "ku:c=keyCertSign,cRLSign",
                "-keystore", name + ".ca.p12", "-storetype", "PKCS12",
                "-storepass", PASSWORD, "-keypass", PASSWORD);
        keytool(d, "-exportcert", "-rfc", "-alias", "ca", "-keystore", name + ".ca.p12",
                "-storepass", PASSWORD, "-file", name + ".pem");
    }

    private static void server(File d, String name, String ca) throws IOException, InterruptedException {
        keytool(d, "-genkeypair", "-alias", "server", "-keyalg", "EC", "-groupname", "secp256r1",
                "-dname", "CN=127.0.0.1", "-validity", DAYS,
                "-keystore", name + ".p12", "-storetype", "PKCS12",
                "-storepass", PASSWORD, "-keypass", PASSWORD);
        keytool(d, "-certreq", "-alias", "server", "-keystore", name + ".p12",
                "-storepass", PASSWORD, "-file", name + ".csr");
        keytool(d, "-gencert", "-rfc", "-alias", "ca", "-keystore", ca + ".ca.p12",
                "-storepass", PASSWORD, "-infile", name + ".csr", "-outfile", name + ".crt",
                "-validity", DAYS, "-ext", "bc:c=ca:false", "-ext", "ku:c=digitalSignature",
                "-ext", "eku=serverAuth", "-ext", "san=ip:127.0.0.1");
        keytool(d, "-importcert", "-noprompt", "-alias", "ca", "-file", ca + ".pem",
                "-keystore", name + ".p12", "-storepass", PASSWORD);
        keytool(d, "-importcert", "-alias", "server", "-file", name + ".crt",
                "-keystore", name + ".p12", "-storepass", PASSWORD);
    }

    private static void keytool(File d, String... args) throws IOException, InterruptedException {
        boolean windows = System.getProperty("os.name", "").toLowerCase(java.util.Locale.ROOT).contains("win");
        File keytool = new File(System.getProperty("java.home"),
                "bin" + File.separator + (windows ? "keytool.exe" : "keytool"));
        List<String> command = new ArrayList<>();
        command.add(keytool.getPath());
        command.addAll(Arrays.asList(args));
        Process p = new ProcessBuilder(command).directory(d).redirectErrorStream(true).start();
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        try (InputStream in = p.getInputStream()) {
            byte[] buf = new byte[4096];
            for (int n; (n = in.read(buf)) > 0; )
                out.write(buf, 0, n);
        }
        if (p.waitFor() != 0)
            throw new IOException("keytool " + args[0] + " failed: " + out.toString("UTF-8"));
    }
}
