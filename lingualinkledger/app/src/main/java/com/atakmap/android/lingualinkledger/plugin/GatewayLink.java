package com.atakmap.android.lingualinkledger.plugin;

import java.io.IOException;

/**
 * The gateway as the writes see it (D94; Sender.Gateway): BlockchainService
 * behind the interface, with the settings read on every call, so a newly
 * imported connection package needs no restart. Synchronous: SendFlow calls
 * it off the main thread.
 */
final class GatewayLink implements Sender.Gateway {

    @Override
    public String address() {
        return GatewayPrefs.read().address;
    }

    @Override
    public String host() {
        return GatewayPrefs.read().host();
    }

    @Override
    public String writeRefusal() {
        return GatewayPrefs.read().writeRefusal();
    }

    @Override
    public SendOutcome create(String sha256) {
        return BlockchainService.createRecord(sha256);
    }

    @Override
    public GatewayHealth health() {
        return BlockchainService.health();
    }

    @Override
    public String recordHash(long id) throws IOException {
        return BlockchainService.recordHash(id);
    }
}
