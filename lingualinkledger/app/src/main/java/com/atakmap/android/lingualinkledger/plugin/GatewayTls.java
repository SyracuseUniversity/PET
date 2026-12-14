package com.atakmap.android.lingualinkledger.plugin;

import java.io.IOException;
import java.security.GeneralSecurityException;
import java.security.KeyStore;
import java.security.cert.X509Certificate;

import javax.net.ssl.SSLContext;
import javax.net.ssl.SSLSocketFactory;
import javax.net.ssl.TrustManager;
import javax.net.ssl.TrustManagerFactory;
import javax.net.ssl.X509TrustManager;

/**
 * HTTPS to the gateway trusts only the demo CA (Handoff 2 Section 9, THE
 * PHONE AND THE GATEWAY): not Android's own CAs, and not any the phone's
 * user has added. The host name is still checked against the certificate
 * (OkHttp's default verifier).
 */
final class GatewayTls {

    private GatewayTls() {
    }

    /** A trust manager whose only trust anchor is ca. */
    static X509TrustManager trustOnly(X509Certificate ca) throws GeneralSecurityException {
        KeyStore anchors = KeyStore.getInstance(KeyStore.getDefaultType());
        try {
            anchors.load(null, null);
        } catch (IOException e) {
            throw new GeneralSecurityException(e);
        }
        anchors.setCertificateEntry("pet-gateway-ca", ca);
        TrustManagerFactory tmf = TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm());
        tmf.init(anchors);
        for (TrustManager tm : tmf.getTrustManagers()) {
            if (tm instanceof X509TrustManager)
                return (X509TrustManager) tm;
        }
        throw new GeneralSecurityException("no X509TrustManager");
    }

    static SSLSocketFactory socketFactory(X509TrustManager trust) throws GeneralSecurityException {
        SSLContext tls = SSLContext.getInstance("TLS");
        tls.init(null, new TrustManager[] {trust}, null);
        return tls.getSocketFactory();
    }
}
