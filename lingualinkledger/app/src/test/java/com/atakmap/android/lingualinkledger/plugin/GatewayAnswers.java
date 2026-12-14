package com.atakmap.android.lingualinkledger.plugin;

/**
 * The gateway's own answers (D94), saved verbatim from the ledger group on
 * this PC on 1 Nov 2026 (amd64, master 4bc4af6): the run of the chain, a
 * write, the key refused, a record read back, and the chain restarted
 * under the gateway, then deployed again. Kept in Documents\
 * PET_work_files_2026-11-01\d94-fixtures as files.
 */
final class GatewayAnswers {

    private GatewayAnswers() {
    }

    /** GET /health on a running chain. */
    static final String HEALTH_200 = "{\"account\":\"0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266\",\"chain_id\":31337,\"chain_"
            + "name\":\"Hardhat\",\"chain_run\":\"0xad3e08148f3042360ae5b9bac0c269d21b5181dbe8f5834e6"
            + "eae46babe54f0a5\",\"connected\":true,\"contract_address\":\"0x5FbDB2315678afecb367f032"
            + "d93F642f64180aa3\",\"deploy_block\":1,\"eth_balance\":9999.997920690292,\"eth_balance_"
            + "formatted\":\"9999.997921 ETH\",\"latest_block\":1,\"status\":\"healthy\",\"total_records\""
            + ":0}";

    /** GET /health after the chain alone restarted. */
    static final String HEALTH_503 = "{\"chain_id\":31337,\"chain_name\":\"Hardhat\",\"connected\":false,\"contract_address\":\"0"
            + "x5FbDB2315678afecb367f032d93F642f64180aa3\",\"message\":\"The chain has restarted si"
            + "nce PET_Contract was deployed, so its records are gone: run ledger.sh up (or pet"
            + "-mac.sh up).\",\"status\":\"chain_restarted\"}";

    /** POST /create-record with the key. */
    static final String CREATE_200 = "{\"chain_run\":\"0xad3e08148f3042360ae5b9bac0c269d21b5181dbe8f5834e6eae46babe54f0a5"
            + "\",\"gas_used\":135946,\"message\":\"Record created successfully\",\"record_id\":1,\"succe"
            + "ss\":true,\"transaction_hash\":\"4396821c8dd592852811a9c943dadcb556133b87c7c64f16250"
            + "3889b8ee2481d\"}";

    /** POST /create-record with no key. */
    static final String CREATE_401 = "{\"error\":\"unauthorized\",\"success\":false}";

    /** POST /create-record with the key, after the chain restarted. */
    static final String CREATE_503 = "{\"error\":\"chain_restarted\",\"message\":\"The chain has restarted since PET_Contract"
            + " was deployed, so its records are gone: run ledger.sh up (or pet-mac.sh up).\",\"s"
            + "uccess\":false}";

    /** GET /get-record?recordId=1. */
    static final String GET_RECORD_200 = "{\"record\":{\"createdAt\":1793555923,\"creator\":\"0xf39Fd6e51aad88F6F4ce6aB8827279cff"
            + "Fb92266\",\"fileHash\":\"03dcfd46bc35483e6d525ee945ada8ac84cc72ff3db32ccfbfbc94e3511"
            + "07314\",\"id\":1,\"isActive\":true},\"success\":true}";

    /** GET /get-record?recordId=2, no such record (HTTP 500). */
    static final String GET_RECORD_MISSING = "{\"error\":\"(\\\"execution reverted: Error: VM Exception while processing transactio"
            + "n: reverted with reason string 'Record does not exist'\\\", {'message': \\\"Error: V"
            + "M Exception while processing transaction: reverted with reason string 'Record do"
            + "es not exist'\\\", 'data': '0x08c379a000000000000000000000000000000000000000000000"
            + "00000000000000000020000000000000000000000000000000000000000000000000000000000000"
            + "00155265636f726420646f6573206e6f742065786973740000000000000000000000'})\",\"succes"
            + "s\":false}";

    /** GET /health after ledger.sh up deployed again. */
    static final String HEALTH_200_RUN2 = "{\"account\":\"0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266\",\"chain_id\":31337,\"chain_"
            + "name\":\"Hardhat\",\"chain_run\":\"0xdbfa41bfca35e54518cc52485233575339362020ff43df602"
            + "67c18bb840f5bac\",\"connected\":true,\"contract_address\":\"0x5FbDB2315678afecb367f032"
            + "d93F642f64180aa3\",\"deploy_block\":1,\"eth_balance\":9999.997920690292,\"eth_balance_"
            + "formatted\":\"9999.997921 ETH\",\"latest_block\":1,\"status\":\"healthy\",\"total_records\""
            + ":0}";

    /** POST /create-record on the new run. */
    static final String CREATE_200_RUN2 = "{\"chain_run\":\"0xdbfa41bfca35e54518cc52485233575339362020ff43df60267c18bb840f5bac"
            + "\",\"gas_used\":135946,\"message\":\"Record created successfully\",\"record_id\":1,\"succe"
            + "ss\":true,\"transaction_hash\":\"f54d3a5adad93c9f9a7b09122045d4826709ef846b267dbaa18"
            + "99e5b811cb26e\"}";
}
