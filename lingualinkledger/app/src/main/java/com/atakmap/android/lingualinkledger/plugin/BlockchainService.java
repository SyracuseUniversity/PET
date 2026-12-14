package com.atakmap.android.lingualinkledger.plugin;

import com.atakmap.coremap.log.Log;

import org.json.JSONException;
import org.json.JSONObject;

import java.io.BufferedWriter;
import java.io.File;
import java.io.FileWriter;
import java.io.IOException;
import java.security.GeneralSecurityException;
import java.util.LinkedHashMap;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.TimeUnit;

import javax.net.ssl.X509TrustManager;

import okhttp3.Call;
import okhttp3.Callback;
import okhttp3.MediaType;
import okhttp3.OkHttpClient;
import okhttp3.Request;
import okhttp3.RequestBody;
import okhttp3.Response;

/**
 * Service class for handling blockchain interactions using OkHttp
 */
public class BlockchainService {

    private static final String TAG = "BlockchainService";
    // Track B (A3a, PL-20; GW-01's minimum, D72, 4): the address, the CA and
    // this phone's key come from GatewaySettings, read on every call. With
    // none set, every call refuses at once and makes no request, as in App
    // v1 (D45). Reads need the address and the CA; writes also send the key
    // in X-PET-Key. Status calls checkHealth (D85, b); the writes (D94) call
    // createRecord, health and recordHash through GatewayLink, off the main
    // thread, each answer judged in plain Java (SendOutcome, GatewayHealth).
    private static final String CREATE_RECORD_PATH = "/create-record";
    private static final String VERIFY_RECORD_PATH = "/verify-record";
    private static final String HEALTH_PATH = "/health";
    private static final String GET_RECORD_PATH = "/get-record?recordId=";
    private static final String KEY_HEADER = "X-PET-Key";
    static final String TLS_FAILED = "The gateway's certificate authority could not be used.";
    private static final MediaType JSON = MediaType.get("application/json; charset=utf-8");

    // OkHttp client with proper timeouts. No redirect is followed: OkHttp
    // would carry X-PET-Key along to wherever it pointed.
    private static final OkHttpClient client = new OkHttpClient.Builder()
            .connectTimeout(10, TimeUnit.SECONDS)
            .writeTimeout(10, TimeUnit.SECONDS)
            // D94: the demo's chain mines each write at once; no answer in
            // 30 s is "outcome unknown" (150 s was for Sepolia)
            .readTimeout(30, TimeUnit.SECONDS)
            .followRedirects(false)
            .followSslRedirects(false)
            .build();

    /** The client for these settings: HTTPS that trusts only the gateway's CA. */
    private static OkHttpClient clientFor(GatewaySettings gateway) throws GeneralSecurityException {
        X509TrustManager trust = GatewayTls.trustOnly(gateway.ca);
        return client.newBuilder()
                .sslSocketFactory(GatewayTls.socketFactory(trust), trust)
                .build();
    }

    /**
     * Interface for blockchain operation callbacks
     */
    public interface BlockchainCallback {
        void onSuccess(BlockchainResponse response);
        void onError(String errorMessage);
    }

    /**
     * A health check's result (D85, b), reachable or not, always with a
     * reason and a time. Called on OkHttp's thread, or at once when no
     * request is made.
     */
    public interface HealthCallback {
        void onResult(GatewayHealth health);
    }

    /**
     * Data class to hold blockchain response
     */
    public static class BlockchainResponse {
        public final long gasUsed;
        public final String message;
        public final int recordId;
        public final boolean success;
        public final String transactionHash;

        public BlockchainResponse(long gasUsed, String message, int recordId,
                                  boolean success, String transactionHash) {
            this.gasUsed = gasUsed;
            this.message = message;
            this.recordId = recordId;
            this.success = success;
            this.transactionHash = transactionHash;
        }

        /**
         * Convert to JSON for storage
         */
        public JSONObject toJson() throws JSONException {
            JSONObject json = new JSONObject();
            json.put("tx_hash", transactionHash);
            json.put("record_id", recordId);
            json.put("gas_used", gasUsed);
            json.put("message", message);
            json.put("success", success);
            return json;
        }
    }

    /**
     * D94: one write, synchronously (off the main thread): POST
     * /create-record with this package's SHA-256 and this phone's key. The
     * answer, or the failure, is judged by SendOutcome: SENT, NOT_SENT when
     * nothing can have reached the chain, or UNKNOWN.
     *
     * @param sha256 The package's SHA-256, 64 hex characters, without 0x
     */
    public static SendOutcome createRecord(String sha256) {
        GatewaySettings gateway = GatewayPrefs.read();
        if (gateway.writeRefusal() != null) { // no request is made
            return SendOutcome.refused(gateway.writeRefusal());
        }
        if (sha256 == null || !sha256.matches("[0-9a-fA-F]{64}")) // IN-01: never anything but 0x and 64 hex
            return SendOutcome.refused("the record's SHA-256 is not 64 hex characters.");
        OkHttpClient https;
        try {
            https = clientFor(gateway);
        } catch (GeneralSecurityException e) {
            Log.e(TAG, "Gateway TLS setup failed", e);
            return SendOutcome.refused(TLS_FAILED);
        }
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("fileHash", "0x" + sha256.toLowerCase(Locale.ROOT));
        Request request = new Request.Builder()
                .url(gateway.url(CREATE_RECORD_PATH))
                .post(RequestBody.create(Json.write(body), JSON))
                .addHeader("User-Agent", "ATAK-LinguaLinkLedger/1.0")
                .addHeader(KEY_HEADER, gateway.key)
                .build();
        Log.d(TAG, "Sending a record's SHA-256 to the gateway: " + sha256);
        try (Response response = https.newCall(request).execute()) {
            String answer = response.body() != null ? response.body().string() : null;
            SendOutcome o = SendOutcome.answered(response.code(), answer);
            Log.d(TAG, "The gateway answered HTTP " + response.code() + ": " + o.kind);
            return o;
        } catch (IOException e) {
            Log.w(TAG, "Sending a record failed: " + e);
            return SendOutcome.failed(e);
        }
    }

    /**
     * D94: GET /health, synchronously (off the main thread), for Send
     * unsent: the run of the chain and how many records it holds.
     */
    public static GatewayHealth health() {
        GatewaySettings gateway = GatewayPrefs.read();
        if (gateway.readRefusal() != null) { // no request is made
            return GatewayHealth.notReachable(gateway.readRefusal(), System.currentTimeMillis());
        }
        OkHttpClient https;
        try {
            https = clientFor(gateway);
        } catch (GeneralSecurityException e) {
            Log.e(TAG, "Gateway TLS setup failed", e);
            return GatewayHealth.notReachable(TLS_FAILED, System.currentTimeMillis());
        }
        Request request = new Request.Builder()
                .url(gateway.url(HEALTH_PATH))
                .get()
                .addHeader("User-Agent", "ATAK-LinguaLinkLedger/1.0")
                .build();
        try (Response response = https.newCall(request).execute()) {
            String answer = response.body() != null ? response.body().string() : null;
            return response.isSuccessful()
                    ? GatewayHealth.answered(answer, System.currentTimeMillis())
                    : GatewayHealth.httpError(response.code(), answer, System.currentTimeMillis());
        } catch (IOException e) {
            Log.w(TAG, "Health check failed: " + e);
            return GatewayHealth.failed(e, System.currentTimeMillis());
        }
    }

    /**
     * D94: GET /get-record, synchronously (off the main thread), for the
     * check before a second send: record id's fingerprint, lower-case hex
     * without 0x; null if the chain has no such record. IOException if the
     * gateway could not be asked, or gave another answer.
     */
    public static String recordHash(long id) throws IOException {
        GatewaySettings gateway = GatewayPrefs.read();
        if (gateway.readRefusal() != null) { // no request is made
            throw new IOException(gateway.readRefusal());
        }
        OkHttpClient https;
        try {
            https = clientFor(gateway);
        } catch (GeneralSecurityException e) {
            throw new IOException(TLS_FAILED, e);
        }
        Request request = new Request.Builder()
                .url(gateway.url(GET_RECORD_PATH + id))
                .get()
                .addHeader("User-Agent", "ATAK-LinguaLinkLedger/1.0")
                .build();
        try (Response response = https.newCall(request).execute()) {
            String answer = response.body() != null ? response.body().string() : "";
            return RecordAnswer.fingerprint(response.code(), answer);
        }
    }

    /**
     * Verify/sign a record on the blockchain
     *
     * @param recordId The ID of the record to verify
     * @param role The role of the verifier (trucker or processor)
     * @param remarks Remarks from the verifier
     * @param callback Callback for success/failure
     */
    public static void verifyRecord(int recordId, String role, String remarks, BlockchainCallback callback) {
        GatewaySettings gateway = GatewayPrefs.read();
        if (gateway.writeRefusal() != null) { // no request is made
            callback.onError(gateway.writeRefusal());
            return;
        }
        try {
            OkHttpClient https = clientFor(gateway);
            // Create JSON request body
            JSONObject requestJson = new JSONObject();
            requestJson.put("recordId", recordId);
            requestJson.put("role", role);
            requestJson.put("remarks", remarks);

            RequestBody body = RequestBody.create(requestJson.toString(), JSON);
            Request request = new Request.Builder()
                    .url(gateway.url(VERIFY_RECORD_PATH))
                    .post(body)
                    .addHeader("User-Agent", "ATAK-LinguaLinkLedger/1.0")
                    .addHeader(KEY_HEADER, gateway.key)
                    .build();

            Log.d(TAG, "Verifying record: " + recordId + " as " + role);

            https.newCall(request).enqueue(new Callback() {
                @Override
                public void onFailure(Call call, IOException e) {
                    Log.e(TAG, "Verify record request failed", e);
                    callback.onError("Network error: " + e.getMessage());
                }

                @Override
                public void onResponse(Call call, Response response) throws IOException {
                    try {
                        if (!response.isSuccessful()) {
                            String errorBody = response.body() != null ? response.body().string() : "Unknown error";
                            Log.e(TAG, "Verify record request unsuccessful: " + response.code() + " - " + errorBody);
                            callback.onError("Server error (" + response.code() + "): " + errorBody);
                            return;
                        }

                        String responseBody = response.body().string();
                        Log.d(TAG, "Verify record response: " + responseBody);

                        JSONObject jsonResponse = new JSONObject(responseBody);

                        // For verify-record, there's no record_id returned, so we use -1 as fallback
                        BlockchainResponse blockchainResponse = new BlockchainResponse(
                                jsonResponse.optLong("gas_used", 0),
                                jsonResponse.optString("message", ""),
                                -1, // No record ID returned for verify operations
                                jsonResponse.optBoolean("success", false),
                                jsonResponse.optString("transaction_hash", "")
                        );

                        if (blockchainResponse.success) {
                            callback.onSuccess(blockchainResponse);
                        } else {
                            callback.onError(blockchainResponse.message);
                        }

                    } catch (JSONException e) {
                        Log.e(TAG, "Failed to parse verify record response", e);
                        callback.onError("Invalid response format: " + e.getMessage());
                    } finally {
                        response.close();
                    }
                }
            });

        } catch (JSONException e) {
            Log.e(TAG, "Failed to create verify record request", e);
            callback.onError("Failed to create request: " + e.getMessage());
        } catch (GeneralSecurityException e) {
            Log.e(TAG, "Gateway TLS setup failed", e);
            callback.onError(TLS_FAILED);
        }
    }

    /**
     * Check blockchain gateway health: GET /health, a read, with no key
     * (Status, D85, b)
     *
     * @param callback Called once, with the result
     */
    public static void checkHealth(HealthCallback callback) {
        GatewaySettings gateway = GatewayPrefs.read();
        if (gateway.readRefusal() != null) { // no request is made
            callback.onResult(GatewayHealth.notReachable(gateway.readRefusal(), System.currentTimeMillis()));
            return;
        }
        OkHttpClient https;
        try {
            https = clientFor(gateway);
        } catch (GeneralSecurityException e) {
            Log.e(TAG, "Gateway TLS setup failed", e);
            callback.onResult(GatewayHealth.notReachable(TLS_FAILED, System.currentTimeMillis()));
            return;
        }
        Request request = new Request.Builder()
                .url(gateway.url(HEALTH_PATH))
                .get()
                .addHeader("User-Agent", "ATAK-LinguaLinkLedger/1.0")
                .build();

        Log.d(TAG, "Checking blockchain gateway health");

        https.newCall(request).enqueue(new Callback() {
            @Override
            public void onFailure(Call call, IOException e) {
                Log.e(TAG, "Health check failed", e);
                callback.onResult(GatewayHealth.failed(e, System.currentTimeMillis()));
            }

            @Override
            public void onResponse(Call call, Response response) throws IOException {
                try {
                    if (!response.isSuccessful()) {
                        Log.e(TAG, "Health check unsuccessful: " + response.code());
                        String answer = response.body() != null ? response.body().string() : null;
                        callback.onResult(GatewayHealth.httpError(response.code(), answer,
                                System.currentTimeMillis()));
                        return;
                    }

                    String responseBody = response.body() != null ? response.body().string() : null;
                    Log.d(TAG, "Health check response: " + responseBody);
                    callback.onResult(GatewayHealth.answered(responseBody, System.currentTimeMillis()));
                } catch (IOException e) {
                    Log.e(TAG, "Health check answer could not be read", e);
                    callback.onResult(GatewayHealth.failed(e, System.currentTimeMillis()));
                } finally {
                    response.close();
                }
            }
        });
    }

    /**
     * Save blockchain transaction details to file
     *
     * @param hashedPackageDir Directory to save the file in
     * @param fileHash Original file hash (for filename generation)
     * @param response Blockchain response to save
     * @return true if successful, false otherwise
     */
    public static boolean saveTransactionRecord(File hashedPackageDir, String fileHash,
                                                BlockchainResponse response) {
        try {
            // Generate filename using first 6 chars of file hash
            String fileName = fileHash.substring(fileHash.length() - 6) + ".ethtx.json";
            File file = new File(hashedPackageDir, fileName);

            // Write JSON to file
            try (BufferedWriter writer = new BufferedWriter(new FileWriter(file))) {
                writer.write(response.toJson().toString(2)); // Pretty print with indentation
                Log.d(TAG, "Transaction record saved: " + fileName);
                return true;
            }

        } catch (Exception e) {
            Log.e(TAG, "Failed to save transaction record", e);
            return false;
        }
    }
}