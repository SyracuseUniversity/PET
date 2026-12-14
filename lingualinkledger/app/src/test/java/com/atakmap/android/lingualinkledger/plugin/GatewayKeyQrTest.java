package com.atakmap.android.lingualinkledger.plugin;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertTrue;

import com.google.zxing.BarcodeFormat;
import com.google.zxing.EncodeHintType;
import com.google.zxing.common.BitMatrix;
import com.google.zxing.qrcode.QRCodeWriter;
import com.google.zxing.qrcode.decoder.ErrorCorrectionLevel;

import org.junit.Test;

import java.io.File;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.Arrays;
import java.util.Collections;
import java.util.EnumMap;
import java.util.Map;

/**
 * The phone key's QR code (D85, a): its text, what is refused, and a round
 * trip through ZXing's encoder and the plugin's own decoder, made as
 * ShowPhoneKeyQr.java makes it.
 */
public class GatewayKeyQrTest {

    private static final String KEY = "Ab3dEf6hIj9kLm2nOp5qRs8tUv1wXy4z";

    @Test
    public void aKeyCodeGivesThePhoneAndTheKey() {
        GatewayKeyQr q = GatewayKeyQr.of(Collections.singletonList(GatewayKeyQr.PREFIX + "phone1:" + KEY));
        assertEquals(GatewayKeyQr.Outcome.KEY, q.outcome);
        assertEquals("phone1", q.phone);
        assertEquals(KEY, q.key);
        assertNull(q.problem());
    }

    @Test
    public void anythingElseIsRefused() {
        String[][] cases = {
                {"PET1|BATCH|TEST-0001|Acer saccharum", "NOT_A_KEY"},
                {"phone1:" + KEY, "NOT_A_KEY"},
                {"pet-gateway-key:2:phone1:" + KEY, "NOT_A_KEY"},
                {"PET-GATEWAY-KEY:1:phone1:" + KEY, "NOT_A_KEY"},
                {GatewayKeyQr.PREFIX + ":" + KEY, "NOT_A_KEY"},
                {GatewayKeyQr.PREFIX + "phone 1:" + KEY, "NOT_A_KEY"},
                {GatewayKeyQr.PREFIX + "phone1:" + KEY + ":extra", "NOT_A_KEY"},
                {GatewayKeyQr.PREFIX + "phone1:short", "BAD_KEY"},
                {GatewayKeyQr.PREFIX + "phone1:", "BAD_KEY"},
                {GatewayKeyQr.PREFIX + "phone1: " + KEY, "BAD_KEY"},
                {GatewayKeyQr.PREFIX + "phone1:" + KEY + "!", "BAD_KEY"},
        };
        for (String[] c : cases) {
            GatewayKeyQr q = GatewayKeyQr.of(Collections.singletonList(c[0]));
            assertEquals(c[0], c[1], q.outcome.name());
            assertNull(c[0], q.key);
            assertFalse(c[0], q.problem().contains(KEY));
        }
    }

    @Test
    public void exactlyOneCodeIsNeeded() {
        assertEquals(GatewayKeyQr.Outcome.NO_CODE, GatewayKeyQr.of(Collections.emptyList()).outcome);
        GatewayKeyQr two = GatewayKeyQr.of(Arrays.asList(GatewayKeyQr.PREFIX + "phone1:" + KEY, "other"));
        assertEquals(GatewayKeyQr.Outcome.SEVERAL_CODES, two.outcome);
        assertNull(two.key);
        assertTrue(two.problem().contains("2 QR codes"));
    }

    @Test
    public void aCodeMadeAsThePcMakesItIsReadBack() throws Exception {
        String text = GatewayKeyQr.PREFIX + "phone1:" + KEY;
        Map<EncodeHintType, Object> hints = new EnumMap<>(EncodeHintType.class);
        hints.put(EncodeHintType.ERROR_CORRECTION, ErrorCorrectionLevel.M);
        hints.put(EncodeHintType.MARGIN, 4);
        BitMatrix m = new QRCodeWriter().encode(text, BarcodeFormat.QR_CODE, 0, 0, hints);
        int scale = 8;
        int w = m.getWidth() * scale;
        int h = m.getHeight() * scale;
        int[] argb = new int[w * h];
        for (int y = 0; y < h; y++)
            for (int x = 0; x < w; x++)
                argb[y * w + x] = m.get(x / scale, y / scale) ? 0xff000000 : 0xffffffff;
        GatewayKeyQr q = GatewayKeyQr.of(QrDecoder.decode(argb, w, h));
        assertEquals(GatewayKeyQr.Outcome.KEY, q.outcome);
        assertEquals(KEY, q.key);
    }

    @Test
    public void thePcToolWritesTheSamePrefix() throws Exception {
        String tool = new String(Files.readAllBytes(tool().toPath()), StandardCharsets.UTF_8);
        assertTrue("ShowPhoneKeyQr.java must write " + GatewayKeyQr.PREFIX,
                tool.contains("PREFIX = \"" + GatewayKeyQr.PREFIX + "\";"));
    }

    /** lingualinkledger\tools\ShowPhoneKeyQr.java, found by walking up from the test's working folder. */
    private static File tool() {
        for (File d = new File(System.getProperty("user.dir")).getAbsoluteFile(); d != null; d = d.getParentFile()) {
            File f = new File(d, "tools" + File.separator + "ShowPhoneKeyQr.java");
            if (f.isFile())
                return f;
        }
        throw new IllegalStateException("tools\\ShowPhoneKeyQr.java not found above " + System.getProperty("user.dir"));
    }
}
