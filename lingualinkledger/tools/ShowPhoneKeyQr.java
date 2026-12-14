import com.google.zxing.BarcodeFormat;
import com.google.zxing.BinaryBitmap;
import com.google.zxing.DecodeHintType;
import com.google.zxing.EncodeHintType;
import com.google.zxing.RGBLuminanceSource;
import com.google.zxing.common.BitMatrix;
import com.google.zxing.common.HybridBinarizer;
import com.google.zxing.qrcode.QRCodeReader;
import com.google.zxing.qrcode.QRCodeWriter;
import com.google.zxing.qrcode.decoder.ErrorCorrectionLevel;

import java.awt.BorderLayout;
import java.awt.Color;
import java.awt.GraphicsEnvironment;
import java.awt.image.BufferedImage;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Paths;
import java.util.EnumMap;
import java.util.List;
import java.util.Map;
import java.util.regex.Pattern;

import javax.swing.ImageIcon;
import javax.swing.JFrame;
import javax.swing.JLabel;
import javax.swing.SwingConstants;
import javax.swing.SwingUtilities;
import javax.swing.Timer;
import javax.swing.WindowConstants;

/**
 * Shows one phone's gateway key as a QR code ON THIS PC'S SCREEN ONLY (D85,
 * a), for the plugin's Settings, Scan key. Nothing is written to any file,
 * nothing of the key is printed, and the window closes itself after two
 * minutes. The key comes from the secrets file's PET_GATEWAY_PHONE_KEYS
 * (name:key pairs, the gateway's own list). The code's text is the prefix
 * below, the phone's name, ":" and the key; the plugin's GatewayKeyQr reads
 * it (GatewayKeyQrTest checks the prefix is the same).
 *
 * Run through show_phone_key_qr.py, which checks ZXing's jar first:
 *   python -I lingualinkledger\tools\show_phone_key_qr.py phone1
 *   python -I lingualinkledger\tools\show_phone_key_qr.py --self-test
 */
public class ShowPhoneKeyQr {

    static final String PREFIX = "pet-gateway-key:1:";
    private static final Pattern NAME = Pattern.compile("[A-Za-z0-9_-]{1,32}");
    private static final Pattern KEY = Pattern.compile("[A-Za-z0-9]{16,128}");
    private static final int CLOSE_AFTER_MS = 120_000;

    public static void main(String[] args) throws Exception {
        if (args.length == 1 && args[0].equals("--self-test")) {
            selfTest();
            return;
        }
        if (args.length != 2) {
            System.err.println("usage: ShowPhoneKeyQr <phone name> <secrets.env> | --self-test");
            System.exit(2);
        }
        String phone = args[0];
        String key = keyFor(phone, Files.readAllLines(Paths.get(args[1]), StandardCharsets.UTF_8));
        if (GraphicsEnvironment.isHeadless()) {
            System.err.println("no screen: the key's code is shown only on this PC's screen");
            System.exit(1);
        }
        BufferedImage image = image(PREFIX + phone + ":" + key, 10);
        SwingUtilities.invokeLater(() -> show(phone, image));
    }

    /** The key for phone in the secrets file's PET_GATEWAY_PHONE_KEYS; exits if none is usable. */
    static String keyFor(String phone, List<String> secrets) {
        if (!NAME.matcher(phone).matches())
            fail("the phone's name must be 1 to 32 letters, digits, - or _");
        for (String line : secrets) {
            if (!line.startsWith("PET_GATEWAY_PHONE_KEYS="))
                continue;
            for (String pair : line.substring("PET_GATEWAY_PHONE_KEYS=".length()).trim().split(",")) {
                int colon = pair.indexOf(':');
                if (colon > 0 && pair.substring(0, colon).trim().equals(phone)) {
                    String key = pair.substring(colon + 1).trim();
                    if (!KEY.matcher(key).matches())
                        fail(phone + "'s key in the secrets file is not 16 to 128 letters and digits");
                    return key;
                }
            }
        }
        fail("no key for " + phone + " in the secrets file's PET_GATEWAY_PHONE_KEYS");
        return null;
    }

    /** The code, scale pixels a module, with ZXing's quiet zone of 4 modules. */
    static BufferedImage image(String text, int scale) throws Exception {
        Map<EncodeHintType, Object> hints = new EnumMap<>(EncodeHintType.class);
        hints.put(EncodeHintType.ERROR_CORRECTION, ErrorCorrectionLevel.M);
        hints.put(EncodeHintType.MARGIN, 4);
        BitMatrix m = new QRCodeWriter().encode(text, BarcodeFormat.QR_CODE, 0, 0, hints);
        BufferedImage img = new BufferedImage(m.getWidth() * scale, m.getHeight() * scale, BufferedImage.TYPE_INT_RGB);
        for (int y = 0; y < img.getHeight(); y++)
            for (int x = 0; x < img.getWidth(); x++)
                img.setRGB(x, y, m.get(x / scale, y / scale) ? 0x000000 : 0xffffff);
        return img;
    }

    private static void show(String phone, BufferedImage image) {
        JFrame frame = new JFrame("PET: " + phone + "'s gateway key");
        frame.setDefaultCloseOperation(WindowConstants.DISPOSE_ON_CLOSE);
        frame.getContentPane().setBackground(Color.WHITE);
        frame.add(new JLabel(new ImageIcon(image)), BorderLayout.CENTER);
        JLabel note = new JLabel("<html><center>In the plugin: Settings, Scan key. Close this window once the "
                + "phone says the key is saved.<br>It closes itself after two minutes.</center></html>",
                SwingConstants.CENTER);
        frame.add(note, BorderLayout.SOUTH);
        frame.pack();
        frame.setLocationRelativeTo(null);
        frame.setVisible(true);
        Timer close = new Timer(CLOSE_AFTER_MS, e -> frame.dispose());
        close.setRepeats(false);
        close.start();
    }

    /** Makes a code for a made-up key and reads it back with ZXing; no window, no key printed. */
    private static void selfTest() throws Exception {
        String key = "SelfTest0000000000000000000000ab";
        String phone = keyFor("phone9", List.of("PET_GATEWAY_PHONE_KEYS=phone8:Other00000000000000,phone9:" + key))
                .equals(key) ? "phone9" : null;
        BufferedImage img = image(PREFIX + phone + ":" + key, 10);
        int w = img.getWidth();
        int h = img.getHeight();
        int[] argb = img.getRGB(0, 0, w, h, null, 0, w);
        Map<DecodeHintType, Object> hints = new EnumMap<>(DecodeHintType.class);
        hints.put(DecodeHintType.TRY_HARDER, Boolean.TRUE);
        String read = new QRCodeReader().decode(
                new BinaryBitmap(new HybridBinarizer(new RGBLuminanceSource(w, h, argb))), hints).getText();
        if (!read.equals(PREFIX + "phone9:" + key))
            fail("self-test: the code read back differs");
        System.out.println("PASS self-test: a " + w + " x " + h + " code read back as written; nothing saved");
    }

    private static void fail(String message) {
        System.err.println("ShowPhoneKeyQr: " + message);
        System.exit(1);
    }
}
