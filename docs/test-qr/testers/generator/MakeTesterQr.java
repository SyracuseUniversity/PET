import com.google.zxing.BarcodeFormat;
import com.google.zxing.EncodeHintType;
import com.google.zxing.common.BitMatrix;
import com.google.zxing.qrcode.QRCodeWriter;
import com.google.zxing.qrcode.decoder.ErrorCorrectionLevel;

import java.awt.BasicStroke;
import java.awt.Color;
import java.awt.Font;
import java.awt.FontMetrics;
import java.awt.Graphics2D;
import java.awt.RenderingHints;
import java.awt.image.BufferedImage;
import java.io.File;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.ArrayList;
import java.util.EnumMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

import javax.imageio.ImageIO;

/**
 * Makes one tester's simulated QR set from its set_source.json, offline, with
 * ZXing core 3.5.4 (the plugin's own pinned version, from the Gradle cache):
 *
 *   java -cp <core-3.5.4.jar> MakeTesterQr.java <docs\test-qr\testers\name>
 *
 * Writes png_bare\ (the code only, for the unit test), png\ (a labelled card
 * for a screen: a teal frame for a label the app accepts, an orange frame for
 * one it refuses), PET_Test_QR_Manifest_<Name>.json and README.txt. Every
 * image is 8-bit RGB, so the plugin's unit tests can read it. Nothing here
 * decides what the app accepts: TesterQrSetsTest checks every image against
 * the app's own decoder and label reader.
 */
public class MakeTesterQr {

    static final Color TEAL = new Color(0x24, 0x6F, 0x83), ORANGE = new Color(0xE6, 0x7A, 0x2F);
    static final Color GRAY = new Color(0x26, 0x26, 0x25), NAVY = new Color(0x00, 0x20, 0x5C);
    static final Color TAN = new Color(0xD7, 0xC8, 0xB5);
    static final int QR = 720, CARD_W = 1170, CARD_H = 1260;

    public static void main(String[] args) throws Exception {
        File dir = new File(args[0]);
        @SuppressWarnings("unchecked")
        Map<String, Object> src = (Map<String, Object>) new Json(read(new File(dir, "set_source.json"))).value();
        String person = (String) src.get("person");
        String species = (String) src.get("species");
        File png = new File(dir, "png"), bare = new File(dir, "png_bare");
        png.mkdirs();
        bare.mkdirs();
        List<Map<String, Object>> out = new ArrayList<>();
        @SuppressWarnings("unchecked")
        List<Map<String, Object>> codes = (List<Map<String, Object>>) src.get("codes");
        for (Map<String, Object> c : codes) {
            String ref = (String) c.get("ref"), kind = (String) c.get("kind");
            String name = ref + (c.get("file_suffix") == null ? "" : "_" + c.get("file_suffix")) + ".png";
            List<String> payloads = new ArrayList<>();
            if (c.get("payloads") != null) {
                for (Object p : (List<?>) c.get("payloads"))
                    payloads.add((String) p);
            } else {
                payloads.add((String) c.get("payload"));
            }
            List<BitMatrix> ms = new ArrayList<>();
            for (String p : payloads)
                ms.add(matrix(p));
            boolean damaged = "damaged".equals(kind);
            ImageIO.write(bareImage(ms, damaged), "png", new File(bare, name));
            ImageIO.write(card(ms, damaged, c), "png", new File(png, name));
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("ref", ref);
            m.put("kind", kind);
            m.put("file", "png/" + name);
            m.put("file_bare", "png_bare/" + name);
            if (payloads.size() == 1)
                m.put("payload", payloads.get(0));
            else
                m.put("payloads", payloads);
            for (String k : new String[] {"expect", "reason", "codes_found", "batch_id", "test", "species", "title", "use"})
                if (c.containsKey(k))
                    m.put(k, c.get(k));
            out.add(m);
        }
        Map<String, Object> manifest = new LinkedHashMap<>();
        manifest.put("title", "PET simulated test QR codes for " + person);
        manifest.put("status", "SIMULATED - NOT FOR NURSERY USE");
        manifest.put("format", "PET1|id=<ID>|species=<species>|test=1, as in docs/test-qr/README.txt (v1.1)");
        manifest.put("person", person);
        manifest.put("species", species);
        manifest.put("expect_values", "accept: read and accepted; refuse: read, refused for 'reason' (the label "
                + "reader's code); no_code: no QR code can be read (type the ID); several_codes: 'codes_found' "
                + "codes in one photo, refused");
        manifest.put("generator", "generator/MakeTesterQr.java, ZXing core 3.5.4, error correction M");
        manifest.put("codes", out);
        Files.write(new File(dir, "PET_Test_QR_Manifest_" + person + ".json").toPath(),
                (Json.write(manifest, 0) + "\n").getBytes(StandardCharsets.UTF_8));
        Files.write(new File(dir, "README.txt").toPath(), readme(src, out).getBytes(StandardCharsets.UTF_8));
        System.out.println(person + ": " + out.size() + " images written");
    }

    static BitMatrix matrix(String payload) throws Exception {
        Map<EncodeHintType, Object> hints = new EnumMap<>(EncodeHintType.class);
        hints.put(EncodeHintType.ERROR_CORRECTION, ErrorCorrectionLevel.M);
        hints.put(EncodeHintType.CHARACTER_SET, "UTF-8");
        hints.put(EncodeHintType.MARGIN, 0);
        return new QRCodeWriter().encode(payload, BarcodeFormat.QR_CODE, 0, 0, hints);
    }

    /** Draws a code at (x, y), size px square; a damaged code has its three finder patterns covered. */
    static void drawCode(Graphics2D g, BitMatrix m, int x, int y, int size, boolean damaged) {
        int n = m.getWidth();
        double cell = size / (double) n;
        g.setColor(Color.BLACK);
        for (int r = 0; r < n; r++)
            for (int col = 0; col < n; col++)
                if (m.get(col, r))
                    g.fillRect(x + (int) Math.round(col * cell), y + (int) Math.round(r * cell),
                            (int) Math.round((col + 1) * cell) - (int) Math.round(col * cell),
                            (int) Math.round((r + 1) * cell) - (int) Math.round(r * cell));
        if (damaged) {
            int f = (int) Math.round(9 * cell);
            g.setColor(TAN);
            g.fillRoundRect(x - 8, y - 8, f + 16, f + 16, 40, 40);
            g.fillRoundRect(x + size - f - 8, y - 8, f + 16, f + 16, 40, 40);
            g.fillRoundRect(x - 8, y + size - f - 8, f + 16, f + 16, 40, 40);
            g.fillOval(x + size / 2 - f / 2, y + size / 2 - f / 2, f, f);
        }
    }

    static BufferedImage bareImage(List<BitMatrix> ms, boolean damaged) {
        int quiet = 50, gap = 120, size = 720;
        int w = ms.size() * size + (ms.size() - 1) * gap + 2 * quiet, h = size + 2 * quiet;
        BufferedImage img = new BufferedImage(w, h, BufferedImage.TYPE_INT_RGB);
        Graphics2D g = img.createGraphics();
        g.setColor(Color.WHITE);
        g.fillRect(0, 0, w, h);
        for (int i = 0; i < ms.size(); i++)
            drawCode(g, ms.get(i), quiet + i * (size + gap), quiet, size, damaged);
        g.dispose();
        return img;
    }

    static BufferedImage card(List<BitMatrix> ms, boolean damaged, Map<String, Object> c) {
        int n = ms.size(), size = n == 1 ? QR : 560, gap = 110;
        int w = n == 1 ? CARD_W : n * size + (n - 1) * gap + 260, h = CARD_H;
        BufferedImage img = new BufferedImage(w, h, BufferedImage.TYPE_INT_RGB);
        Graphics2D g = img.createGraphics();
        g.setRenderingHint(RenderingHints.KEY_TEXT_ANTIALIASING, RenderingHints.VALUE_TEXT_ANTIALIAS_ON);
        g.setRenderingHint(RenderingHints.KEY_ANTIALIASING, RenderingHints.VALUE_ANTIALIAS_ON);
        g.setColor(Color.WHITE);
        g.fillRect(0, 0, w, h);
        boolean accept = "accept".equals(c.get("expect"));
        g.setColor(accept ? TEAL : ORANGE);
        g.setStroke(new BasicStroke(14));
        g.drawRect(7, 7, w - 15, h - 15);
        int top = 70;
        int left = (w - (n * size + (n - 1) * gap)) / 2;
        g.setRenderingHint(RenderingHints.KEY_ANTIALIASING, RenderingHints.VALUE_ANTIALIAS_OFF);
        for (int i = 0; i < n; i++)
            drawCode(g, ms.get(i), left + i * (size + gap), top + (QR - size) / 2, size, damaged);
        g.setRenderingHint(RenderingHints.KEY_ANTIALIASING, RenderingHints.VALUE_ANTIALIAS_ON);
        int y = top + QR + 90;
        g.setColor(ORANGE);
        g.fillRect(w / 2 - 430, y, 860, 58);
        text(g, "SIMULATED TEST LABEL - NOT FOR NURSERY USE", w / 2, y + 41, 30, true, Color.WHITE);
        y += 125;
        text(g, (String) c.get("heading"), w / 2, y, 54, true, NAVY);
        y += 60;
        text(g, (String) c.get("caption"), w / 2, y, 32, false, GRAY);
        y += 62;
        text(g, (String) c.get("expected_line"), w / 2, y, 32, true, accept ? TEAL : GRAY);
        g.dispose();
        return img;
    }

    static void text(Graphics2D g, String s, int cx, int baseline, int size, boolean bold, Color colour) {
        g.setFont(new Font("Calibri", bold ? Font.BOLD : Font.PLAIN, size));
        FontMetrics fm = g.getFontMetrics();
        g.setColor(colour);
        g.drawString(s, cx - fm.stringWidth(s) / 2, baseline);
    }

    static String readme(Map<String, Object> src, List<Map<String, Object>> out) {
        StringBuilder sb = new StringBuilder();
        String person = (String) src.get("person");
        sb.append("PET - SIMULATED TEST QR CODES FOR ").append(person.toUpperCase()).append("\n");
        sb.append("=".repeat(34 + person.length())).append("\n\n");
        sb.append("SIMULATED LABELS - NOT REAL NURSERY LABELS. For ").append(person)
                .append("'s App v1 test plan only.\n");
        sb.append("Species on every label: ").append(src.get("species")).append(".\n");
        sb.append("Format: PET1|id=<ID>|species=<species>|test=1 (docs/test-qr/README.txt, v1.1).\n\n");
        sb.append("CONTENTS\n");
        sb.append("  set_source.json   what each code holds and what the app should do with it\n");
        sb.append("  PET_Test_QR_Manifest_").append(person).append(".json   every code's exact text and expected "
                + "result\n");
        sb.append("  png/              labelled cards, for showing on a screen (teal frame: accepted;\n");
        sb.append("                    orange frame: refused, or no code)\n");
        sb.append("  png_bare/         the codes alone, for the unit test\n\n");
        sb.append("THE CODES\n");
        for (Map<String, Object> m : out) {
            sb.append(String.format("  %-20s %s\n", m.get("ref"), m.get("title")));
            String expect = (String) m.get("expect");
            String result = "accept".equals(expect) ? "accepted as " + m.get("batch_id")
                    : "no_code".equals(expect) ? "no code can be read: type the ID " + m.get("batch_id")
                    : "several_codes".equals(expect) ? "refused: several codes in one photo"
                    : "refused (" + m.get("reason") + ")";
            sb.append(String.format("  %-20s expected: %s\n", "", result));
        }
        sb.append("\nRegenerate (offline, from the repo root):\n");
        sb.append("  java -cp <core-3.5.4.jar from the Gradle cache> docs\\test-qr\\testers\\generator\\"
                + "MakeTesterQr.java docs\\test-qr\\testers\\").append(((String) src.get("folder")))
                .append("\n");
        sb.append("Then run the plugin's unit tests: TesterQrSetsTest checks every image.\n");
        return sb.toString();
    }

    static String read(File f) throws IOException {
        return new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8);
    }

    /** A small JSON reader and writer, so the generator needs nothing but ZXing core. */
    static final class Json {
        final String s;
        int i;

        Json(String s) {
            this.s = s;
        }

        Object value() {
            ws();
            char c = s.charAt(i);
            if (c == '{') {
                Map<String, Object> m = new LinkedHashMap<>();
                i++;
                ws();
                if (s.charAt(i) == '}') {
                    i++;
                    return m;
                }
                while (true) {
                    ws();
                    String k = str();
                    ws();
                    i++; // ':'
                    m.put(k, value());
                    ws();
                    if (s.charAt(i++) == '}')
                        return m;
                }
            }
            if (c == '[') {
                List<Object> l = new ArrayList<>();
                i++;
                ws();
                if (s.charAt(i) == ']') {
                    i++;
                    return l;
                }
                while (true) {
                    l.add(value());
                    ws();
                    if (s.charAt(i++) == ']')
                        return l;
                }
            }
            if (c == '"')
                return str();
            if (s.startsWith("true", i)) {
                i += 4;
                return Boolean.TRUE;
            }
            if (s.startsWith("false", i)) {
                i += 5;
                return Boolean.FALSE;
            }
            if (s.startsWith("null", i)) {
                i += 4;
                return null;
            }
            int j = i;
            while (i < s.length() && "+-0123456789.eE".indexOf(s.charAt(i)) >= 0)
                i++;
            return Long.parseLong(s.substring(j, i));
        }

        String str() {
            StringBuilder b = new StringBuilder();
            i++;
            while (true) {
                char c = s.charAt(i++);
                if (c == '"')
                    return b.toString();
                if (c == '\\') {
                    char e = s.charAt(i++);
                    switch (e) {
                        case 'n': b.append('\n'); break;
                        case 't': b.append('\t'); break;
                        case 'r': b.append('\r'); break;
                        case 'u': b.append((char) Integer.parseInt(s.substring(i, i + 4), 16)); i += 4; break;
                        default: b.append(e);
                    }
                } else {
                    b.append(c);
                }
            }
        }

        void ws() {
            while (i < s.length() && Character.isWhitespace(s.charAt(i)))
                i++;
        }

        static String write(Object o, int indent) {
            String pad = "  ".repeat(indent + 1), end = "  ".repeat(indent);
            if (o instanceof Map) {
                StringBuilder b = new StringBuilder("{\n");
                int k = 0;
                for (Map.Entry<?, ?> e : ((Map<?, ?>) o).entrySet()) {
                    b.append(pad).append(quote((String) e.getKey())).append(": ").append(write(e.getValue(), indent + 1));
                    b.append(++k < ((Map<?, ?>) o).size() ? ",\n" : "\n");
                }
                return b.append(end).append("}").toString();
            }
            if (o instanceof List) {
                StringBuilder b = new StringBuilder("[\n");
                List<?> l = (List<?>) o;
                for (int k = 0; k < l.size(); k++)
                    b.append(pad).append(write(l.get(k), indent + 1)).append(k + 1 < l.size() ? ",\n" : "\n");
                return b.append(end).append("]").toString();
            }
            if (o instanceof String)
                return quote((String) o);
            return String.valueOf(o);
        }

        static String quote(String v) {
            StringBuilder b = new StringBuilder("\"");
            for (char c : v.toCharArray()) {
                if (c == '"' || c == '\\')
                    b.append('\\').append(c);
                else if (c == '\t')
                    b.append("\\t");
                else if (c < 0x20 || c > 0x7e)
                    b.append(String.format("\\u%04x", (int) c));
                else
                    b.append(c);
            }
            return b.append('"').toString();
        }
    }
}
