package com.atakmap.android.lingualinkledger.plugin;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;

/**
 * sends.json on the phone (D94; SendLog), beside ledger.json in the
 * plugin's folder: read whole, changed one step at a time, and written whole
 * by AtomicFile, as the ledger is. Missing, it is an empty log. Damaged, it
 * is set aside as sends.damaged-<UTC>.json, never deleted, the log starts
 * again empty, and the user is told once (takeNotice): nothing on the
 * chain is lost, and the check before a second send (Sender) stops a record
 * being sent twice. Plain Java, tested on the PC.
 */
final class SendStore {

    /** One change to the log; true if it changed anything, so the file is written. */
    interface Change {
        boolean apply(SendLog log);
    }

    private final File folder;
    private String notice;

    SendStore(File folder) {
        this.folder = folder;
    }

    File file() {
        return new File(folder, SendLog.FILE);
    }

    /** The log as saved. */
    synchronized SendLog read() throws IOException {
        File f = file();
        File tmp = AtomicFile.tempFor(f);
        if (tmp.exists())
            tmp.delete(); // an unfinished write (AtomicFile)
        if (!f.exists())
            return SendLog.empty();
        byte[] bytes = readAll(f);
        try {
            return SendLog.fromJson(Json.parse(new String(bytes, StandardCharsets.UTF_8)));
        } catch (RuntimeException damaged) {
            File aside = asideName();
            if (!f.renameTo(aside))
                throw new IOException("The record of what was sent to the gateway (" + SendLog.FILE
                        + ") is damaged and could not be set aside.", damaged);
            notice = "The record of what this phone sent to the gateway was damaged, and has been kept as "
                    + aside.getName() + ". Records saved from now on are counted and sent; Send unsent "
                    + "looks for each on the chain before sending it.";
            return SendLog.empty();
        }
    }

    /** Reads the log, applies the change, and writes it if it changed. Returns the log after. */
    synchronized SendLog update(Change change) throws IOException {
        SendLog log = read();
        if (change.apply(log)) {
            folder.mkdirs();
            AtomicFile.write(file(), Json.write(log.toJson()).getBytes(StandardCharsets.UTF_8));
        }
        return log;
    }

    /** What the user must be told once, if sends.json was found damaged; else null. */
    synchronized String takeNotice() {
        String n = notice;
        notice = null;
        return n;
    }

    /** The file's bytes, by API 1 calls (java.nio.file is API 26; minSdk is 21: MinSdkSourceTest). */
    private static byte[] readAll(File f) throws IOException {
        try (InputStream in = new FileInputStream(f)) {
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            byte[] buf = new byte[16 * 1024];
            int n;
            while ((n = in.read(buf)) != -1)
                out.write(buf, 0, n);
            return out.toByteArray();
        }
    }

    private File asideName() {
        String stamp = UtcTime.compact(System.currentTimeMillis());
        File aside = new File(folder, "sends.damaged-" + stamp + ".json");
        for (int n = 2; aside.exists(); n++)
            aside = new File(folder, "sends.damaged-" + stamp + "_" + n + ".json");
        return aside;
    }
}
