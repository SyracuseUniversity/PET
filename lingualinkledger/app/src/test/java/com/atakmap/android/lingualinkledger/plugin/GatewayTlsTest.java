package com.atakmap.android.lingualinkledger.plugin;

import static org.junit.Assert.assertArrayEquals;
import static org.junit.Assert.assertEquals;
import static org.junit.Assert.fail;

import org.junit.Test;

import java.io.FileInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.InetAddress;
import java.net.Proxy;
import java.net.Socket;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.security.KeyStore;
import java.security.cert.X509Certificate;

import javax.net.ssl.HttpsURLConnection;
import javax.net.ssl.KeyManagerFactory;
import javax.net.ssl.SSLContext;
import javax.net.ssl.SSLException;
import javax.net.ssl.SSLServerSocket;
import javax.net.ssl.X509TrustManager;

/**
 * HTTPS to the gateway trusts only the demo CA (Handoff 2 Section 9, THE
 * PHONE AND THE GATEWAY): a real handshake with a server on 127.0.0.1,
 * whose certificate comes from the throwaway test CA or from another one
 * (TestTls).
 */
public class GatewayTlsTest {

    @Test
    public void theOnlyIssuerTrustedIsTheCa() throws Exception {
        X509Certificate ca = GatewaySettingsTest.certificate("test-ca.pem");
        assertArrayEquals(new X509Certificate[] {ca}, GatewayTls.trustOnly(ca).getAcceptedIssuers());
    }

    @Test
    public void aServerFromTheCaIsReached() throws Exception {
        X509TrustManager trust = GatewayTls.trustOnly(GatewaySettingsTest.certificate("test-ca.pem"));
        try (OneRequestServer server = new OneRequestServer("server.p12")) {
            assertEquals(200, get(server.port, trust));
        }
    }

    @Test
    public void aServerFromAnotherCaIsRefused() throws Exception {
        X509TrustManager trust = GatewayTls.trustOnly(GatewaySettingsTest.certificate("test-ca.pem"));
        try (OneRequestServer server = new OneRequestServer("server-other.p12")) {
            get(server.port, trust);
            fail("a certificate from another CA must be refused");
        } catch (SSLException expected) {
            // the handshake fails: nothing was sent
        }
    }

    private static int get(int port, X509TrustManager trust) throws Exception {
        HttpsURLConnection c = (HttpsURLConnection) new URL("https://127.0.0.1:" + port + "/health")
                .openConnection(Proxy.NO_PROXY);
        c.setSSLSocketFactory(GatewayTls.socketFactory(trust));
        c.setConnectTimeout(5000);
        c.setReadTimeout(5000);
        try {
            return c.getResponseCode();
        } finally {
            c.disconnect();
        }
    }

    /** Answers one HTTPS request with 200 on 127.0.0.1, with a test certificate. */
    static final class OneRequestServer implements AutoCloseable {
        final SSLServerSocket socket;
        final int port;

        OneRequestServer(String p12) throws Exception {
            char[] password = TestTls.PASSWORD.toCharArray();
            KeyStore keys = KeyStore.getInstance("PKCS12");
            try (InputStream in = new FileInputStream(TestTls.file(p12))) {
                keys.load(in, password);
            }
            KeyManagerFactory kmf = KeyManagerFactory.getInstance(KeyManagerFactory.getDefaultAlgorithm());
            kmf.init(keys, password);
            SSLContext tls = SSLContext.getInstance("TLS");
            tls.init(kmf.getKeyManagers(), null, null);
            socket = (SSLServerSocket) tls.getServerSocketFactory()
                    .createServerSocket(0, 1, InetAddress.getByName("127.0.0.1"));
            port = socket.getLocalPort();
            Thread t = new Thread(this::answerOne, "OneRequestServer");
            t.setDaemon(true);
            t.start();
        }

        private void answerOne() {
            try (Socket s = socket.accept()) {
                InputStream in = s.getInputStream();
                int last4 = 0;
                for (int b; (b = in.read()) >= 0; ) {
                    last4 = (last4 << 8) | b;
                    if (last4 == 0x0d0a0d0a)
                        break;
                }
                OutputStream out = s.getOutputStream();
                out.write("HTTP/1.1 200 OK\r\nContent-Length: 2\r\nConnection: close\r\n\r\nok"
                        .getBytes(StandardCharsets.US_ASCII));
                out.flush();
            } catch (IOException e) {
                // a refused handshake ends here
            }
        }

        @Override
        public void close() throws IOException {
            socket.close();
        }
    }
}
